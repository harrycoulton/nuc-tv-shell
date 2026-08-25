#!/usr/bin/env bash
# test-workspace-editor.sh — T-082. The settings page's editing logic.
#
#   ./system/testing/test-workspace-editor.sh
#
# Extracts nav.setWorkspaces() from NavigationController.qml and the editor
# helpers from UtilWorkspace.qml, verbatim, and runs them under Qt's JS engine
# against a stub nav.
#
# ---- Why this and not a UI walkthrough ----
# Driving the real menu over IPC contends with whoever is holding the remote,
# and the interesting parts here are not the keypresses — they are the GUARDS.
# A settings page that can strand the user is the failure that matters: delete
# the workspace holding the settings page, or empty the list, and there is no
# way back on a machine driven by a remote with no keyboard shortcut out.
#
# The other thing asserted here is that ids are never renumbered. Order is the
# array position (T-078) and the Hyprland side is generated from these ids
# (T-079); an editor that "helpfully" renumbered to match position would
# rebuild the original bug inside the tool written to fix it.
set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
QML=""
for c in /usr/lib/qt6/bin/qml "$(command -v qml 2>/dev/null)"; do
    [ -n "$c" ] && [ -x "$c" ] && QML="$c" && break
done
[ -n "$QML" ] || { echo "SKIP: no qt6 qml runtime" >&2; exit 0; }

python3 - "$REPO" "$TMP/fns.js" <<'PY'
import io, sys
repo, out = sys.argv[1], sys.argv[2]
def grab(path, name):
    src = io.open(path, encoding="utf-8").read()
    marker = "    function %s(" % name
    if marker not in src:
        sys.exit("FAIL: %s() not found in %s" % (name, path))
    i = src.index(marker); depth = 0; started = False
    for j in range(i, len(src)):
        if src[j] == "{": depth += 1; started = True
        elif src[j] == "}":
            depth -= 1
            if started and depth == 0: return src[i:j+1]
    sys.exit("FAIL: unbalanced braces in %s()" % name)

nav  = repo + "/quickshell/components/NavigationController.qml"
util = repo + "/quickshell/workspaces/UtilWorkspace.qml"
parts  = [grab(nav, "setWorkspaces")]
parts += [grab(util, n) for n in
          ["iconLabel", "wsListCopy", "wsIndexById", "commitWorkspaces",
           "moveWorkspace", "moveTile", "removeTile", "renameWorkspace",
           "cycleWorkspaceIcon", "addTileFromEntry", "nextWorkspaceId",
           "addWorkspace", "deleteWorkspace", "setWorkspaceIcon", "setTileIcon"]]
io.open(out, "w", encoding="utf-8").write("\n\n".join(parts))
print("extracted setWorkspaces() + 13 editor helpers")
PY

