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
        adoptRunningAppState("startup")

        // Hyprland.toplevels/focusedWorkspace aren't guaranteed populated at
        // this exact synchronous tick — confirmed via logging: this whole
        // block can see 0 windows even when real ones are already open,
        // because Quickshell's Hyprland IPC connection needs an async
        // round-trip to sync its initial state. activeWorkspace self-heals
        // moments later via the focusedWorkspace-changed event, but nothing
        // re-triggers refreshOpenApps() the same way — a real open/close/
        // move event does, but pre-existing windows never fire one — so the
        // ws6 taskbar could get stuck reporting zero apps forever. Retrying
        // once, shortly after startup, catches up once the IPC data lands.
        startupRefreshTimer.start()
    }

    Timer {
        id: startupRefreshTimer
        interval: 700
        repeat: false
        onTriggered: {
            if (Hyprland.focusedWorkspace && Hyprland.focusedWorkspace.id > 0) {
                nav.activeWorkspace = Hyprland.focusedWorkspace.id
            }
            refreshOpenApps()
            // The startup promote above almost always sees an empty toplevel
            // list (same async-IPC race the comment there describes), so retry
            // it here once the data has actually landed. refreshOpenApps() can
            // only ever demote app_running -> grid, never promote, so without
            // this retry a quickshell restart while an app is fullscreen left
            // the shell stuck in "selector" and ContentGrid's opaque backdrop
            // painted straight over the still-running app — a black screen
            // with no way back, since "selector" also grabs the keyboard.
            adoptRunningAppState("startup catch-up")
        }
    }

    // Set once the user actually drives the shell, so the startup catch-up
    // above can never yank them out of a state they chose themselves in the
    // first few hundred milliseconds.
    property bool userInteracted: false

    // A launch is in flight: the command has been run but the window hasn't
    // mapped yet. Keeps the grid backdrop up so the bare desktop never shows
    // through, and lets the UI say what it's waiting for.
    property bool launching: false
    property string launchingLabel: ""

    // Fallback so a failed launch can't strand the user on a "Launching…"
    // screen forever — if no window has mapped by now, drop back to the grid.
    Timer {
        id: launchTimeout
        interval: 30000
        repeat: false
        onTriggered: {
            if (nav.launching) {
                console.log("LAUNCH TIMEOUT: no window mapped for", nav.launchingLabel, "- returning to grid")
                nav.launching = false
                nav.launchingLabel = ""
            }
        }
    }

    // Promote into app_running when a real window is already mapped on the
    // active workspace. Deliberately NOT called from refreshOpenApps(): sitting
    // in "grid" with an app running behind is a legitimate state, and promoting
    // on every window event would drag the user out of it.
    function adoptRunningAppState(reason) {
        if (userInteracted) return
        if (state !== "selector") return
        const toplevels = (Hyprland.toplevels && Hyprland.toplevels.values) ? Hyprland.toplevels.values : []
        const hasRealWindow = toplevels.some(t => t && t.workspace && t.workspace.id === nav.activeWorkspace)
        if (hasRealWindow) {
            state = "app_running"
            logTransition("selector", "app_running",
                          "(" + reason + ": window already open on workspace " + activeWorkspace + ")")
        }
    }

    // ---- Hyprland Workspace Sync ----
    function syncWorkspace(wsId) {
        if (wsId >= 1 && wsId <= 7 && nav.activeWorkspace !== wsId) {
            console.log("Syncing activeWorkspace from Hyprland:", wsId)
            nav.activeWorkspace = wsId
            nav.focusedTile = 0
            // Recount for the workspace we just landed on — a workspace switch
            // changes how many windows are "on the active workspace" without
            // firing any open/close event, so refreshOpenApps() alone would
            // leave the bar reserving space based on the workspace we left.
            nav.activeWorkspaceWindowCount = nav.countWindowsOnActiveWorkspace()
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

                // A window appearing on the workspace the user is looking at
                // means there is now something to show, so hand the screen over
                // to it. Without this, anything launched outside the shell (a
                // terminal, a script, autostart) left the state machine in
                // "selector"/"grid" — the grid kept its opaque backdrop mapped
                // over the new window and the bar kept reserving 300px, so the
                // app was both hidden and mis-sized at 3838x1858.
                //
                // Safe to leave by design: returnToBar() (Super+Space/Escape/H/
                // BackSpace, and the Rii's media keys) always forces state back
                // to "selector", so this can never trap the user in an app.
                {
                    const parts = (event.data || "").split(",")
                    const wsName = parts[1] || ""
                    if (wsName === String(activeWorkspace) && state !== "app_running") {
                        logTransition(state, "app_running",
                                      "(window opened on active workspace " + activeWorkspace + ")")
                        // ORDER IS LOAD-BEARING — set the state FIRST.
                        //
                        // shell.qml's `steppedAside` is
                        //     (state === "app_running" || launching) && !terminal
                        // and QML re-evaluates bindings on every assignment. So
                        // clearing `launching` before setting the state leaves
                        // one frame where BOTH are false, the bar reclaims its
                        // exclusive zone, and the app is resized smaller. Kodi
                        // does not recover from that: its Wayland surface went
                        // 2560x1440 -> 2550x1397 and stayed there, rendering a
                        // black screen for the rest of the session while
                        // remaining fully alive and responsive over JSON-RPC.
                        // That cost hours of misdiagnosis — it looked like a
                        // Flatpak/GPU problem and was neither.
                        state = "app_running"
                        launching = false
                        launchingLabel = ""
                        launchTimeout.stop()
                    }
                }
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
            } else if (event.name === "custom" && event.data === "focusbar") {
                returnToBar()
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
    signal requestBarFocus()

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
                tileX: (ipc.at && ipc.at.length > 0) ? ipc.at[0] : 999999
            })
        }
        // Taskbar order follows actual on-screen tile order (left to right)
        // rather than raw Hyprland IPC list order, which doesn't necessarily
        // match the tile layout. This is what keeps the taskbar pill order
        // and the physical left/right tile order in sync.
        list.sort((a, b) => a.tileX - b.tileX)
        openApps = list
        activeWorkspaceWindowCount = countWindowsOnActiveWorkspace()
        console.log("refreshOpenApps: ws6 window count =", list.length,
                    "activeWorkspace =", activeWorkspace,
                    "windowsOnActiveWs =", activeWorkspaceWindowCount)

        if (focusedAppAddress.length > 0 && !list.some(a => a.address === focusedAppAddress)) {
            focusedAppAddress = ""
        }

        // Nothing left open while we're sitting in app_running (e.g.
        // the last app was closed) — fall back to the grid instead
        // of showing a stuck-blank overlay.
        if (state === "app_running" && activeWorkspace !== 5 && activeWorkspace !== 7) {
            const count = (activeWorkspace === 6) ? list.length : countWindowsOnActiveWorkspace()
            if (count === 0) {
                state = "grid"
                logTransition("app_running", "grid", "(no windows left on workspace " + activeWorkspace + ")")
            }
        }
    }

    // Reactive mirror of countWindowsOnActiveWorkspace(), refreshed by
    // refreshOpenApps() on every open/close/move event.
    //
    // shell.qml's bar binds its exclusive zone to this. A plain function call
    // can't be used there — QML bindings don't re-evaluate when the underlying
    // Hyprland state changes, so the bar would keep reserving 300px after an
    // app opened and the app would tile to 3838x1858 forever.
    //
    // Deliberately NOT driven off nav.state: state only reaches "app_running"
    // when the shell itself launched the app, so anything started from a
    // terminal, a script or an autostart would never release the zone.
    property int activeWorkspaceWindowCount: 0

    function countWindowsOnActiveWorkspace() {
        const all = (Hyprland.toplevels && Hyprland.toplevels.values) ? Hyprland.toplevels.values : []
        let count = 0
        for (let i = 0; i < all.length; i++) {
            if (all[i] && all[i].workspace && all[i].workspace.id === activeWorkspace) {
                count++
            }
        }
        return count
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
        console.log("focusApp: called with", address, "current state:", state, "activeWorkspace:", activeWorkspace)
        if (!address) return
        if (activeWorkspace !== 6) activeWorkspace = 6
        Hyprland.dispatch("hl.dsp.focus({workspace = 6})")
        state = "app_running"
        focusedAppAddress = address
        focusAppTimer.pendingAddress = address
        focusAppTimer.restart()
        console.log("focusApp: state now", state, "- timer armed for", address)
    }

    // Focuses the launched/clicked window by address — deliberately does NOT
    // force fullscreen (reverted per user request 2026-08-13). ws6 apps now
    // stay in normal dwindle tiling; the taskbar (PCTaskbar.qml) is how you
    // switch between them, matching CLAUDE.md's "desktop mode" description.
    Timer {
        id: focusAppTimer
        interval: 180
        repeat: false
        property string pendingAddress: ""
        onTriggered: {
            if (pendingAddress.length === 0) return
            console.log("focusAppTimer: dispatching window focus for", pendingAddress)
            Hyprland.dispatch("hl.dsp.focus({ window = 'address:" + pendingAddress + "' })")
            pendingAddress = ""
        }
    }

    // Fires a window-title focus dispatch after a short delay rather than in
    // the same tick as releasing barWindow's exclusive keyboard grab
    // (nav.state -> "app_running", see shell.qml's WlrLayershell.keyboardFocus
    // binding). Same race as focusApp()/focusAppTimer above: dispatching in
    // the same tick races the Wayland round-trip that hands real keyboard
    // focus back from Quickshell's surface to a window, so the dispatch can
    // silently no-op — and Hyprland then falls back to whatever window it
    // last actually focused, which can be on a different workspace entirely
    // (confirmed cause of "arrow-down on ws7 jumps back to ws5": ws7's
    // terminal had never held real Hyprland focus before, so the fallback
    // landed on ws5's nuc-ai-terminal instead). Used by both the ws5 and
    // ws7 selector-Down handlers.
    Timer {
        id: focusWindowTitleTimer
        interval: 180
        repeat: false
        property string pendingTitle: ""
        onTriggered: {
            if (pendingTitle.length === 0) return
            Hyprland.dispatch("hl.dsp.focus({ window = 'title:" + pendingTitle + "' })")
            pendingTitle = ""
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
        console.log("closeApp: called with", address, "openApps addresses:", JSON.stringify(openApps.map(a => a.address)))
        if (!address) return
        const app = openApps.find(a => a.address === address)
        if (!app || !app.pid) return
        console.log("closeApp: killing pid", app.pid)
        closeAppProcess.command = ["kill", String(app.pid)]
        closeAppProcess.running = true
    }

    Process {
        id: closeAppProcess
        onExited: Qt.callLater(refreshOpenApps)
    }

    // Taskbar-click entry point. Minimize/restore was attempted (float the
    // window out of the tile + shrink it) and reverted 2026-08-13: the
    // no-window-param dispatchers this needs (float(), etc.) only ever act
    // on whatever Hyprland currently considers "the active window", and
    // that repeatedly proved unreliable to steer correctly even after an
    // explicit focus-by-address — it landed on the wrong window more than
    // once during testing, including this session's own terminal, twice.
    // Not safe to ship on this Hyprland build's API as currently understood.
    // Plain focus-switching (below) is solid and doesn't touch floating at
    // all. Named toggleApp() rather than inlined into PCTaskbar so a future,
    // more reliable minimize/restore implementation has just this one
    // function to change.
    function toggleApp(address) {
        console.log("toggleApp: called with", address)
        focusApp(address)
    }

    // Called before launching an app on ws6 or opening Rofi.
    // Order matters: workspace + keyboard-grab release happen BEFORE the
    // process is spawned, not after, so the new window doesn't map while
    // Quickshell is still holding exclusive keyboard focus.
    function beginAppLaunch() {
        if (activeWorkspace !== 6) activeWorkspace = 6
        Hyprland.dispatch("hl.dsp.focus({workspace = 6})")
        state = "app_running"
        pendingWs6Launch = true
        launchTimeoutTimer.restart()
    }

    Process {
        id: appLauncherProcess
        command: ["/home/camelandpigeon/nuc-tv-shell/system/app-launcher.sh"]
        onExited: (code, status) => {
            console.log("app-launcher.sh exited with code:", code)
            Qt.callLater(() => {
                refreshOpenApps()
                if (activeWorkspace === 6 && countWindowsOnActiveWorkspace() === 0 && state !== "selector") {
                    returnToBar()
                }
            })
        }
    }

    function launchAppLauncher() {
        console.log("launchAppLauncher: spawning rofi/app-launcher.sh")
        beginAppLaunch()
        appLauncherProcess.running = false
        appLauncherProcess.running = true
    }

    Timer {
        id: launchTimeoutTimer
        interval: 15000
        repeat: false
        onTriggered: {
            if (!pendingWs6Launch) return
            pendingWs6Launch = false
            console.log("ws6: timed out waiting for the launched app's window")
            if (activeWorkspace === 6 && state === "app_running" && countWindowsOnActiveWorkspace() === 0) {
                returnToBar()
            }
        }
    }

    function currentWorkspaceConfig() {
        for (let i = 0; i < workspaces.length; i++) {
            if (workspaces[i].id === activeWorkspace) return workspaces[i]
        }
        return null
    }

    // Terminal-layout workspaces (5 = Terminal, 7 = dev scratch) are places you
    // WORK, not places an app takes over the screen. The bar must stay put
    // there: the terminals are tiled, not fullscreen, and hiding the bar the
    // moment they appear leaves no visible way back out to the other
    // workspaces.
    readonly property bool isTerminalWorkspace: {
        const ws = currentWorkspaceConfig()
        return !!(ws && ws.type === "terminal-layout")
    }

    readonly property bool isGridWorkspace: {
        const ws = currentWorkspaceConfig()
        return !!(ws && (ws.type === "grid" || ws.type === "widgets" || ws.type === "apps" || ws.type === "app-launcher" || ws.id === 6 || ws.id === 3))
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

    Process {
        id: killKodiProcess
        command: ["sh", "-c", "pkill -9 -f kodi 2>/dev/null || true"]
    }

    // Close every app window on the active workspace, gracefully.
    //
    // Replaces the old `pkill -9 -f kodi`, which was wrong twice over: it only
    // ever killed KODI (so Chromium kiosks survived Home and the bar just drew
    // over them), and `-9 -f kodi` is a blunt pattern match that also hits the
    // launcher script path and anything else with "kodi" in its command line.
    //
    // SIGTERM, not SIGKILL, so Kodi saves its state and Chromium exits cleanly
    // instead of leaving a crash-recovery prompt on the next launch.
    Process { id: closeAppsProcess }

    function closeAppsOnActiveWorkspace() {
        // NEVER on terminal workspaces. ws5 holds the user's terminals and
        // very possibly a live Claude session; ws7 is the dev scratch. Home
        // there means "show me the bar", not "destroy my work".
        if (isTerminalWorkspace) return
        // ws6 is desktop/PC mode — its taskbar exists to switch between apps
        // that stay open, so closing them would break that model.
        if (activeWorkspace === 6) return

        console.log("closeAppsOnActiveWorkspace: closing windows on ws", activeWorkspace)
        closeAppsProcess.command = ["sh", "-c",
            "hyprctl clients -j | python3 -c \"" +
            "import json,sys,os,signal;" +
            "ws=" + activeWorkspace + ";" +
            "[os.kill(c['pid'], signal.SIGTERM) for c in json.load(sys.stdin) " +
            "if c.get('workspace',{}).get('id')==ws and c.get('pid',0)>0]" +
            "\" 2>/dev/null || true"]
        closeAppsProcess.running = true
    }

    // Escape hatch for the exclusive keyboard grab.
    //
    // In "selector" and "grid" the bar holds WlrKeyboardFocus.Exclusive, which
    // takes ALL keyboard input system-wide. Hyprland's own keybinds still fire
    // (that's why Super+Return can always get you a terminal), but every
    // application on screen is starved until the shell gives the grab up.
    //
    // Before this existed the only way out was `pkill quickshell` — which
    // throws away the whole shell, and its layer surfaces, to solve what is
    // really just a focus problem. This releases the grab while leaving the
    // process, its state and its surfaces completely intact.
    //
    // NOTE: this only helps while Quickshell's event loop is still running. If
    // the process is genuinely hung it cannot process the shortcut either, and
    // `pkill -x quickshell` remains the last resort — but that is now the
    // exception, not the documented normal route.
    property bool keyboardReleased: false

    function releaseKeyboard() {
        keyboardReleased = true
        console.log("KEYBOARD: grab released by user shortcut — press the focusbar bind to take it back")
    }

    function returnToBar() {
        const from = state
        // Taking focus back implies un-releasing it, otherwise the bar would
        // become visibly focused while still ignoring every key.
        keyboardReleased = false
        state = "selector"
        if (activeWorkspace > 6) {
            switchWorkspace(1)
        }
        // Home CLOSES the app rather than just hiding the shell over it.
        // Previously this only killed Kodi, so pressing Home in a Chromium
        // kiosk left it running underneath with the bar drawn on top — and
        // worse, the leftover window then made the next tile launch focus it
        // instead of opening the app the user actually chose (see
        // launchFocusedTile).
        closeAppsOnActiveWorkspace()
        requestBarFocus()
        logTransition(from, "selector", "(home / focusbar — apps on this workspace closed)")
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
        userInteracted = true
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
            switchWorkspace(Math.min(7, activeWorkspace + 1))
        } else if (key === Qt.Key_Down || key === Qt.Key_Return || key === Qt.Key_Enter) {
            const ws = currentWorkspaceConfig()
            if (activeWorkspace === 5) {
                state = "app_running"
                logTransition("selector", "app_running", "(workspace 5, leftmost terminal)")
                spawnWs5TerminalIfNeeded()
                focusWindowTitleTimer.pendingTitle = "nuc-ai-terminal"
                focusWindowTitleTimer.restart()
            } else if (activeWorkspace === 7) {
                // ws7 "dev" — TEMPORARY scratch workspace, see hyprland/config/workspaces.lua.
                // Just one plain terminal (kept alive by autostart.lua), unlike ws5's
                // 3-pane spawn — no layout script needed here.
                state = "app_running"
                logTransition("selector", "app_running", "(workspace 7, dev terminal)")
                focusWindowTitleTimer.pendingTitle = "nuc-dev-terminal"
                focusWindowTitleTimer.restart()
            } else if (activeWorkspace === 6 || (ws && (ws.type === "apps" || ws.type === "app-launcher"))) {
                logTransition("selector", "app_running", "(workspace 6, launching rofi app-launcher)")
                launchAppLauncher()
            } else if (ws && (ws.type === "grid" || ws.type === "widgets" || activeWorkspace === 3)) {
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
            returnToBar()
        }
    }

    // ---- Launching (T-013) ----
    function launchFocusedTile() {
        const ws = currentWorkspaceConfig()
        if (!ws || !ws.tiles || !ws.tiles[focusedTile]) return
        const tile = ws.tiles[focusedTile]
        if (!tile.launch || !tile.launch.command) return
        console.log("launchFocusedTile:", tile.label, "->", tile.launch.command, "on ws:", activeWorkspace)

        // Do NOT jump to "app_running" here. That unmaps the grid and steps the
        // bar aside immediately, but the app's window doesn't exist yet —
        // Chromium takes 15-20s to map one — so the user was left staring at
        // bare Hyprland background for the whole launch. That gap was the
        // single most visible defect in the shell.
        //
        // Instead: stay in "grid" so its backdrop keeps covering the desktop,
        // flag that a launch is in flight, and let the openwindow handler
        // promote to "app_running" once the window actually maps. The handover
        // then happens with something on screen at every instant.
        launching = true
        launchingLabel = tile.label
        launchTimeout.restart()

        const hasWindow = countWindowsOnActiveWorkspace() > 0
        if (!hasWindow) {
            // DETACH the app from Quickshell. Quickshell's Process owns its
            // child's lifetime and SIGKILLs it when the Process is reused,
            // torn down, or the shell restarts — observed on-hardware
            // 2026-08-14: a Chromium kiosk launched from a tile mapped its
            // window and was then killed (the log's "tileLaunchProcess exited
            // with code 9" is that SIGKILL), while the identical command run
            // directly stayed up indefinitely.
            //
            // That matters more than it sounds: quickshell-watchdog.sh can
            // restart the shell at any time, which would have killed whatever
            // the user was watching. `setsid … &` puts the app in its own
            // session and lets sh exit immediately, so the app outlives the
            // shell entirely.
            tileLaunchProcess.command = [
                "sh", "-c",
                "setsid " + tile.launch.command + " >/dev/null 2>&1 </dev/null &"
            ]
            tileLaunchProcess.running = true
        } else {
            // Something is already open on this workspace. Previously this just
            // focused it — which meant picking "Kodi" would silently show you
            // whatever was left running instead, the single most confusing
            // behaviour in the shell.
            //
            // Selecting a tile is an explicit instruction to open THAT app, so
            // close what's there and launch the chosen one once it's gone. The
            // grid's "Opening…" overlay covers the gap, and closeApps uses
            // SIGTERM so the outgoing app shuts down cleanly.
            console.log("launchFocusedTile: workspace not empty — closing existing app first")
            closeAppsOnActiveWorkspace()
            pendingLaunchCommand = tile.launch.command
            relaunchTimer.restart()
        }
    }

    // Command waiting for the outgoing app to exit before it starts.
    property string pendingLaunchCommand: ""

    Timer {
        id: relaunchTimer
        // Long enough for a SIGTERM'd Kodi/Chromium to unmap its window, short
        // enough not to feel like a hang behind the "Opening…" overlay.
        interval: 900
        repeat: false
        onTriggered: {
            if (nav.pendingLaunchCommand.length === 0) return
            tileLaunchProcess.command = [
                "sh", "-c",
                "setsid " + nav.pendingLaunchCommand + " >/dev/null 2>&1 </dev/null &"
            ]
            tileLaunchProcess.running = true
            nav.pendingLaunchCommand = ""
        }
    }

    Process {
        id: tileLaunchProcess
        onExited: (exitCode) => {
            console.log("tileLaunchProcess exited with code", exitCode)
            refreshOpenApps()
        }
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
