#!/usr/bin/env bash
# test-workspace-order.sh — T-078. Prove that workspace ORDER is the array
# position and `id` is just the Hyprland number, with no arithmetic between them.
#
#   ./system/testing/test-workspace-order.sh
#
# ---- Why this gets a test and not a comment ----
# The bug this guards against does not announce itself. Before T-078, `id` meant
# the Hyprland number AND the position AND the sort order at the same time, so
# left/right navigated with `activeWorkspace ± 1` and the sync guard was a
# `1 <= id <= count` range check. Both are correct for exactly as long as ids
# happen to be contiguous and in array order. The moment they are not, nothing
# throws — you just arrive on the wrong page. That is the same class of silent
# failure that put a stale `switchWorkspace(3)` in VpnStatusIndicator for days
# (see workspaceIdForKey's comment), and it is why CLAUDE.md hard rule 3 exists.
#
# ---- How it works ----
# The function bodies are EXTRACTED VERBATIM from NavigationController.qml at
# run time by brace-matching, then run under Qt's own JS engine. Nothing is
# reimplemented here, so the test cannot drift from the source and quietly keep
# passing against a copy. If you rename or delete one of the functions, the
# extraction fails loudly rather than testing nothing.
#
# Headless: QT_QPA_PLATFORM=offscreen. It never opens a surface, so it does NOT
# take the keyboard grab and is safe to run on the box while the shell is up
# (CLAUDE.md hard rule 4). It reads one file and writes only to a temp dir.
#
# What it does NOT prove: that the compositor follows. A reorder also has to
# move the Hyprland-side window rules, which are still hand-maintained until
# T-079. Landing a real window on a real workspace is that ticket's acceptance
# test, not this one's.
set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SRC="$REPO/quickshell/components/NavigationController.qml"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

QML=""
for c in /usr/lib/qt6/bin/qml "$(command -v qml 2>/dev/null)"; do
    [ -n "$c" ] && [ -x "$c" ] && QML="$c" && break
done
if [ -z "$QML" ]; then
    echo "SKIP: no qt6 qml runtime found (expected /usr/lib/qt6/bin/qml)" >&2
    exit 0
fi
[ -r "$SRC" ] || { echo "FAIL: cannot read $SRC" >&2; exit 1; }

# ---- Extract the functions under test, by brace matching ----
python3 - "$SRC" "$TMP/fns.js" <<'PY'
import io, sys
src = io.open(sys.argv[1], encoding="utf-8").read()

def grab(name):
    marker = "    function %s(" % name
    if marker not in src:
        sys.exit("FAIL: %s() not found in NavigationController.qml — "
                 "renamed or removed? Update this test deliberately." % name)
    i = src.index(marker)
    depth, started = 0, False
    for j in range(i, len(src)):
        if src[j] == "{":
            depth += 1; started = True
        elif src[j] == "}":
            depth -= 1
            if started and depth == 0:
                return src[i:j+1]
    sys.exit("FAIL: unbalanced braces extracting %s()" % name)

names = ["indexForId", "idForIndex", "idForStep", "workspaceIdForKey",
         "workspaceIdForRole", "homeWorkspaceId"]
io.open(sys.argv[2], "w", encoding="utf-8").write("\n\n".join(grab(n) for n in names))
print("extracted: " + ", ".join(n + "()" for n in names))
PY
[ -s "$TMP/fns.js" ] || exit 1

