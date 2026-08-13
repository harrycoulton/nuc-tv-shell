// NavigationController.qml — T-010: core SELECTOR/GRID/APP_RUNNING state machine.
//
// Pure logic + Hyprland IPC + process spawning. No visuals here — SelectorBar
// and ContentGrid read this controller's properties to render.
//
// Spec deviations, flagged (CLAUDE.md rule 8):
// - T-010 only defines Escape->GRID from APP_RUNNING. Workspaces 5/6 have no
//   grid (skip it entirely per spec), so Escape there returns to SELECTOR
//   instead — the sensible extension, not covered explicitly by the ticket.
// - User explicitly asked (2026-08-13) for workspace 5 to auto-launch a
//   plain `foot` terminal on entry, as a *minimum* stand-in for T-008/T-018's
//   full 3-pane AI+user terminal layout, which isn't built yet. This spawns
//   one plain terminal, once per session, when workspace 5 is entered via
//   Down from SELECTOR. Not the real terminal-workspace behaviour — replace
//   when T-008/T-018 land.
// - Real app launching (grid Enter -> launch + track process) is T-013,
//   which depends on T-007 (real window classes) not done yet. Enter in
//   GRID state logs the command it *would* launch rather than launching it,
//   except for workspace 5's terminal special-case above.

import QtQuick
import Quickshell.Io
import Quickshell.Hyprland

Item {
    id: nav

    // ---- Config (quickshell/config.json) ----
    property var config: ({ workspaces: [] })
    readonly property var workspaces: config.workspaces || []

    FileView {
        id: configFile
        path: Qt.resolvedUrl("../config.json")
        blockLoading: true
    }

    Component.onCompleted: {
        nav.config = JSON.parse(configFile.text())
    }

    // ---- State (T-010 spec) ----
    property string state: "selector"   // "selector" | "grid" | "app_running"
    property int activeWorkspace: 1
    property int focusedTile: 0
    property int gridColumns: columnsForCount(currentTileCount())

    // Tracks whether workspace 5's stand-in terminal has been spawned this
    // session — avoids relaunching a second terminal every time you re-enter.
    property bool ws5TerminalSpawned: false

    function currentWorkspaceConfig() {
        for (let i = 0; i < workspaces.length; i++) {
            if (workspaces[i].id === activeWorkspace) return workspaces[i]
        }
        return null
    }

    function currentTileCount() {
        const ws = currentWorkspaceConfig()
        return (ws && ws.tiles) ? ws.tiles.length : 0
    }

    function columnsForCount(n) {
        if (n <= 0) return 1
        if (n <= 3) return n        // single row for small counts
        return Math.ceil(Math.sqrt(n)) // squarish grid otherwise
    }

    function logTransition(from, to, extra) {
        console.log("STATE:", from, "->", to, extra || "")
    }

    function switchWorkspace(n) {
        if (n === activeWorkspace) return
        activeWorkspace = n
        // Confirmed on-hardware: this Hyprland build's Lua config means
        // dispatch requests need a Lua dispatcher expression (hl.dsp.*),
        // NOT the classic "workspace N" string — the old format fails
        // silently (logged as a WARN, doesn't throw) and the workspace
        // never actually switches. Matches hyprland/config/binds.lua's
        // own hl.dsp.focus({workspace = i}) pattern.
        Hyprland.dispatch("hl.dsp.focus({workspace = " + n + "})")
    }

    // ---- Key routing (called from shell.qml's Keys.onPressed) ----
    function handleKey(key) {
        if (state === "selector") handleSelectorKey(key)
        else if (state === "grid") handleGridKey(key)
        else if (state === "app_running") handleAppRunningKey(key)
    }

    function handleSelectorKey(key) {
        if (key === Qt.Key_Left) {
            switchWorkspace(Math.max(1, activeWorkspace - 1)) // clamps, doesn't wrap
        } else if (key === Qt.Key_Right) {
            switchWorkspace(Math.min(6, activeWorkspace + 1))
        } else if (key === Qt.Key_Down) {
            const ws = currentWorkspaceConfig()
            if (ws && ws.type === "grid") {
                focusedTile = 0
                state = "grid"
                logTransition("selector", "grid", "(workspace " + activeWorkspace + ", tile 0)")
            } else {
                // Workspaces 5 (Terminal) and 6 (PC): no grid — release
                // keyboard straight to Hyprland/whatever's tiled there.
                state = "app_running"
                logTransition("selector", "app_running", "(workspace " + activeWorkspace + ", released to Hyprland)")
                if (activeWorkspace === 5) spawnWs5TerminalIfNeeded()
            }
        }
    }

    function handleGridKey(key) {
        const count = currentTileCount()
        if (count === 0) return
        const cols = gridColumns

        if (key === Qt.Key_Left) {
            focusedTile = Math.max(0, focusedTile - 1)
        } else if (key === Qt.Key_Right) {
            focusedTile = Math.min(count - 1, focusedTile + 1)
        } else if (key === Qt.Key_Down) {
            const next = focusedTile + cols
            if (next < count) focusedTile = next
        } else if (key === Qt.Key_Up) {
            if (focusedTile < cols) {
                state = "selector"
                logTransition("grid", "selector")
                return
            }
            focusedTile -= cols
        } else if (key === Qt.Key_Return || key === Qt.Key_Enter) {
            launchFocusedTile()
        }
    }

    function handleAppRunningKey(key) {
        if (key === Qt.Key_Escape) {
            const ws = currentWorkspaceConfig()
            const backTo = (ws && ws.type === "grid") ? "grid" : "selector"
            state = backTo
            logTransition("app_running", backTo)
        }
        // All other keys pass through untouched — this controller only
        // fires on keys shell.qml routes to it, and shell.qml stops routing
        // once keyboard focus is released (see shell.qml's keyboardFocus binding).
    }

    // ---- Launching ----
    function launchFocusedTile() {
        const ws = currentWorkspaceConfig()
        if (!ws || !ws.tiles || !ws.tiles[focusedTile]) return
        const tile = ws.tiles[focusedTile]
        // T-013 (real launch + process tracking) needs T-007's window rules
        // first — not done yet. Log intent only, for now.
        console.log("WOULD LAUNCH (T-013 not implemented yet):", tile.label, "->", tile.launch.command)
        state = "app_running"
        logTransition("grid", "app_running", "(tile: " + tile.label + ", not actually launched — see T-013)")
    }

    // T-008's real 3-pane layout (left AI terminal, right-top/right-bottom
    // quarters). The script itself is idempotent — safe to call every time
    // workspace 5 is entered, not just once per session.
    // Path is hardcoded to this machine's known repo location, matching
    // other absolute-path references throughout this project (not intended
    // to be portable across machines).
    function spawnWs5TerminalIfNeeded() {
        if (ws5TerminalSpawned) return
        ws5TerminalSpawned = true
        console.log("Workspace 5: running terminal-layout.sh (T-008)")
        ws5TerminalLayoutProcess.running = true
    }

    Process {
        id: ws5TerminalLayoutProcess
        command: ["bash", "/home/camelandpigeon/nuc-tv-shell/system/terminal-layout.sh"]
        onExited: (exitCode) => {
            if (exitCode !== 0) console.log("terminal-layout.sh exited with code", exitCode)
        }
    }
}
