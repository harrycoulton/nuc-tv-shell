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
        refreshOpenApps()

        // If quickshell is (re)starting while a real window is already
        // mapped on the current workspace — an app left running, or ws5's
        // terminals — start in app_running instead of the "selector"
        // default. Otherwise the bar would forcibly grab exclusive
        // keyboard and paint itself over whatever's already on screen
        // until the user manually navigates back down into it.
        const toplevels = (Hyprland.toplevels && Hyprland.toplevels.values) ? Hyprland.toplevels.values : []
        const hasRealWindow = toplevels.some(t => t && t.workspace && t.workspace.id === nav.activeWorkspace)
        if (hasRealWindow) {
            nav.state = "app_running"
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
            } else if (event.name === "openwindow") {
                // "openwindow>>ADDRESS,WORKSPACENAME,CLASS,TITLE"
                Qt.callLater(refreshOpenApps)
                if (pendingWs6Launch) {
                    const parts = event.data.split(",")
                    const addr = normalizeAddress(parts[0] || "")
                    const wsName = parts[1] || ""
                    if (addr.length > 0 && wsName === "6") {
                        pendingWs6Launch = false
                        launchTimeoutTimer.stop()
                        focusApp(addr)
                    }
                }
            } else if (event.name === "closewindow" || event.name === "movewindow") {
                Qt.callLater(refreshOpenApps)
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

    // ---- Workspace 6 (PC) open-app tracking, for the taskbar ----
    // Windows currently open on workspace 6, as [{ address, title, appClass }].
    // Rebuilt from Hyprland.toplevels whenever a relevant IPC event fires
    // (see the rawEvent handler above) rather than tracked incrementally,
    // so it stays accurate even for windows that ended up on ws6 some
    // other way (e.g. a stray window left over from earlier testing).
    property var openApps: []
    property string focusedAppAddress: ""
    // Armed right before spawning a new app from the ws6 grid; consumed by
    // the next "openwindow" event that lands on workspace 6.
    property bool pendingWs6Launch: false

    function normalizeAddress(addr) {
        if (!addr) return ""
        return addr.startsWith("0x") ? addr : "0x" + addr
    }

    // A window counts as "minimized" purely from live Hyprland state (its
    // own floating flag) rather than a separate tracked list — see
    // minimizeApp()/restoring in focusAppTimer below, which are the only
    // things that ever float a ws6 window. Ground-truth-driven the same way
    // spawnWs5TerminalIfNeeded() is: nothing to get out of sync on a
    // quickshell restart, a crash, or a window someone floated by hand.
    function refreshOpenApps() {
        const all = (Hyprland.toplevels && Hyprland.toplevels.values) ? Hyprland.toplevels.values : []
        const list = []
        for (let i = 0; i < all.length; i++) {
            const t = all[i]
            if (!t || !t.workspace || t.workspace.id !== 6) continue
            const ipc = t.lastIpcObject || {}
            list.push({
                // t.address from Hyprland.toplevels doesn't reliably carry the
                // "0x" prefix hl.dsp.focus({window='address:...'}) requires.
                // Normalizing here (not just in the openwindow event path)
                // means PCTaskbar's click handler — which reads straight from
                // this list — always gets a dispatchable address. Skipping
                // this was the actual cause of the "navigation broken" issue
                // earlier: focusApp() set state to app_running and released
                // Quickshell's keyboard grab BEFORE checking whether the
                // Hyprland-side focus dispatch actually succeeded, so a
                // malformed address left nothing holding the keyboard at all.
                address: normalizeAddress(t.address),
                title: t.title || "",
                appClass: ipc.class || "",
                pid: ipc.pid || 0,
                minimized: !!ipc.floating,
                tileX: (ipc.at && ipc.at.length > 0) ? ipc.at[0] : 999999
            })
        }
        // Taskbar order follows actual on-screen tile order (left to right),
        // minimized windows last — not raw Hyprland IPC list order, which
        // doesn't necessarily match the tile layout. This is what keeps the
        // taskbar pill order and the physical left/right tile order in sync
        // regardless of what order windows were opened/restored in.
        list.sort((a, b) => {
            if (a.minimized !== b.minimized) return a.minimized ? 1 : -1
            return a.tileX - b.tileX
        })
        openApps = list

        if (focusedAppAddress.length > 0 && !list.some(a => a.address === focusedAppAddress)) {
            focusedAppAddress = ""
        }

        // Nothing left open on ws6 while we're sitting in app_running (e.g.
        // the last app was closed) — fall back to the launcher grid instead
        // of showing a stuck-blank overlay.
        if (activeWorkspace === 6 && state === "app_running" && list.length === 0) {
            state = "grid"
        }
    }

    // Brings a specific open ws6 window to the front: focuses workspace 6,
    // releases Quickshell's keyboard grab, then (after a short delay — see
    // focusAppTimer) focuses and fullscreens the window by address.
    //
    // The delay is necessary, not cosmetic: Hyprland's window-targeted
    // dispatchers (focus-by-selector, fullscreen) only affect the ACTUAL
    // compositor-focused window, and while Quickshell's bar surface holds
    // WlrKeyboardFocus.Exclusive (selector/grid states) `hyprctl
    // activewindow` reports none at all — confirmed live via `hyprctl
    // repl`/`hyprctl activewindow` while testing. Firing the dispatch in
    // the same tick as releasing the grab races the Wayland round-trip
    // that actually hands focus back to a real window, so the dispatch
    // silently no-ops. Waiting one short timer tick avoids that race.
    function focusApp(address) {
        if (!address) return
        if (activeWorkspace !== 6) activeWorkspace = 6
        Hyprland.dispatch("hl.dsp.focus({workspace = 6})")
        state = "app_running"
        focusedAppAddress = address
        focusAppTimer.pendingAddress = address
        focusAppTimer.restart()
    }

    // Focuses the launched/clicked window by address — deliberately does NOT
    // force fullscreen (reverted per user request 2026-08-13). ws6 apps now
    // stay in normal dwindle tiling; the taskbar (PCTaskbar.qml) is how you
    // switch between them, matching CLAUDE.md's "desktop mode" description.
    //
    // If the target was minimized (parked off-screen, floating — see
    // minimizeApp()), focusing it also un-floats it, which is what actually
    // rejoins it to the dwindle tile ("restore"/"maximize").
    Timer {
        id: focusAppTimer
        interval: 180
        repeat: false
        property string pendingAddress: ""
        onTriggered: {
            if (pendingAddress.length === 0) return
            const wasMinimized = openApps.some(a => a.address === pendingAddress && a.minimized)
            Hyprland.dispatch("hl.dsp.focus({ window = 'address:" + pendingAddress + "' })")
            if (wasMinimized) {
                Hyprland.dispatch("hl.dsp.window.float()")
            }
            pendingAddress = ""
        }
    }

    // Closes a specific ws6 window by PID rather than Hyprland's own
    // window.close({window=...}) dispatcher — checkpoint history (T-008)
    // found that dispatcher only reliably closes whatever's currently
    // focused and silently ignores an explicit target otherwise. Killing by
    // PID (SIGTERM, which well-behaved GUI apps treat as a graceful close
    // request, same as terminal-layout.sh already relies on) works
    // regardless of focus.
    function closeApp(address) {
        if (!address) return
        const app = openApps.find(a => a.address === address)
        if (!app || !app.pid) return
        closeAppProcess.command = ["kill", String(app.pid)]
        closeAppProcess.running = true
    }

    Process {
        id: closeAppProcess
        onExited: Qt.callLater(refreshOpenApps)
    }

    // Taskbar-click entry point (Windows-taskbar-style toggle): clicking the
    // currently-focused app's pill minimizes it; clicking any other pill
    // (minimized or just unfocused-but-tiled) focuses/restores it.
    function toggleApp(address) {
        if (!address) return
        if (focusedAppAddress === address) {
            minimizeApp(address)
        } else {
            focusApp(address)
        }
    }

    // "Minimize": float the window (pulls it out of the dwindle tile, so the
    // remaining tiled windows reflow to use the freed space), then shrink it
    // to a barely-visible size. Restoring (see focusAppTimer above) un-floats
    // it, which reinserts it into the tile — Hyprland recalculates a real
    // tiled size at that point, so the tiny floating size never matters.
    //
    // Deliberately NOT "move it off-screen": hl.dsp.window.move only takes
    // { direction = "left"|... } (a tiling-relative swap), there's no
    // absolute x/y in this Hyprland build's Lua dispatcher API — confirmed
    // by probing on a disposable throwaway window on an empty workspace, not
    // on anything real, after the last live-testing mistake. Shrinking via
    // resize (which DOES take an absolute { x, y } size) gets a very similar
    // visual result without needing a dispatcher that doesn't exist here.
    readonly property int minimizeSizePx: 4

    function minimizeApp(address) {
        if (!address) return
        if (focusedAppAddress === address) focusedAppAddress = ""
        minimizeTimer.pendingAddress = address
        minimizeTimer.restart()
    }

    Timer {
        id: minimizeTimer
        interval: 120
        repeat: false
        property string pendingAddress: ""
        onTriggered: {
            if (pendingAddress.length === 0) return
            Hyprland.dispatch("hl.dsp.focus({ window = 'address:" + pendingAddress + "' })")
            Hyprland.dispatch("hl.dsp.window.float()")
            Hyprland.dispatch("hl.dsp.window.resize({ x = " + minimizeSizePx + ", y = " + minimizeSizePx + ", relative = false, window = 'address:" + pendingAddress + "' })")
            pendingAddress = ""
        }
    }

    // Called by PCWorkspace right before it actually spawns a new app.
    // Order matters: workspace + keyboard-grab release happen BEFORE the
    // process is spawned, not after, so the new window doesn't map while
    // Quickshell is still holding exclusive keyboard focus (the same race
    // described on focusApp() above, but for a window that doesn't exist
    // yet — this is why launchApp() used to set state after execute()).
    function beginAppLaunch() {
        if (activeWorkspace !== 6) activeWorkspace = 6
        Hyprland.dispatch("hl.dsp.focus({workspace = 6})")
        state = "app_running"
        pendingWs6Launch = true
        launchTimeoutTimer.restart()
    }

    Timer {
        id: launchTimeoutTimer
        interval: 10000
        repeat: false
        onTriggered: {
            if (!pendingWs6Launch) return
            pendingWs6Launch = false
            console.log("ws6: timed out waiting for the launched app's window")
            if (activeWorkspace === 6 && state === "app_running") {
                state = "grid"
            }
        }
    }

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
    //
    // Deliberately no QML-side "already spawned this session" gate — that
    // used to be a one-shot boolean, which meant if the terminals ever died
    // (crash, manual close, machine reboot) while quickshell itself kept
    // running, re-entering workspace 5 silently did nothing forever (fixed
    // 2026-08-13). terminal-layout.sh already does the real idempotency
    // check against live Hyprland state (no-op if all 3 panes exist,
    // rebuild if 0 or partial) — always deferring to it here means re-entry
    // is a cheap no-op when everything's healthy, and self-heals otherwise.
    function spawnWs5TerminalIfNeeded() {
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
