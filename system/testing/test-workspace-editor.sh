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
           "cycleWorkspaceIcon", "addTileFromEntry"]]
io.open(out, "w", encoding="utf-8").write("\n\n".join(parts))
print("extracted setWorkspaces() + 9 editor helpers")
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

        console.log(nav.failures === 0 ? "\nALL PASS" : "\n" + nav.failures + " FAILURE(S)")
        Qt.exit(nav.failures === 0 ? 0 : 1)
    }
}
BODY
} > "$TMP/harness.qml"

QT_QPA_PLATFORM=offscreen QT_LOGGING_RULES='qt.*=false' QT_ASSUME_STDERR_HAS_CONSOLE=1 \
    "$QML" "$TMP/harness.qml" 2>&1 | sed 's/^qml: //'
exit "${PIPESTATUS[0]}"