# ---- Build the harness around them ----
{
cat <<'HDR'
import QtQuick

// Root is named `nav` so the extracted bodies' `nav.workspaces` /
// `nav.activeWorkspace` references resolve exactly as they do in the real file.
Item {
    id: nav
    property var workspaces: []
    property int activeWorkspace: 1
    property int failures: 0

    function eq(label, got, want) {
        const ok = String(got) === String(want)
        if (!ok) nav.failures++
        console.log((ok ? "PASS  " : "FAIL  ") + label + "   got=" + got + " want=" + want)
    }

HDR
cat "$TMP/fns.js"
cat <<'BODY'

    Component.onCompleted: {
        // ---- 1. Today's config: ids 1..6, in order. Must be unchanged. ----
        nav.workspaces = [
            { id: 1, key: "media" }, { id: 2, key: "audio" }, { id: 3, key: "gaming" },
            { id: 4, key: "util" },  { id: 5, key: "pc" },    { id: 6, key: "terminal" }
        ]
        nav.activeWorkspace = 1
        eq("live config: right from the first", idForStep(1), 2)
        eq("live config: left from the first clamps", idForStep(-1), 1)
        nav.activeWorkspace = 6
        eq("live config: right from the last clamps", idForStep(1), 6)
        eq("live config: left from the last", idForStep(-1), 5)
        nav.activeWorkspace = 3
        eq("live config: index of id 3", indexForId(3), 2)
        eq("live config: key lookup unaffected", workspaceIdForKey("pc"), 5)
        eq("live config: home is media", homeWorkspaceId(), 1)

        // ---- 2. Reordered WITHOUT renumbering — the point of the ticket. ----
        // Gaming moves to the front and keeps id 3. Under the old ± 1 logic
        // this walked 3 -> 2 -> 1, i.e. Gaming -> Audio -> Media: the OLD
        // order, silently, no matter what the bar was showing.
        nav.workspaces = [
            { id: 3, key: "gaming" }, { id: 1, key: "media" }, { id: 2, key: "audio" },
            { id: 4, key: "util" },   { id: 5, key: "pc" },    { id: 6, key: "terminal" }
        ]
        nav.activeWorkspace = 3
        eq("reordered: gaming sits at position 0", indexForId(3), 0)
        eq("reordered: left from gaming clamps to itself", idForStep(-1), 3)
        eq("reordered: right from gaming reaches media", idForStep(1), 1)
        nav.activeWorkspace = 1
        eq("reordered: left from media goes BACK to gaming", idForStep(-1), 3)
        eq("reordered: right from media reaches audio", idForStep(1), 2)
        eq("reordered: home follows position, not id", homeWorkspaceId(), 3)
        eq("reordered: key lookup still finds pc", workspaceIdForKey("pc"), 5)

        // ---- 3. Sparse ids — what the old range guard rejected outright. ----
        // A deleted-and-recreated workspace, or one added after a gap, is a
        // perfectly ordinary state once ids stop being positions.
        nav.workspaces = [ { id: 2, key: "a" }, { id: 9, key: "b" }, { id: 40, key: "c" } ]
        nav.activeWorkspace = 9
        eq("sparse: id 40 is recognised", indexForId(40) >= 0, true)
        eq("sparse: right from 9 reaches 40", idForStep(1), 40)
        eq("sparse: left from 9 reaches 2", idForStep(-1), 2)
        eq("sparse: id 3 is correctly unknown", indexForId(3), -1)
        eq("sparse: idForIndex refuses out of range", idForIndex(7), -1)

        // ---- 4. Degenerate configs must decline, not guess. ----
        nav.workspaces = []
        eq("empty: indexForId declines", indexForId(1), -1)
        eq("empty: idForStep declines", idForStep(1), -1)
        eq("empty: homeWorkspaceId falls back to 1", homeWorkspaceId(), 1)
        nav.workspaces = [ { id: 5, key: "only" } ]
        nav.activeWorkspace = 5
        eq("single: left clamps to self", idForStep(-1), 5)
        eq("single: right clamps to self", idForStep(1), 5)

        // ---- 5. Roles: behaviour survives a rename and a reorder (T-080). ----
        // Before roles, `key === "util"` gated the settings page, so renaming
        // the workspace turned the settings page off and the VPN readout's jump
        // landed nowhere. Nothing threw; the button just stopped working.
        nav.workspaces = [
            { id: 1, key: "media" },
            { id: 4, key: "util",     role: "settings" },
            { id: 5, key: "pc",       role: "desktop" },
            { id: 6, key: "terminal", role: "terminal" }
        ]
        eq("roles: settings found", workspaceIdForRole("settings"), 4)
        eq("roles: desktop found", workspaceIdForRole("desktop"), 5)
        eq("roles: terminal found", workspaceIdForRole("terminal"), 6)
        eq("roles: an absent role declines", workspaceIdForRole("nonesuch"), -1)
        eq("roles: a page with no role is not matched", workspaceIdForRole(undefined), -1)

        // Rename every key, keep the roles. Everything role-driven must hold.
        nav.workspaces = [
            { id: 1, key: "films" },
            { id: 4, key: "preferences", role: "settings" },
            { id: 5, key: "workbench",   role: "desktop" },
            { id: 6, key: "console",     role: "terminal" }
        ]
        eq("renamed: settings still reachable", workspaceIdForRole("settings"), 4)
        eq("renamed: desktop still reachable", workspaceIdForRole("desktop"), 5)
        eq("renamed: the OLD key is now absent", workspaceIdForKey("util"), -1)

        // Reordered as well — role lookup is a scan, not a position.
        nav.workspaces = [
            { id: 6, key: "console",     role: "terminal" },
            { id: 4, key: "preferences", role: "settings" },
            { id: 1, key: "films" },
            { id: 5, key: "workbench",   role: "desktop" }
        ]
        eq("renamed+reordered: settings still 4", workspaceIdForRole("settings"), 4)
        eq("renamed+reordered: terminal still 6", workspaceIdForRole("terminal"), 6)

        // ---- 6. activeWorkspace no longer in the list (config edited live). ----
        // Declining is what lets syncWorkspace re-seed from Hyprland instead of
        // stepping away from a workspace that does not exist.
        nav.workspaces = [ { id: 1, key: "a" }, { id: 2, key: "b" } ]
        nav.activeWorkspace = 77
        eq("stale active: idForStep declines", idForStep(1), -1)

        console.log(nav.failures === 0
                    ? "\nALL PASS"
                    : "\n" + nav.failures + " FAILURE(S)")
        Qt.exit(nav.failures === 0 ? 0 : 1)
    }
}
BODY
} > "$TMP/harness.qml"

# QT_ASSUME_STDERR_HAS_CONSOLE is required or the qml runtime silently discards
# console.log and the run looks like a clean pass with no output at all.
# qt.*=false suppresses the platform plugin's own debug spew.
QT_QPA_PLATFORM=offscreen \
QT_LOGGING_RULES='qt.*=false' \
QT_ASSUME_STDERR_HAS_CONSOLE=1 \
    "$QML" "$TMP/harness.qml" 2>&1 | sed 's/^qml: //'

exit "${PIPESTATUS[0]}"