{
cat <<'HDR'
import QtQuick

// The extracted bodies reference both `nav.` and bare names, so the stub is one
// object called `nav` carrying everything they touch.
Item {
    id: nav
    property var config: ({ workspaces: [] })
    readonly property var workspaces: config.workspaces || []
    property string notice: ""
    property int selectedTileIndex: -1
    property var iconChoices: ["icons/skin/media.png", "icons/skin/gaming.png", "icons/a.svg"]

    property int saveCount: 0
    property int applyCount: 0
    function saveConfig() { nav.saveCount++ }

    QtObject {
        id: applyWorkspacesProcess
        property bool running: false
        onRunningChanged: if (running) nav.applyCount++
    }

    property int failures: 0
    function eq(label, got, want) {
        const ok = String(got) === String(want)
        if (!ok) nav.failures++
        console.log((ok ? "PASS  " : "FAIL  ") + label)
        if (!ok) { console.log("        got:  " + got); console.log("        want: " + want) }
    }
    function order() { return (nav.workspaces || []).map(w => w.key).join(",") }
    function ids()   { return (nav.workspaces || []).map(w => w.id).join(",") }

    function seed() {
        nav.config = { workspaces: [
            { id: 1, key: "media",    label: "Media",    type: "grid",
              tiles: [ { id: "kodi", label: "Kodi" }, { id: "yt", label: "YouTube" } ] },
            { id: 2, key: "audio",    label: "Audio",    type: "grid", tiles: [] },
            { id: 4, key: "util",     label: "Util",     type: "widgets", role: "settings" },
            { id: 6, key: "terminal", label: "Terminal", type: "terminal-layout", role: "terminal" }
        ] }
        nav.notice = ""
    }
HDR
cat "$TMP/fns.js"
cat <<'BODY'

    Component.onCompleted: {
        // ---- reordering ----
        seed()
        moveWorkspace(1, 1)
        eq("move media down one", order(), "audio,media,util,terminal")
        eq("ids are NOT renumbered", ids(), "2,1,4,6")
        eq("the change was saved", nav.saveCount > 0, true)
        eq("Hyprland was regenerated", nav.applyCount > 0, true)

        seed()
        moveWorkspace(1, -1)
        eq("first workspace cannot move up", order(), "media,audio,util,terminal")
        eq("and it says so", nav.notice, "Already first")

        seed()
        moveWorkspace(6, 1)
        eq("last workspace cannot move down", order(), "media,audio,util,terminal")

        seed()
        moveWorkspace(6, -1); moveWorkspace(6, -1)
        eq("terminal walks up twice", order(), "media,terminal,audio,util")
        eq("still no renumbering", ids(), "1,6,2,4")

        // ---- the guards that stop the user being stranded ----
        seed()
        const before = order()
        eq("an empty list is refused", nav.setWorkspaces([]), false)
        eq("and nothing changed", order(), before)

        eq("a list with no settings role is refused",
           nav.setWorkspaces([{ id: 1, key: "media", label: "M" }]), false)
        eq("and nothing changed", order(), before)

        eq("a duplicate id is refused", nav.setWorkspaces([
            { id: 1, key: "a", label: "A", role: "settings" },
            { id: 1, key: "b", label: "B" }]), false)
        eq("a missing id is refused", nav.setWorkspaces([
            { key: "a", label: "A", role: "settings" }]), false)
        eq("a zero id is refused", nav.setWorkspaces([
            { id: 0, key: "a", label: "A", role: "settings" }]), false)
        eq("still untouched after four refusals", order(), before)

        // A legal edit still works after all that.
        eq("a valid list is accepted", nav.setWorkspaces([
            { id: 9, key: "only", label: "Only", role: "settings" }]), true)
        eq("and applied", order(), "only")

        // ---- tiles ----
        seed()
        moveTile(1, 0, 1)
        eq("tile moves later", nav.workspaces[0].tiles.map(t => t.id).join(","), "yt,kodi")
        eq("cursor follows the moved tile", nav.selectedTileIndex, 1)

        seed()
        moveTile(1, 0, -1)
        eq("first tile cannot move earlier",
           nav.workspaces[0].tiles.map(t => t.id).join(","), "kodi,yt")

        seed()
        removeTile(1, 0)
        eq("tile removed", nav.workspaces[0].tiles.map(t => t.id).join(","), "yt")
        seed()
        removeTile(1, 99)
        eq("removing a tile that is not there is a no-op",
           nav.workspaces[0].tiles.length, 2)

        // ---- adding a program ----
        seed()
        addTileFromEntry(2, { id: "org.gimp.GIMP", name: "GIMP", command: "gimp" })
        eq("program added to the empty workspace", nav.workspaces[1].tiles.length, 1)
        eq("id is slugified", nav.workspaces[1].tiles[0].id, "org-gimp-gimp")
        eq("label is the app name", nav.workspaces[1].tiles[0].label, "GIMP")
        eq("launch type is app", nav.workspaces[1].tiles[0].launch.type, "app")
        eq("command carried through", nav.workspaces[1].tiles[0].launch.command, "gimp")
        eq("no match list is invented", nav.workspaces[1].tiles[0].match, undefined)

        addTileFromEntry(2, { id: "org.gimp.GIMP", name: "GIMP", command: "gimp" })
        eq("the same program is not added twice", nav.workspaces[1].tiles.length, 1)
        eq("and it says so", nav.notice, "Already on this workspace")

        // ---- rename and icon ----
        seed()
        renameWorkspace(4, "Preferences")
        eq("renamed", nav.workspaces[2].label, "Preferences")
        eq("the key is untouched by a rename", nav.workspaces[2].key, "util")
        eq("the ROLE is untouched by a rename", nav.workspaces[2].role, "settings")

        // A workspace with no icon yet: indexOf("") is -1, so the first press
        // lands on the FIRST scanned file rather than skipping it.
        seed()
        cycleWorkspaceIcon(1)
        eq("no icon yet -> first scanned file",
           nav.workspaces[0].icon, "icons/skin/media.png")
        cycleWorkspaceIcon(1)
        eq("then the next", nav.workspaces[0].icon, "icons/skin/gaming.png")
        cycleWorkspaceIcon(1)
        eq("then the last", nav.workspaces[0].icon, "icons/a.svg")
        cycleWorkspaceIcon(1)
        eq("then wraps to the start", nav.workspaces[0].icon, "icons/skin/media.png")

        // An icon that is no longer on disk behaves the same way: indexOf gives
        // -1, so the next press recovers to a real file instead of sticking.
        seed()
        nav.config.workspaces[0].icon = "icons/deleted.svg"
        cycleWorkspaceIcon(1)
        eq("an icon that has vanished recovers to a real one",
           nav.workspaces[0].icon, "icons/skin/media.png")

        eq("iconLabel strips path and extension",
           iconLabel("icons/skin/utilities.png"), "utilities")
        eq("iconLabel copes with nothing", iconLabel(""), "none")

        // ---- edits never touch the live object until the guards pass ----
        seed()
        const live = nav.workspaces
        nav.setWorkspaces([{ id: 1, key: "x", label: "X" }])   // refused: no settings role
        eq("a refused edit leaves the live list alone", live[0].key, "media")

        // ---- creating a workspace (T-083) ----
        seed()
        const newId = addWorkspace("Films")
        eq("new workspace appended", order(), "media,audio,util,terminal,films")
        eq("id is max+1, never a reused gap", newId, 7)
        eq("ids stay as they were", ids(), "1,2,4,6,7")
        eq("key is slugified from the name", nav.workspaces[4].key, "films")
        eq("type defaults to grid", nav.workspaces[4].type, "grid")
        eq("starts with no programs", nav.workspaces[4].tiles.length, 0)
        eq("gets an icon straight away", nav.workspaces[4].icon, "icons/skin/media.png")
        eq("carries NO role", nav.workspaces[4].role, undefined)

        // max+1, not smallest-free: a freed id can still be live in Hyprland.
        seed()
        nav.config.workspaces.splice(1, 1)          // drop id 2, leaving a gap
        eq("the gap is not reused", nextWorkspaceId(nav.workspaces), 7)

        seed()
        addWorkspace("Media")
        eq("a clashing key is made unique", nav.workspaces[4].key, "media-2")
        eq("but the label is what was typed", nav.workspaces[4].label, "Media")
        addWorkspace("Media")
        eq("and again", nav.workspaces[5].key, "media-3")

        seed()
        addWorkspace("   ")
        eq("a blank name still produces a usable key", nav.workspaces[4].key, "new")
        seed()
        addWorkspace("!!!")
        eq("a name with no usable characters falls back", nav.workspaces[4].key, "ws")

        // ---- deleting ----
        seed()
        addWorkspace("Films")
        eq("delete removes it", deleteWorkspace(7), true)
        eq("and the rest are untouched", order(), "media,audio,util,terminal")

        seed()
        eq("the settings workspace cannot be deleted", deleteWorkspace(4), false)
        eq("and it says why", nav.notice, "Cannot delete the settings workspace")
        eq("the terminal workspace cannot be deleted", deleteWorkspace(6), false)
        eq("nothing was removed", order(), "media,audio,util,terminal")

        seed()
        eq("a workspace with programs is not deleted by accident", deleteWorkspace(1), false)
        eq("and it says why", nav.notice, "Remove its programs first")
        eq("still there", order(), "media,audio,util,terminal")

        seed()
        eq("deleting something that is not there is refused", deleteWorkspace(99), false)

        // ---- picking an icon directly ----
        seed()
        setWorkspaceIcon(1, "icons/a.svg")
        eq("icon set directly", nav.workspaces[0].icon, "icons/a.svg")
        eq("and nothing else moved", order(), "media,audio,util,terminal")

        // ---- tile icons (T-083, second half) ----
        seed()
        eq("tile icon set", setTileIcon(1, 0, "icons/skin/gaming.png"), true)
        eq("and stored on the right tile",
           nav.workspaces[0].tiles[0].icon, "icons/skin/gaming.png")
        eq("the neighbouring tile is untouched",
           nav.workspaces[0].tiles[1].icon, undefined)
        eq("the tile's other fields survive", nav.workspaces[0].tiles[0].label, "Kodi")

        seed()
        eq("a tile index past the end is refused", setTileIcon(1, 99, "x"), false)
        eq("a negative tile index is refused", setTileIcon(1, -1, "x"), false)
        eq("a workspace that is not there is refused", setTileIcon(99, 0, "x"), false)
        eq("nothing changed after three refusals",
           nav.workspaces[0].tiles[0].icon, undefined)

        // A PNG under icons/skin/ is the case that could not work before:
        // Tile.qml used to hand-build "icons/<name>.svg".
        seed()
        setTileIcon(1, 1, "icons/skin/media.png")
        eq("a skin PNG is a legal tile icon",
           nav.workspaces[0].tiles[1].icon, "icons/skin/media.png")

        console.log(nav.failures === 0 ? "\nALL PASS" : "\n" + nav.failures + " FAILURE(S)")
        Qt.exit(nav.failures === 0 ? 0 : 1)
    }
}
BODY
} > "$TMP/harness.qml"

# ⚠ TIMEOUT, NOT OPTIONAL. A ReferenceError inside Component.onCompleted aborts
# it before Qt.exit() is reached, so the engine keeps running with no output and
# the test hangs rather than failing. That is not hypothetical: this list of
# extracted names fell out of step with the helpers once and cost a wedged run.
out="$(QT_QPA_PLATFORM=offscreen QT_LOGGING_RULES='qt.*=false' \
       QT_ASSUME_STDERR_HAS_CONSOLE=1 timeout 60 "$QML" "$TMP/harness.qml" 2>&1)"
rc=$?
echo "$out" | sed 's/^qml: //'
if [ $rc -eq 124 ]; then
    echo "FAIL: the harness never exited — look for a ReferenceError above," >&2
    echo "      usually a helper that was renamed but not added to the extract list." >&2
    exit 1
fi
# An uncaught error leaves rc 0 with the run incomplete, so check for it too.
if echo "$out" | grep -q "ReferenceError\|TypeError\|SyntaxError"; then
    echo "FAIL: the harness raised — see above" >&2
    exit 1
fi
exit $rc
