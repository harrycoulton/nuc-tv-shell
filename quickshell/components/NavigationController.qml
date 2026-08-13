// NavigationController.qml — Core SELECTOR / GRID / APP_RUNNING state machine.
//
// Pure logic + Hyprland IPC + process spawning. No visuals here — SelectorBar
// and ContentGrid read this controller's properties to render.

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
        if (Hyprland.focusedWorkspace && Hyprland.focusedWorkspace.id > 0) {
            nav.activeWorkspace = Hyprland.focusedWorkspace.id
        }
    }

    // ---- Hyprland Workspace Sync ----
    function syncWorkspace(wsId) {
        if (wsId >= 1 && wsId <= 6 && nav.activeWorkspace !== wsId) {
            console.log("Syncing activeWorkspace from Hyprland:", wsId)
            nav.activeWorkspace = wsId
            nav.focusedTile = 0
            if (nav.state === "grid" || nav.state === "app_running") {
                nav.state = "selector"
            }
        }
    }

    Connections {
        target: Hyprland
        function onFocusedWorkspaceChanged() {
            if (Hyprland.focusedWorkspace && Hyprland.focusedWorkspace.id > 0) {
                syncWorkspace(Hyprland.focusedWorkspace.id)
            }
        }
        function onRawEvent(event) {
            if (!event) return
            if (event.name === "workspace") {
                const id = parseInt(event.data, 10)
                if (!isNaN(id) && id > 0) {
                    syncWorkspace(id)
                }
            } else if (event.name === "focusedmon") {
                const parts = event.data.split(",")
                if (parts.length >= 2) {
                    const id = parseInt(parts[1], 10)
                    if (!isNaN(id) && id > 0) {
                        syncWorkspace(id)
                    }
                }
            }
        }
    }

    // ---- State (T-010 spec) ----
    property string state: "selector"   // "selector" | "grid" | "app_running"
    property int activeWorkspace: 1
    property int focusedTile: 0
    property int gridColumns: columnsForCount(currentTileCount())

    // App Launcher (Workspace 6) live search support
    property string searchQuery: ""
    property int appsCount: 0
    property int appCols: 5
    signal requestLaunchApp(int index)

    // Tracks whether workspace 5's stand-in terminal has been spawned this
    // session — avoids relaunching a second terminal every time you re-enter.
    property bool ws5TerminalSpawned: false

    function currentWorkspaceConfig() {
        for (let i = 0; i < workspaces.length; i++) {
            if (workspaces[i].id === activeWorkspace) return workspaces[i]
        }
        return null
    }

    readonly property bool isGridWorkspace: {
        const ws = currentWorkspaceConfig()
        return !!(ws && (ws.type === "grid" || ws.type === "apps" || ws.type === "app-launcher" || ws.id === 6))
    }

    function currentTileCount() {
        const ws = currentWorkspaceConfig()
        if (activeWorkspace === 6 || (ws && (ws.type === "apps" || ws.type === "app-launcher"))) {
            return appsCount
        }
        return (ws && ws.tiles) ? ws.tiles.length : 0
    }

    function columnsForCount(n) {
        if (activeWorkspace === 6) return appCols
        if (n <= 0) return 1
        if (n <= 3) return n        // single row for small counts
        return Math.ceil(Math.sqrt(n)) // squarish grid otherwise
    }

    function logTransition(from, to, extra) {
        console.log("STATE:", from, "->", to, extra || "")
    }

    function returnToBar() {
        if (state === "selector") return
        const from = state
        state = "selector"
        logTransition(from, "selector", "(bar clicked)")
    }

    function switchWorkspace(n) {
        if (n === activeWorkspace) return
        activeWorkspace = n
        focusedTile = 0
        searchQuery = ""
        Hyprland.dispatch("hl.dsp.focus({workspace = " + n + "})")
    }

    // ---- Key routing (called from shell.qml's Keys.onPressed) ----
    function handleKeyEvent(event) {
        if (state === "selector") handleSelectorKey(event.key)
        else if (state === "grid") handleGridKeyEvent(event)
        else if (state === "app_running") handleAppRunningKey(event.key)
    }

    function handleKey(key) {
        handleKeyEvent({ key: key, text: "", modifiers: Qt.NoModifier })
    }

    function handleSelectorKey(key) {
        if (key === Qt.Key_Left) {
            switchWorkspace(Math.max(1, activeWorkspace - 1))
        } else if (key === Qt.Key_Right) {
            switchWorkspace(Math.min(6, activeWorkspace + 1))
        } else if (key === Qt.Key_Down) {
            const ws = currentWorkspaceConfig()
            if (activeWorkspace === 5) {
                state = "app_running"
                logTransition("selector", "app_running", "(workspace 5, leftmost terminal)")
                spawnWs5TerminalIfNeeded()
                Hyprland.dispatch("hl.dsp.focus({ window = 'title:nuc-ai-terminal' })")
            } else if (activeWorkspace === 6 || (ws && (ws.type === "apps" || ws.type === "app-launcher"))) {
                searchQuery = ""
                focusedTile = 0
                state = "grid"
                logTransition("selector", "grid", "(workspace 6 apps list, tile 0)")
            } else if (ws && ws.type === "grid") {
                focusedTile = 0
                state = "grid"
                logTransition("selector", "grid", "(workspace " + activeWorkspace + ", tile 0)")
            } else {
                logTransition("selector", "selector", "(workspace " + activeWorkspace + " has no real content yet)")
            }
        }
    }

    function handleGridKeyEvent(event) {
        const key = event.key
        const count = currentTileCount()
        const cols = (activeWorkspace === 6) ? appCols : gridColumns

        // Workspace 6: Live text search input
        if (activeWorkspace === 6) {
            if (key === Qt.Key_Backspace) {
                if (searchQuery.length > 0) {
                    searchQuery = searchQuery.slice(0, -1)
                    focusedTile = 0
                }
                return
            }

            // Printable character typing
            if (event.text && event.text.length > 0 && event.text.charCodeAt(0) >= 32 && event.text.charCodeAt(0) !== 127) {
                searchQuery += event.text
                focusedTile = 0
                return
            }
        }

        if (key === Qt.Key_Left) {
            focusedTile = Math.max(0, focusedTile - 1)
        } else if (key === Qt.Key_Right) {
            focusedTile = Math.min(Math.max(0, count - 1), focusedTile + 1)
        } else if (key === Qt.Key_Down) {
            const next = focusedTile + cols
            if (next < count) {
                focusedTile = next
            } else if (focusedTile < count - 1) {
                focusedTile = count - 1
            }
        } else if (key === Qt.Key_Up) {
            if (focusedTile < cols) {
                state = "selector"
                logTransition("grid", "selector")
                return
            }
            focusedTile -= cols
        } else if (key === Qt.Key_Return || key === Qt.Key_Enter) {
            if (activeWorkspace === 6) {
                requestLaunchApp(focusedTile)
            } else {
                launchFocusedTile()
            }
        } else if (key === Qt.Key_Escape) {
            if (activeWorkspace === 6 && searchQuery.length > 0) {
                searchQuery = ""
                focusedTile = 0
            } else {
                state = "selector"
                logTransition("grid", "selector")
            }
        }
    }

    function handleAppRunningKey(key) {
        if (key === Qt.Key_Escape) {
            const ws = currentWorkspaceConfig()
            const backTo = (ws && (ws.type === "grid" || ws.type === "apps" || ws.type === "app-launcher" || ws.id === 6)) ? "grid" : "selector"
            state = backTo
            logTransition("app_running", backTo)
        }
    }

    // ---- Launching ----
    function launchFocusedTile() {
        const ws = currentWorkspaceConfig()
        if (!ws || !ws.tiles || !ws.tiles[focusedTile]) return
        const tile = ws.tiles[focusedTile]
        console.log("WOULD LAUNCH (T-013 not implemented yet):", tile.label, "->", tile.launch.command)
    }

    // T-008's real 3-pane layout (left AI terminal, right-top/right-bottom quarters).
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
            Hyprland.dispatch("hl.dsp.focus({ window = 'title:nuc-ai-terminal' })")
        }
    }
}
