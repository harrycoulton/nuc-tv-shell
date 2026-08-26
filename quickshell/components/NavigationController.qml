// NavigationController.qml — Core SELECTOR / GRID / APP_RUNNING state machine.
//
// Pure logic + Hyprland IPC + process spawning. No visuals here — SelectorBar
// and ContentGrid read this controller's properties to render.

import QtQuick
import QtQuick.Window
import Quickshell.Io
import Quickshell.Hyprland
import "root:/"

Item {
    id: nav

    property var soundMgr: null

    // ---- Page transition ----
    //
    // Owned here rather than by whoever draws it, because the content grid, the
    // selector bar's icons and the util rows all key off it. They are separate
    // components on separate layer surfaces; if each ran its own timer they
    // would drift apart within a few switches and the bar would swap its active
    // icon at a visibly different moment from the page.
    //
    // ---- This is a REVEAL, not a shader phase (changed 2026-08-15) ----
    //
    // This used to be a `dissolvePhase` float driving one fullscreen shader pass
    // over the whole grid. The entire screen warped and un-warped as a single
    // sheet, so nothing individually moved and it read as a shimmer — a stutter
    // rather than an animation.
    //
    // It is now a plain revealed/not-revealed flag. Each element animates its
    // OWN geometry off it, staggered by its index, via GlassReveal. That is also
    // the mechanism the reference clip actually uses: a static glass material on
    // a rectangle whose size is changing, so the refracting rim sweeps across
    // the content. See docs/GLASS.md.
    //
    // Consumers must swap their content on pageSwapPoint(), NOT on
    // activeWorkspaceChanged — the model changes while everything is dematerialised.
    property bool pageRevealed: true
    property bool transitioning: false
    property real dissolveDirection: 1.0
    signal pageSwapPoint()

    // ---- The page being DRAWN, as opposed to the one selected ----
    //
    // activeWorkspace changes on the keypress; this changes at the swap point,
    // when everything is dematerialised and Hyprland actually switches. Owned
    // here rather than in ContentGrid because the BAR needs it too — see
    // shell.qml's exclusiveZone, where using the selected workspace instead
    // made the terminal panes visibly jump to the top of the screen.
    property int displayedWorkspace: 1

    function workspaceConfigById(id) {
        const list = nav.workspaces
        for (let i = 0; i < list.length; i++)
            if (list[i].id === id) return list[i]
        return null
    }
    function isTerminalWorkspaceId(id) {
        const ws = nav.workspaceConfigById(id)
        return !!(ws && ws.type === "terminal-layout")
    }

    readonly property bool displayedIsTerminal: isTerminalWorkspaceId(displayedWorkspace)

    // Shared reveal timing. These MUST match Theme.reveal* — the elements read
    // Theme, this sizes the pause between the out phase and the model swap, and
    // if they drift the page swaps while things are still on screen.
    readonly property int revealStagger: Theme.revealStagger
    readonly property int revealIn: Theme.revealIn
    readonly property int revealOutStagger: Theme.revealOutStagger
    readonly property int revealOut: Theme.revealOut

    // Budget for the longest stagger queue on screen. The 7-icon selector row
    // is the longest, but waiting for all 7 before swapping the page makes the
    // whole cycle too slow to survive a held arrow key — the tail of the row is
    // barely moving by then anyway, so 4 is the honest tradeoff.
    readonly property int revealSlots: 4

    SequentialAnimation {
        id: pageTransition

        ScriptAction {
            script: {
                nav.transitioning = true
                nav.pageRevealed = false
            }
        }

        // Let every element finish leaving before the model changes underneath
        // them. Out is deliberately quicker than in.
        PauseAnimation {
            duration: nav.revealOut + nav.revealSlots * nav.revealOutStagger
        }

        ScriptAction {
            script: {
                // Order matters here.
                //
                // displayedWorkspace goes FIRST because the bar's exclusive
                // zone hangs off it: the reserved strip has to change in the
                // same beat as the compositor's workspace switch. Doing it on
                // the keypress instead — which is what `nav.isTerminalWorkspace`
                // did — released the strip ~150ms early, so the terminal panes
                // re-tiled up to the top of the screen while they were still
                // visible and then dropped back. That was the flash.
                //
                // Both now happen while every element is dematerialised and the
                // backdrop cover is fully over the panes, so the re-tile is not
                // on screen for a single frame.
                nav.displayedWorkspace = nav.activeWorkspace
                nav.pageSwapPoint()
                Hyprland.dispatch("hl.dsp.focus({workspace = " + nav.activeWorkspace + "})")
                nav.pageRevealed = true
                if (nav.displayedIsTerminal) paneGeomSettleTimer.restart()
            }
        }

        PauseAnimation {
            duration: nav.revealIn + nav.revealSlots * nav.revealStagger
        }

        ScriptAction { script: nav.transitioning = false }
    }

    // Tracked separately because QML gives a change handler no access to the
    // previous value, and the shader leans its warp along the direction of
    // travel — moving right has to feel different from moving left.
    property int previousWorkspace: 1

    // Restarting mid-flight is the common case, not an edge case: holding Right
    // on the remote fires this well inside one full cycle. restart() drops the
    // pending pageSwapPoint() of the run it interrupts, which is harmless — the
    // new run emits its own and consumers read activeWorkspace at that moment,
    // so they land on the latest page rather than replaying the skipped one.
    onActiveWorkspaceChanged: {
        dissolveDirection = activeWorkspace >= previousWorkspace ? 1.0 : -1.0
        previousWorkspace = activeWorkspace
        pageTransition.restart()
    }

    // ---- Config (quickshell/config.json) ----
    property var config: ({ workspaces: [] })
    readonly property var workspaces: config.workspaces || []

    Timer {
        id: reloadConfigTimer
        interval: 200
        repeat: false
        onTriggered: nav.reloadConfig()
    }

    FileView {
        id: configFile
        path: Qt.resolvedUrl("../config.json")
        blockLoading: true
        watchChanges: true

        // ---- `reload()` is not optional (T-078) ----
        //
        // `watchChanges` makes this emit `fileChanged`; it does NOT refresh the
        // cached content on its own. Without the explicit `reload()`, the
        // `text()` inside reloadConfig() hands back the copy read at STARTUP,
        // for the life of the process.
        //
        // This was silently broken and did not look broken, because the only
        // thing that edited config.json was the util menu — and those paths go
        // through setBackground()/setFont()/setAmbience(), which set the QML
        // properties directly and write the file as a side effect. The live UI
        // updated from the property write, never from the reload. So every
        // section that has a mutator appeared to work, and the one part with no
        // mutator — `workspaces` — could not be changed without restarting the
        // shell.
        //
        // Caught by T-078's on-hardware test: the reorder was correct on disk,
        // the new navigation code was correct, and the shell still walked the
        // OLD order until it was restarted. Exactly hard rule 3 — the passing
        // unit test was not evidence the shell behaved.
        //
        // `blockLoading: true` makes the reload synchronous, so the debounced
        // reloadConfig() that follows sees the new content.
        onFileChanged: {
            configFile.reload()
            reloadConfigTimer.restart()
        }
    }

    // Master continuous GPU shader clock — ensures all background and glass shaders
    // stay in 100% lockstep across all surfaces and workspaces with zero jump.
    property real globalTime: 0.0

    FrameAnimation {
        running: true
        onTriggered: {
            const dt = Math.min(frameTime, 1.0 / 30.0)
            nav.globalTime += dt
        }
    }

    // Discrete reactive wallpaper background properties for instant GPU shader updates
    property string bgType: (config && config.background && config.background.type) ? config.background.type : "animated"
    property string bgVariant: (config && config.background && config.background.variant) ? config.background.variant : "Moiré"
    property string bgInk: (config && config.background && config.background.ink) ? config.background.ink : "Duotone"
    property real bgPitch: (config && config.background && config.background.pitch !== undefined) ? config.background.pitch : 2.0
    property real bgSpeed: (config && config.background && config.background.speed !== undefined) ? config.background.speed : 1.0
    property real bgGrain: (config && config.background && config.background.grain !== undefined) ? config.background.grain : 0.5
    property real bgBrightness: (config && config.background && config.background.brightness !== undefined) ? config.background.brightness : 0.9
    property real bgWarp: (config && config.background && config.background.warp !== undefined) ? config.background.warp : 0.16

    // Discrete reactive font properties
    property string fontPrimary: (config && config.fonts && config.fonts.primary) ? config.fonts.primary : "Caer"
    property string fontPopups:  (config && config.fonts && config.fonts.popups)  ? config.fonts.popups  : "Caer"
    property string fontClock:   (config && config.fonts && config.fonts.clock)   ? config.fonts.clock   : "Caer"
    property string fontVpn:     (config && config.fonts && config.fonts.vpn)     ? config.fonts.vpn     : "Caer"
    property string fontUtil:    (config && config.fonts && config.fonts.util)    ? config.fonts.util    : "Caer"
    property string fontMono:    (config && config.fonts && config.fonts.mono)    ? config.fonts.mono    : "IBM Plex Mono"

    // The launcher's list text, in AUTHORED (4K) px like every other size in
    // this shell — so 44 here is 22px on the 1080p TV. rofi cannot read
    // config.json itself, so `system/app-launcher.sh` pulls this out with jq
    // and scales it, exactly as it already reads the PC workspace id from the
    // same file. Nothing in QML consumes it; it lives here because this is
    // where the util menu's Typography section writes. See T-060.
    property real launcherFontSize:
        (config && config.fonts && config.fonts.launcherSize !== undefined)
            ? Number(config.fonts.launcherSize) : 44

    // Background ambience configuration
    property bool ambientEnabled: (config && config.ambience && config.ambience.enabled !== undefined) ? config.ambience.enabled : true
    property string ambientTrack: (config && config.ambience && config.ambience.track) ? config.ambience.track : "Manami - Grounded 010.mp3"
    property real ambientVolume:  (config && config.ambience && config.ambience.volume !== undefined) ? Number(config.ambience.volume) : 0.20

    function reloadConfig() {
        try {
            const raw = configFile.text()
            if (raw && raw.trim().length > 0) {
                const parsed = JSON.parse(raw)
                nav.config = parsed
                if (parsed.background) {
                    const bg = parsed.background
                    if (bg.type !== undefined) bgType = bg.type
                    if (bg.variant !== undefined) bgVariant = bg.variant
                    if (bg.ink !== undefined) bgInk = bg.ink
                    if (bg.pitch !== undefined) bgPitch = Number(bg.pitch)
                    if (bg.speed !== undefined) bgSpeed = Number(bg.speed)
                    if (bg.grain !== undefined) bgGrain = Number(bg.grain)
                    if (bg.brightness !== undefined) bgBrightness = Number(bg.brightness)
                    if (bg.warp !== undefined) bgWarp = Number(bg.warp)
                }
                if (parsed.fonts) {
                    const fn = parsed.fonts
                    if (fn.primary !== undefined) fontPrimary = fn.primary
                    if (fn.popups !== undefined) fontPopups = fn.popups
                    if (fn.clock !== undefined) fontClock = fn.clock
                    if (fn.vpn !== undefined) fontVpn = fn.vpn
                    if (fn.util !== undefined) fontUtil = fn.util
                    if (fn.mono !== undefined) fontMono = fn.mono
                    if (fn.launcherSize !== undefined) launcherFontSize = Number(fn.launcherSize)
                }
                if (parsed.ambience) {
                    const amb = parsed.ambience
                    if (amb.enabled !== undefined) ambientEnabled = amb.enabled
                    if (amb.track !== undefined) ambientTrack = amb.track
                    if (amb.volume !== undefined) ambientVolume = Number(amb.volume)
                }
            }
        } catch (e) {
            console.warn("Failed to parse config.json:", e)
        }
    }

    function saveConfig() {
        try {
            // Trailing newline on purpose. JSON.stringify does not add one, so
            // every settings change from the util menu rewrote the file without
            // it and showed up in `git diff` as "\ No newline at end of file"
            // on top of whatever the user actually changed.
            configFile.setText(JSON.stringify(nav.config, null, 2) + "\n")
        } catch (e) {
            console.warn("Failed to save config.json:", e)
        }
    }

    function setAmbience(opts) {
        if (!opts) return
        if (opts.enabled !== undefined) ambientEnabled = opts.enabled
        if (opts.track !== undefined) ambientTrack = opts.track
        if (opts.volume !== undefined) ambientVolume = Number(opts.volume)

        let cur = Object.assign({}, (nav.config && nav.config.ambience) ? nav.config.ambience : {})
        const allowed = ["enabled", "track", "volume"]
        for (let k in opts) {
            if (allowed.indexOf(k) !== -1 && opts[k] !== undefined) {
                cur[k] = opts[k]
            }
        }
        nav.config = Object.assign({}, nav.config, { ambience: cur })
    }

    // ---- Workspaces, written from the settings page (T-082) ----
    //
    // Same shape as setBackground/setFont/setAmbience: set the property AND
    // save. That is not belt-and-braces — until T-078 the file watcher never
    // refreshed the cached content at all, and the reason nobody noticed was
    // precisely that every settings path updated the live UI from the property
    // write rather than from re-reading the file.
    //
    // Then, unlike the other three, this has a SECOND half: the Hyprland side
    // is generated from this list (T-079), and static Lua does not re-read
    // itself. Without the regenerate-and-reload the bar would show the new
    // order while windows kept landing by the old one — the exact desync this
    // whole workstream exists to remove, only now reachable from a menu.
    //
    // Returns false, and changes nothing, when the list would strand the user.
    function setWorkspaces(list) {
        if (!list || list.length === 0) {
            console.warn("setWorkspaces: refusing an empty workspace list")
            return false
        }
        // Losing the settings page means losing the only way back to this menu
        // on a machine driven by a remote with no keyboard shortcut out.
        let hasSettings = false
        const seen = {}
        for (let i = 0; i < list.length; i++) {
            const w = list[i]
            if (!w || typeof w.id !== "number" || w.id < 1) {
                console.warn("setWorkspaces: refusing, bad id on entry", i)
                return false
            }
            if (seen[w.id]) {
                console.warn("setWorkspaces: refusing, duplicate id", w.id)
                return false
            }
            seen[w.id] = true
            if (w.role === "settings") hasSettings = true
        }
        if (!hasSettings) {
            console.warn("setWorkspaces: refusing — no workspace carries the",
                         "settings role, so there would be no way back to this menu")
            return false
        }

        nav.config = Object.assign({}, nav.config, { workspaces: list })
        saveConfig()
        applyWorkspacesProcess.running = false
        applyWorkspacesProcess.running = true
        return true
    }

    // Regenerate the Hyprland half and reload it. Deliberately NOT a shell
    // restart: reload-shell.sh would tear down the very menu the user is
    // standing in. `hyprctl reload` re-reads the config without restarting the
    // compositor, so windows and the live terminal session survive it.
    Process {
        id: applyWorkspacesProcess
        command: ["sh", "-c",
                  "/home/camelandpigeon/nuc-tv-shell/system/generate-hyprland-workspaces.sh"
                  + " && hyprctl reload"]
        onExited: (code) => {
            if (code !== 0)
                console.warn("setWorkspaces: generate/reload failed with", code,
                             "- the bar and the compositor may now disagree")
            else
                console.log("setWorkspaces: Hyprland regenerated and reloaded")
        }
    }

    function setFont(opts) {
        if (!opts) return
        if (opts.primary !== undefined) fontPrimary = opts.primary
        if (opts.popups !== undefined) fontPopups = opts.popups
        if (opts.clock !== undefined) fontClock = opts.clock
        if (opts.vpn !== undefined) fontVpn = opts.vpn
        if (opts.util !== undefined) fontUtil = opts.util
        if (opts.mono !== undefined) fontMono = opts.mono
        if (opts.launcherSize !== undefined) launcherFontSize = Number(opts.launcherSize)

        let cur = Object.assign({}, (nav.config && nav.config.fonts) ? nav.config.fonts : {})
        const allowed = ["primary", "popups", "clock", "vpn", "util", "mono", "launcherSize"]
        for (let k in opts) {
            if (allowed.indexOf(k) !== -1 && opts[k] !== undefined) {
                cur[k] = opts[k]
            }
        }
        nav.config = Object.assign({}, nav.config, { fonts: cur })
    }

    function setBackground(opts) {
        if (!opts) return
        if (opts.type !== undefined) bgType = opts.type
        if (opts.variant !== undefined) bgVariant = opts.variant
        if (opts.ink !== undefined) bgInk = opts.ink
        if (opts.pitch !== undefined) bgPitch = Number(opts.pitch)
        if (opts.speed !== undefined) bgSpeed = Number(opts.speed)
        if (opts.grain !== undefined) bgGrain = Number(opts.grain)
        if (opts.brightness !== undefined) bgBrightness = Number(opts.brightness)
        if (opts.warp !== undefined) bgWarp = Number(opts.warp)

        let cur = Object.assign({}, (nav.config && nav.config.background) ? nav.config.background : {})
        const allowed = ["type", "variant", "ink", "pitch", "speed", "grain", "brightness", "warp", "wallpaper"]
        for (let k in opts) {
            if (allowed.indexOf(k) !== -1 && opts[k] !== undefined) {
                cur[k] = opts[k]
            }
        }
        // Clean any accidental invalid keys
        delete cur.sinks
        delete cur.variants
        delete cur.inks
        nav.config = Object.assign({}, nav.config, { background: cur })
    }

    Component.onCompleted: {
        nav.reloadConfig()
        if (Hyprland.focusedWorkspace && Hyprland.focusedWorkspace.id > 0) {
            nav.activeWorkspace = Hyprland.focusedWorkspace.id
            // Seed the drawn page too, or the first transition would animate
            // away from workspace 1 no matter where the shell actually started.
            nav.displayedWorkspace = nav.activeWorkspace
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
                nav.displayedWorkspace = nav.activeWorkspace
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
            startupHomeTimer.start()
        }
    }

    // ---- Land on the Media page (T-049) ----
    //
    // The user's call, 2026-08-16: "we should land to the media page when
    // possible". A TV comes up on its home screen.
    //
    // It did not, and the reason is structural rather than a bug: the startup
    // seed comes from `Hyprland.focusedWorkspace`, and on this box that is
    // wherever the terminals are, because they are the only windows that are
    // ALWAYS running. The shell then correctly promoted itself to app_running
    // because a real window was mapped there. Both halves were behaving as
    // designed and the result was the Terminal page on every start.
    //
    // ---- What "when possible" means ----
    //
    // The terminals do not count as something to come back to — they are
    // always there, so counting them means never going home. A real app on a
    // NON-terminal workspace does count: if the shell is restarted while Kodi
    // is playing, dragging the screen to Media would be worse than leaving it.
    //
    // Deliberately late (1.6s) and deliberately guarded on `userInteracted`:
    // at boot this has to land after terminal-layout.sh has finished throwing
    // focus around, and if the user has already pressed a key by then, they
    // have said where they want to be and this must not overrule them.
    function realAppWorkspace() {
        const toplevels = (Hyprland.toplevels && Hyprland.toplevels.values)
                        ? Hyprland.toplevels.values : []
        for (let i = 0; i < toplevels.length; i++) {
            const t = toplevels[i]
            if (!t || !t.workspace || t.workspace.id < 1) continue
            // Terminal workspaces are furniture, not a running app.
            if (isTerminalWorkspaceId(t.workspace.id)) continue
            return t.workspace.id
        }
        return -1
    }

    function homeWorkspaceId() {
        const list = nav.workspaces || []
        return list.length > 0 ? list[0].id : 1
    }

    Timer {
        id: startupHomeTimer
        interval: 1600
        repeat: false
        onTriggered: {
            if (nav.userInteracted) return

            // A real app is running somewhere. Show THAT, rather than going
            // home over the top of it — and rather than leaving the shell
            // wherever the seed happened to put it, which is the terminals and
            // is neither of the two things the user might want. Caught in
            // testing: the guard correctly declined to go home and then sat on
            // ws5 while the running app was on ws3.
            const busyWs = nav.realAppWorkspace()
            if (busyWs > 0) {
                if (nav.activeWorkspace !== busyWs) {
                    console.log("startup: going to workspace", busyWs,
                                "- a real app is running there")
                    nav.activeWorkspace = busyWs
                    nav.displayedWorkspace = busyWs
                    Hyprland.dispatch("hl.dsp.focus({workspace = " + busyWs + "})")
                }
                // The window is mapped, so app_running is the honest state —
                // and adoptRunningAppState only promotes out of "selector".
                nav.state = "app_running"
                return
            }

            const home = nav.homeWorkspaceId()
            if (nav.activeWorkspace === home && nav.state === "selector") return

            console.log("startup: landing on the home workspace", home,
                        "(was", nav.activeWorkspace, nav.state + ")")

            // Straight to selector: adoptRunningAppState may have promoted us
            // into app_running for the terminals, and arriving home in
            // app_running would show the bar over a page with nothing focused.
            nav.state = "selector"
            nav.keyboardReleased = false

            if (nav.activeWorkspace !== home) {
                // Goes through switchWorkspace so the page transition and the
                // compositor dispatch happen the same way they do for a
                // keypress — the dispatch lives in pageTransition's swap point.
                nav.switchWorkspace(home)
            } else {
                Hyprland.dispatch("hl.dsp.focus({workspace = " + home + "})")
            }
            nav.requestBarFocus()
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
                // syncWorkspace ignores everything while `launching` is set, so
                // if the app never arrived the shell may now be pointing at a
                // workspace the compositor left during the grab handover. Take
                // one reading to get back in step.
                if (Hyprland.focusedWorkspace && Hyprland.focusedWorkspace.id > 0) {
                    nav.syncWorkspace(Hyprland.focusedWorkspace.id)
                }
            }
        }
    }

    // ---- The window reveal: a phase between `launching` and app_running ----
    //
    // T-025. An app window used to appear as a HARD CUT, and the cut was ours,
    // not the compositor's. Hyprland's `windowsIn` is enabled and live
    // (`popin 88%`), but on `openwindow` we set state = "app_running" in the
    // same tick and shell.qml's `contentHidden` dropped ContentGrid.visible to
    // false instantly — the grid's opaque backdrop vanished in one frame and
    // whatever Hyprland was doing underneath was never visible. No amount of
    // compositor-side tuning can win against that, so the animation is ours.
    //
    // What this phase does is hold that cut open. While `revealingWindow` is
    // set, the grid keeps its backdrop across the whole screen and ContentGrid
    // punches an expanding droplet-shaped hole where the window is — the same
    // reveal-by-uncovering the terminal panes have always used, and now
    // literally the same component (WindowReveal.qml).
    //
    // ⚠ ORDER IS LOAD-BEARING, for the same reason the openwindow handler
    // spells out below: shell.qml's `steppedAside` is
    //     (state === "app_running" || launching) && !terminal
    // and there must never be a frame where both are false, or the bar reclaims
    // its exclusive zone and Kodi's surface is resized and never recovers. This
    // phase is deliberately NOT in that disjunction — it does not need to be,
    // because it only ever begins AFTER state is already "app_running".
    property bool revealingWindow: false

    // 0 = the droplet is closed (window fully covered), 1 = fully open. Driven
    // as a bool because WindowReveal/GlassReveal own the curve; flipping it
    // false runs the same animation backwards, which is the close.
    property bool windowRevealed: false

    // Where the droplet is born, as a TILE INDEX rather than a coordinate:
    // ContentGrid owns tile geometry and this controller must not start
    // duplicating it. -1 means "no seed" — grow from the window's own centre,
    // which is right for anything that arrives from outside the shell
    // (autostart, a script, a window the user opened from a terminal).
    property int revealSeedTile: -1

    // Window rects to uncover, in output pixels: [{x, y, w, h}, ...].
    //
    // From `hyprctl clients` via window-manager.sh, exactly like paneRectCache
    // and for exactly the same reason: Hyprland.toplevels[].lastIpcObject is
    // NOT refreshed when the compositor resizes a window, so it reports the
    // geometry from the instant before the bar mapped. Fetched once, off the
    // critical path — the backdrop is already covering the screen while it runs.
    property var appWindowRects: []

    // Set when the geometry never arrived and the reveal is opening on the
    // whole screen instead. Resolved to an actual rect by ContentGrid, which
    // knows its own size — this controller deliberately holds no screen
    // dimensions, and adding some so the fallback could build a rect here would
    // be a second source of truth for the output size.
    property bool windowRevealFullscreen: false

    Process {
        id: appRectProcess
        stdout: SplitParser {
            onRead: (data) => {
                if (!nav.revealingWindow) return
                let list = []
                try { list = JSON.parse(data) } catch (e) { return }
                const out = []
                for (let i = 0; i < list.length; i++) {
                    const w = list[i]
                    if (!w || w.w <= 0 || w.h <= 0) continue
                    if (w.minimized) continue
                    out.push({ x: w.x, y: w.y, w: w.w, h: w.h })
                }
                if (out.length === 0) return
                nav.startWindowReveal(out)
            }
        }
    }

    // If the geometry never arrives, open on the full screen rather than
    // leaving the app covered. Kodi and the Chromium kiosks are fullscreen
    // anyway, so this is the right shape for the common case as well as a
    // safe one.
    Timer {
        id: appRectFallbackTimer
        interval: 260
        repeat: false
        onTriggered: {
            if (!nav.revealingWindow || nav.windowRevealed) return
            nav.windowRevealFullscreen = true
            nav.startWindowReveal([])
        }
    }

    // The hard end of the phase. Nothing may leave the grid's backdrop painted
    // over a running app because a timer did not fire or a rect never came, so
    // this is unconditional and generous — it is a floor, not the timing.
    Timer {
        id: windowRevealEndTimer
        repeat: false
        onTriggered: {
            nav.revealingWindow = false
            nav.revealSeedTile = -1
            // The rects survive an OPENING reveal on purpose — the contraction
            // when the app closes needs to know where the window was, and by
            // then it may already be gone from `hyprctl clients`. They are only
            // dropped at the end of a closing one.
            if (!nav.windowRevealed) {
                nav.appWindowRects = []
                nav.windowRevealFullscreen = false
            }
            // Take one reading to get back in step, exactly as launchTimeout
            // does. syncWorkspace ignored every event for the length of the
            // reveal (see its guard), so if the grab handover left the
            // compositor somewhere else this is where the shell notices. When
            // nothing drifted — the normal case, the app took focus on its own
            // workspace — this is a no-op.
            if (Hyprland.focusedWorkspace && Hyprland.focusedWorkspace.id > 0) {
                nav.syncWorkspace(Hyprland.focusedWorkspace.id)
            }
        }
    }

    function startWindowReveal(rects) {
        appRectFallbackTimer.stop()
        nav.appWindowRects = rects
        nav.windowRevealed = true
        // One droplet is the normal case; the stagger term only matters for an
        // app that maps several windows at once.
        const n = Math.max(1, rects.length)
        windowRevealEndTimer.interval = Theme.revealIn + Theme.revealStagger * n + 120
        windowRevealEndTimer.restart()
    }

    // Called from the openwindow handler once state is already "app_running".
    function beginWindowReveal() {
        // The terminal workspaces run their own reveal off the page transition
        // and their panes are never "launched" — covering them here would fight
        // TerminalWorkspace for the same mask.
        if (isTerminalWorkspace) return

        nav.windowRevealed = false
        nav.appWindowRects = []
        nav.windowRevealFullscreen = false
        nav.revealingWindow = true

        appRectProcess.command = ["/home/camelandpigeon/nuc-tv-shell/system/window-manager.sh",
                                  "list", String(nav.activeWorkspace)]
        appRectProcess.running = false
        appRectProcess.running = true

        appRectFallbackTimer.restart()
        // Backstop the backstop: even if the process hangs and the fallback is
        // somehow missed, the phase ends.
        windowRevealEndTimer.interval = 1400
        windowRevealEndTimer.restart()
    }

    // The same run in reverse, played over a CLOSING app.
    //
    // Deliberately concurrent with the close rather than gating it. returnToBar
    // is the user's escape hatch — Super+Space, Escape, H, BackSpace and the
    // Rii's media keys all land here — and making it wait on an animation is
    // how you build a shell that can trap someone in an app. So the close
    // proceeds at full speed and this just plays the droplet shutting over the
    // last known window rect, which happens to cover exactly the ~100-300ms the
    // windows take to actually die after SIGTERM.
    function contractWindowReveal() {
        // The same two exemptions closeAppsOnActiveWorkspace has, for the same
        // reasons: on the terminal workspaces nothing is being closed, and on
        // the PC workspace Home leaves the apps running and steps back to the
        // taskbar — closing a droplet over a window that is staying put would
        // be animating a lie.
        if (isTerminalWorkspace || isPCWorkspace) return
        const n = nav.windowRevealFullscreen
            ? 1
            : ((nav.appWindowRects && nav.appWindowRects.length) || 0)
        if (n === 0) return

        nav.revealingWindow = true
        nav.windowRevealed = false
        windowRevealEndTimer.interval = Theme.revealOut + Theme.revealOutStagger * n + 80
        windowRevealEndTimer.restart()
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
        // ---- Never follow the compositor while a launch is in flight ----
        //
        // Symptom (user, 2026-08-16): pressing Enter on a tile flashes the
        // TERMINAL page before the app appears.
        //
        // It is a real compositor workspace switch, not a modelling error —
        // measured by polling `hyprctl activeworkspace` alongside `nav dump`
        // across a launch from the Audio grid:
        //
        //   nav_ws=2 displayed=2  HYPRLAND_ws=2   grid, about to launch
        //   nav_ws=5 displayed=2  HYPRLAND_ws=5   <- Hyprland jumps to 5
        //   nav_ws=5 displayed=5  HYPRLAND_ws=5   <- the terminal page draws
        //   nav_ws=2 displayed=5  HYPRLAND_ws=5   app maps, state recovers
        //   nav_ws=2 displayed=2  HYPRLAND_ws=2   settles
        //
        // The cause is the keyboard grab, and it is WORKING AS INTENDED:
        // `launching` deliberately drops the bar's exclusive grab BEFORE the
        // app starts, because a held grab stops Hyprland activating the new
        // window and that is what left Kodi rendering black (see shell.qml's
        // `steppedAside` comment — do not "fix" this by holding the grab).
        // The instant the grab drops, Hyprland must give keyboard focus to
        // some real window; the only ones alive are the terminals, so it
        // focuses one and the view follows it to workspace 5. When the app
        // finally maps it takes focus and everything comes back.
        //
        // So this reproduces ONLY when a window exists on another workspace —
        // which on this box is always, the terminals never close. It does not
        // reproduce with nothing open anywhere, which is why it looks
        // intermittent.
        //
        // Ignoring the event here is the whole fix: `launchFocusedTile` keeps
        // the grid up on purpose so its backdrop covers the desktop for the
        // whole launch, and this was the one thing overriding that decision by
        // repainting the page underneath it. The compositor still blips to 5;
        // nobody sees it, because the shell is covering the screen.
        // `revealingWindow` is in here for the SAME reason, and it is not
        // belt-and-braces (T-025, caught on hardware 2026-08-16). The handover
        // clears `launching` and sets `revealingWindow` in the same tick, so
        // without this the ignore window closes the instant the reveal opens —
        // and the grab handover's blip is not necessarily over by then. A
        // compositor event landing mid-reveal moves `displayedWorkspace`, and
        // the droplet is then cutting a hole in the wrong page's backdrop while
        // the tiles of a workspace the user never chose swap in behind it.
        //
        // Reproduced by spawning a window onto a grid workspace from outside
        // the shell: the view followed the grab to ws7 and the reveal finished
        // over the dev terminal's page.
        if (nav.launching || nav.revealingWindow) {
            console.log("syncWorkspace: ignoring switch to", wsId,
                        "- launch/reveal in flight (grab handover, see comment)")
            return
        }

        // "Is this one of ours", not "is it in 1..count" (T-078). The range
        // test assumed contiguous ids in array order; with order decoupled from
        // id it would reject a perfectly valid workspace whose number happens
        // to sit above the list length.
        if (nav.indexForId(wsId) >= 0 && nav.activeWorkspace !== wsId) {
            console.log("Syncing activeWorkspace from Hyprland:", wsId)
            nav.activeWorkspace = wsId
            nav.focusedTile = 0
            // Re-list for the workspace we just landed on. A workspace switch
            // changes which windows are "on the active workspace" without firing
            // any open/close event, so without this the dock keeps showing the
            // windows of the workspace we LEFT, and the bar keeps reserving space
            // based on that stale count. countWindowsOnActiveWorkspace() cannot
            // do this on its own — it just re-reads the same stale openApps.
            nav.refreshOpenApps()
            if (nav.state === "grid" || nav.state === "app_running") {
                nav.state = "selector"
            }
            // ⚠ Do NOT build the ws5 terminal layout from here. Tried on
            // 2026-08-15 and reverted the same day: terminal-layout.sh ends by
            // dispatching focus to the AI pane, which is correct on the Down
            // path (that transitions to app_running, where the terminal SHOULD
            // own the keyboard) but is a focus theft on mere arrival, while the
            // shell is still in "selector" and holding an exclusive grab.
            //
            // The symptom was subtle and worth recognising: the state machine
            // kept working perfectly over IPC while the physical remote did
            // nothing, because real keys were going to a terminal on a
            // DIFFERENT workspace. `hyprctl activewindow` returning a window
            // instead of null is the tell that the grab has been lost.
            //
            // "Already open without pressing Down" is now handled at boot
            // instead — see hyprland/config/autostart.lua.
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

                // Rofi is an overlay surface that keeps keyboard focus while it
                // is up, so the instant a real app window appears on the PC
                // workspace the launcher has done its job and must go — leaving
                // it mapped puts the app list on top of the app you just asked
                // for. (Rofi itself is a layer surface and does not raise this
                // event; the class guard is belt and braces.)
                {
                    const p = (event.data || "").split(",")
                    // By key, never by number. This read `=== "6"` from the
                    // order in which 6 WAS the PC workspace; after two reorders
                    // 6 is the Terminal, so the launcher was being retired by
                    // windows opening on a workspace it has nothing to do with,
                    // and left mapped over the app it had just started.
                    const pcWs = workspaceIdForRole("desktop")
                    if (pcWs > 0 && (p[1] || "") === String(pcWs)
                            && (p[2] || "").toLowerCase() !== "rofi") {
                        closeRofi()
                    }
                }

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
                        // T-025: hold the hard cut open. This must come while
                        // `state` is already "app_running" and BEFORE
                        // `launching` is cleared, so `steppedAside` is true
                        // across the whole handover — see the note above and
                        // the `revealingWindow` block for why a single frame
                        // with both false is a Kodi black screen.
                        beginWindowReveal()
                        launching = false
                        launchingLabel = ""
                        launchTimeout.stop()
                    }
                }
                if (pendingAppLaunch) {
                    const parts = event.data.split(",")
                    const addr = normalizeAddress(parts[0] || "")
                    const wsName = parts[1] || ""
                    // "5" and "6" were spelled out here as the terminal and
                    // PC workspaces of an older order; both numbers mean
                    // something else now. The launched window is either on the
                    // workspace we are looking at or on the one the launcher
                    // targets, and both are asked for by key.
                    const launchWs = workspaceIdForRole("desktop")
                    if (addr.length > 0
                            && (wsName === String(activeWorkspace)
                                || (launchWs > 0 && wsName === String(launchWs)))) {
                        pendingAppLaunch = false
                        launchTimeoutTimer.stop()
                        focusApp(addr)
                    }
                }
            } else if (event.name === "activewindowv2") {
                // "activewindowv2>>ADDRESS" (or nothing, when focus goes to no
                // window at all). This is the whole reason the dock's focus dot
                // no longer needs `hyprctl activewindow`: the compositor tells
                // us, and openApps recomputes off focusedAppAddress.
                const addr = (event.data || "").trim()
                focusedAppAddress = (addr.length > 0 && addr !== ",")
                    ? normalizeAddress(addr) : ""
            } else if (event.name === "closewindow" || event.name === "movewindow") {
                Qt.callLater(refreshOpenApps)
            } else if (event.name === "openlayer" && (event.data || "").indexOf("rofi") >= 0) {
                // The mirror of the closelayer branch below, and there for the
                // same reason: the compositor is the only source that sees all
                // three ways into rofi. Until T-060 the flag was set only by
                // `launchAppLauncher()`, so a launcher opened with `Super + D`
                // was on screen with the shell believing it was not — which is
                // why the dock's + LAUNCH APP button had no way to know to get
                // out of its way.
                rofiMaybeUp = true
            } else if (event.name === "closelayer" && (event.data || "").indexOf("rofi") >= 0) {
                // Compositor-level and launcher-agnostic ON PURPOSE.
                //
                // rofi has three ways in: PCTaskbar's + LAUNCH APP button, Down
                // on an empty PC workspace, and `Super + D` in binds.lua. The
                // Super+D bind execs system/app-launcher.sh DIRECTLY, so
                // `appLauncherProcess` never runs and its `onExited` never
                // fires — the first T-055 fix lived entirely in that handler
                // and therefore could not touch that path at all.
                //
                // This event comes from Hyprland, so it fires for all three.
                rofiMaybeUp = false
                regrabKeyboard()
            } else if (event.name === "custom" && event.data === "focusbar") {
                returnToBar()
            }
        }
    }

    // ---- State (T-010 spec) ----
    property string state: "selector"   // "selector" | "grid" | "app_running"

    // ---- The power menu (T-084) ----
    //
    // Deliberately NOT a fourth value of `state`. `state` decides which surface
    // holds the keyboard grab, whether the grid is mapped, and what Down means
    // — the power menu changes none of that. It is an overlay that can appear
    // on top of any of the three states and must return to exactly the one it
    // interrupted, so it is a flag beside `state` rather than a value of it.
    // Making it a state would mean every `state === "app_running"` test in this
    // file (there are many) silently stopped being true while the menu was up.
    property bool powerMenuOpen: false
    property int  powerMenuIndex: 0      // 0 = Sleep, 1 = Reboot, 2 = Power off
    // Must equal the length of PowerMenu.qml's `options` list — Left/Right
    // clamp against this, so an option drawn there and not counted here would
    // be on screen and unreachable.
    readonly property int powerMenuCount: 3

    // The one thing the menu DOES change about the grab: `taskbarWindow` drops
    // it in `app_running`, so with an app up there is nobody to catch Escape.
    // shell.qml's keyboardFocus binding therefore re-takes the grab while this
    // is set. Still exactly one surface holding it, ever (hard rule 4).
    // Double-tap the power key inside this window and the box sleeps outright,
    // no menu and no confirmation — the user's call (2026-08-25). It is the
    // everyday action, so it gets the fast gesture; the menu carries all three
    // anyway, so a mistimed second press costs a keystroke rather than
    // shutting the TV down. Wall-clock ms rather than a Timer: a Timer would
    // have to be cancelled on every other path out of the menu, and getting
    // that wrong leaves a live action armed.
    property double lastPowerKeyMs: 0
    readonly property int powerDoubleTapMs: 3000

    function openPowerMenu() {
        const now = Date.now()
        const doubleTap = (now - lastPowerKeyMs) <= powerDoubleTapMs
        lastPowerKeyMs = now

        if (doubleTap) {
            console.log("POWER-MENU: double tap inside " + powerDoubleTapMs + "ms -> suspend")
            // Closed FIRST, for the reason powerMenuActivate() gives below:
            // the box comes back from this one. The first tap will normally
            // have opened the card, so shell.qml is holding the keyboard grab
            // for it — left up, the TV resumes showing a power menu over
            // whatever was playing, with every key going to it.
            closePowerMenu()
            runPowerAction("suspend")
            return
        }

        if (powerMenuOpen) { closePowerMenu(); return }
        powerMenuIndex = 0
        powerMenuOpen = true
        if (soundMgr) soundMgr.playNavTick()
        console.log("POWER-MENU: opened over state=" + state)
    }

    function closePowerMenu() {
        if (!powerMenuOpen) return
        powerMenuOpen = false
        if (soundMgr) soundMgr.playBack()
        console.log("POWER-MENU: closed, back to state=" + state)
    }

    // `systemctl` needs no sudo here — polkit grants suspend/reboot/poweroff to
    // the active local session, which is how the util page's Power section has
    // worked since T-045. Note this is NOT affected by power-key-inhibit.sh:
    // that blocks logind's handle-suspend-KEY handler only, never an explicit
    // `systemctl suspend`.
    function runPowerAction(action) {
        console.log("POWER-MENU: running systemctl " + action)
        powerProcess.command = ["systemctl", action]
        powerProcess.running = true
    }

    function powerMenuActivate() {
        if (powerMenuIndex === 1 || powerMenuIndex === 2) {
            // Leave the card up. The box is going down and the shell is about
            // to be torn down with it; closing it first would flash the desktop
            // back for that moment, which reads as "nothing happened".
            runPowerAction(powerMenuIndex === 1 ? "reboot" : "poweroff")
            return
        }

        // Sleep is the one action the box RETURNS from, so the menu has to be
        // closed on the way into it. Left open, it would still be holding the
        // keyboard grab on resume (shell.qml grabs while `powerMenuOpen`), and
        // the TV would come back from sleep showing a power menu over whatever
        // was playing, with every key going to it.
        closePowerMenu()
        runPowerAction("suspend")
    }

    Process { id: powerProcess }

    // Routed here from handleKeyEvent while the menu is open. Everything is
    // swallowed — with an app running, an arrow key that fell through would
    // reach the app behind the menu, which is exactly what a modal must not do.
    function handlePowerMenuKey(key) {
        if (key === Qt.Key_Left) {
            if (powerMenuIndex > 0) {
                powerMenuIndex--
                if (soundMgr) soundMgr.playNavTick()
            }
        } else if (key === Qt.Key_Right) {
            if (powerMenuIndex < powerMenuCount - 1) {
                powerMenuIndex++
                if (soundMgr) soundMgr.playNavTick()
            }
        } else if (key === Qt.Key_Return || key === Qt.Key_Enter) {
            powerMenuActivate()
        } else if (key === Qt.Key_Escape || key === Qt.Key_Back) {
            closePowerMenu()
        }
    }
    property int activeWorkspace: 1
    property int focusedTile: 0
    property int gridColumns: columnsForCount(currentTileCount())

    // App Launcher (Workspace 6) live search support
    property string searchQuery: ""
    property int appsCount: 0
    property int appCols: 5
    signal utilKey(int key)

    // Where the cursor is on the Util page, published back here by
    // UtilWorkspace so `nav dump` can report it. The util page owns two
    // columns of its own and none of it is visible in `state`/`focusedTile`,
    // so before this the only way to see what a key would activate was a
    // screenshot — and a script that assumes where the cursor is can activate
    // the wrong row (this is how a test run switched the box's Wi-Fi off on
    // 2026-08-16). Check this before sending an activate key.
    property var utilCursor: ({})
    signal requestLaunchApp(int index)
    signal requestBarFocus()

    // ---- Open-app tracking for floating dock / taskbar ----
    //
    // ============================================================================
    // NATIVE, NOT A SHELL-OUT. Do not put window-manager.sh back in this path.
    // ============================================================================
    // This used to be two Process chains fired on every workspace change:
    // `window-manager.sh list <ws>` and `list minimized`. Measured 2026-08-15,
    // each one is ~54ms wall (bash -> python3 -> two hyprctl calls; the python
    // interpreter alone is 16ms of it) — so every arrow press spent ~110ms and
    // eight process spawns on a two-core box, landing squarely in the middle of
    // the page transition. That was the "lag between spaces", and it was worst
    // on 4/5/6/7 because those are the workspaces that actually have windows.
    //
    // Worse than slow, it was WRONG in a visible way: the list arrived ~54ms
    // after the page had already swapped, so stepping from the terminal
    // workspace onto the PC workspace showed the dock listing ws5's three
    // terminals until the answer came back. The user saw exactly that and
    // described it as the PC workspace "registering the active apps from
    // workspace 5".
    //
    // Both problems are the same problem: asking a subprocess for something the
    // compositor has already pushed to us. Quickshell's Hyprland.toplevels is a
    // live model — liveWindowCountOnActiveWorkspace() has always trusted it —
    // so these are plain bindings over it now. Zero processes, and they are
    // correct on the same frame the workspace changes.
    //
    // The ONE thing that model cannot give us is geometry: `lastIpcObject.at`
    // and `.size` are not refreshed when the COMPOSITOR resizes a window, so
    // they report the pre-bar values. Pane rects still come from hyprctl, but
    // only for terminal workspaces and only at the start of a transition — see
    // refreshPaneRects().
    property string focusedAppAddress: ""
    property bool pendingAppLaunch: false

    // Parked windows live here. Not `special:` — see UX-004 in STATE.md.
    readonly property int minimizedWorkspace: 99

    function normalizeAddress(addr) {
        if (!addr) return ""
        return addr.startsWith("0x") ? addr : "0x" + addr
    }

    function toplevelList() {
        return (Hyprland.toplevels && Hyprland.toplevels.values) ? Hyprland.toplevels.values : []
    }

    // One toplevel, in the shape the dock and the IPC dump expect. `class` and
    // the tile position come from lastIpcObject: a window's class never
    // changes, and the position is only used to order the pills left to right,
    // so its staleness does not matter here (it very much does for the pane
    // reveal, which is why that reads hyprctl instead).
    function describeToplevel(t) {
        const o = t.lastIpcObject || {}
        const addr = nav.normalizeAddress(t.address || o.address || "")
        return {
            address: addr,
            title: t.title || o.title || o.class || "App",
            appClass: o.class || "",
            pid: o.pid || 0,
            floating: !!o.floating,
            minimized: !!(t.workspace && t.workspace.id === nav.minimizedWorkspace),
            isFocused: addr.length > 0 && addr === nav.focusedAppAddress,
            tileX: (o.at && o.at.length > 0) ? o.at[0] : 999999
        }
    }

    readonly property var openApps: {
        const tl = nav.toplevelList()
        const out = []
        for (let i = 0; i < tl.length; i++) {
            const t = tl[i]
            if (!t || !t.workspace) continue
            if (t.workspace.id !== nav.activeWorkspace) continue
            out.push(nav.describeToplevel(t))
        }
        out.sort((a, b) => a.tileX - b.tileX)
        return out
    }

    // Kept in a SEPARATE list from openApps on purpose: a parked window is not
    // on any visible workspace, so counting it in activeWorkspaceWindowCount
    // would make the state machine think an empty workspace still has an app
    // running on it.
    readonly property var minimizedApps: {
        const tl = nav.toplevelList()
        const out = []
        for (let i = 0; i < tl.length; i++) {
            const t = tl[i]
            if (!t || !t.workspace) continue
            if (t.workspace.id !== nav.minimizedWorkspace) continue
            out.push(nav.describeToplevel(t))
        }
        return out
    }

    readonly property int activeWorkspaceWindowCount: openApps.length

    // The demote check used to hang off the list Process's reply. With the list
    // derived it runs whenever the list actually changes, which is strictly
    // earlier and strictly more often.
    onOpenAppsChanged: demoteIfWorkspaceEmptied()

    // Left in place because ~10 sites call it, and because there is still one
    // real thing to refresh: the terminal pane geometry. On a grid workspace it
    // now costs nothing at all.
    function refreshOpenApps() {
        if (displayedIsTerminal) refreshPaneRects(displayedWorkspace)
    }

    function refreshMinimizedApps() { /* derived — see minimizedApps */ }

    // Closing the last window on the PC workspace used to leave the shell in
    // "app_running" over an empty desktop: arrow keys were routed to an app that
    // no longer existed, so Down did nothing and the only way out was Home. The
    // state machine could promote into app_running but never demote on its own.
    //
    // Rofi is deliberately excluded. It is a layer surface, so it never appears
    // in openApps — demoting while it is up would take the keyboard grab back
    // from the launcher the user is typing into.
    function demoteIfWorkspaceEmptied() {
        if (!isPCWorkspace) return
        if (state !== "app_running") return
        if (openApps.length > 0) return
        if (pendingAppLaunch || appLauncherProcess.running) return
        // openApps is a snapshot that can be a beat behind — this fired once on
        // a list fetched just BEFORE a newly launched app appeared, demoting the
        // shell back to the bar over an app that had in fact just opened. Check
        // the live compositor state before acting on the stale one.
        if (liveWindowCountOnActiveWorkspace() > 0) return
        state = "selector"
        requestBarFocus()
        logTransition("app_running", "selector", "(the PC workspace is empty again)")
    }

    function countWindowsOnActiveWorkspace() {
        return openApps.length
    }

    // Live count straight from Quickshell's Hyprland IPC model, with no shell-out
    // and no waiting. `openApps` is refreshed by a Process, so for a few hundred
    // milliseconds after a workspace switch it still describes the workspace we
    // just left — long enough for a Down press to be decided on stale data.
    // Anything that must branch on "is something running here?" the instant a key
    // arrives uses this; the dock still renders from openApps, which is fine
    // because it only has to be right a frame later.
    function liveWindowCountOnActiveWorkspace() {
        const tl = (Hyprland.toplevels && Hyprland.toplevels.values) ? Hyprland.toplevels.values : []
        let n = 0
        for (let i = 0; i < tl.length; i++) {
            const t = tl[i]
            if (t && t.workspace && t.workspace.id === activeWorkspace) n++
        }
        return n
    }

    Process {
        id: wmFocusProcess
        onExited: Qt.callLater(refreshOpenApps)
    }

    function focusApp(address) {
        console.log("focusApp: called with", address, "activeWorkspace:", activeWorkspace)
        if (!address) return
        focusedAppAddress = address
        state = "app_running"
        wmFocusProcess.command = ["/home/camelandpigeon/nuc-tv-shell/system/window-manager.sh", "focus", address]
        wmFocusProcess.running = false
        wmFocusProcess.running = true
    }

    // Fires a window-title focus dispatch after a short delay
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

    Process {
        id: wmCloseProcess
        onExited: Qt.callLater(refreshOpenApps)
    }

    function closeApp(address) {
        console.log("closeApp: called with", address)
        if (!address) return
        const app = openApps.find(a => a.address === address)
        const pid = (app && app.pid) ? String(app.pid) : ""
        wmCloseProcess.command = ["/home/camelandpigeon/nuc-tv-shell/system/window-manager.sh", "close", address, pid]
        wmCloseProcess.running = false
        wmCloseProcess.running = true
    }

    Process {
        id: wmToggleProcess
        onExited: Qt.callLater(refreshOpenApps)
    }

    function minimizeApp(address) {
        console.log("minimizeApp: called with", address)
        if (!address) return
        wmToggleProcess.command = ["/home/camelandpigeon/nuc-tv-shell/system/window-manager.sh", "minimize", address]
        wmToggleProcess.running = false
        wmToggleProcess.running = true
    }

    // The other half of minimize. Without this a parked window is unreachable —
    // nothing else in the shell looks at the special:minimized workspace, so the
    // minimize button would simply eat windows.
    function restoreApp(address) {
        console.log("restoreApp: called with", address, "-> ws", activeWorkspace)
        if (!address) return
        // Fallback was a literal 6, from the order where that meant PC.
        const pcWs = workspaceIdForRole("desktop")
        // Last resort is the FIRST configured workspace, not a literal 1 — with
        // ids decoupled from position (T-078) there is no guarantee a workspace
        // numbered 1 exists at all.
        const ws = (activeWorkspace > 0) ? activeWorkspace : (pcWs > 0 ? pcWs : homeWorkspaceId())
        wmToggleProcess.command = ["/home/camelandpigeon/nuc-tv-shell/system/window-manager.sh", "restore", address, String(ws)]
        wmToggleProcess.running = false
        wmToggleProcess.running = true
        state = "app_running"
    }

    function toggleApp(address) {
        minimizeApp(address)
    }

    // Called before launching an app or opening Rofi. The focus dispatch is
    // what makes a spawned window land on the PC workspace instead of wherever
    // the compositor happens to be.
    //
    // It said `workspace = 6` until 2026-08-21 — a literal left over from the
    // order in which 6 meant PC. After two reorders it meant Terminal, so
    // opening the launcher genuinely moved the compositor onto the terminal
    // workspace and focused the kitty there; only app-launcher.sh's own
    // compensating dispatch pulled it back, which is the single reason this
    // never showed up as apps opening on the wrong workspace. Observed live in
    // the compositor's own event stream, not reasoned about. Ask by key.
    function beginAppLaunch() {
        const pcWs = workspaceIdForRole("desktop")
        if (pcWs > 0) {
            Hyprland.dispatch("hl.dsp.focus({workspace = " + pcWs + "})")
            activeWorkspace = pcWs
        }
        state = "app_running"
        pendingAppLaunch = true
        // The baseline for "did the launcher actually start something?" —
        // see appLauncherProcess.onExited. Taken AFTER the workspace is set,
        // so it counts the workspace the launcher is about to open over.
        windowCountAtLaunch = liveWindowCountOnActiveWorkspace()
        launchTimeoutTimer.restart()
    }

    // How many windows were on the launcher's workspace when it opened.
    // "Is this workspace empty?" and "did the launcher start something?" are
    // not the same question, and answering the second with the first is T-055.
    property int windowCountAtLaunch: 0

    Process {
        id: appLauncherProcess
        command: ["/home/camelandpigeon/nuc-tv-shell/system/app-launcher.sh"]
        onExited: (code, status) => {
            console.log("app-launcher.sh exited with code:", code)
            Qt.callLater(() => {
                refreshOpenApps()
                // Rofi closing means one of two things: the user dismissed it
                // (nothing launched -> show the bar again) or it launched
                // something and got retired (leave the new window alone).
                //
                // T-055. This used to ask `liveWindowCountOnActiveWorkspace()
                // === 0`, which distinguishes the two only when the launcher was
                // opened over an EMPTY workspace. Open it from PCTaskbar's
                // launch button with an app already up — the ordinary way to
                // use it — and the count is non-zero whichever thing happened,
                // so the shell stayed in app_running with the grab released and
                // every arrow key went nowhere until the user clicked the bar.
                // That is the whole bug, and it is why moving the grab between
                // surfaces under T-053 could not fix it: nothing was asking for
                // the grab back at all.
                //
                // Compare against the baseline instead. `windowCountAtLaunch`
                // is taken in beginAppLaunch(), so this is "did a window appear
                // while rofi was up", which is the actual question.
                // Something launched: the app owns the screen now, leave it.
                if (liveWindowCountOnActiveWorkspace() > windowCountAtLaunch) return

                // Deliberately NOT returnToBar(): that closes every app on the
                // workspace, and dismissing a launcher must never kill what was
                // already running there. This is the light demote that
                // demoteIfWorkspaceEmptied() uses — take the grab back, leave
                // the windows alone.
                //
                // Safe if it is wrong. Should the launched window merely be
                // late, the openwindow handler promotes straight back to
                // app_running and focuses it — which it could not do if the app
                // had been SIGTERMed on the way past.
                if (state !== "selector") {
                    const from = state
                    if (soundMgr) soundMgr.playBack()
                    state = "selector"
                    requestBarFocus()
                    logTransition(from, "selector", "(launcher dismissed, nothing new opened)")
                }

                // ⚠ OUTSIDE the `state !== "selector"` guard, and that placement
                // is the whole point. This used to `return` early when the state
                // was already "selector" — but "already selector" is precisely
                // the case where changing the state re-asserts nothing and the
                // user is left holding a dead remote. Ask for the grab either
                // way; regrabKeyboard() is a no-op in app_running.
                regrabKeyboard()
            })
        }
    }

    Process {
        id: closeRofiProcess
        command: ["sh", "-c", "pkill -x rofi 2>/dev/null || true"]
    }

    // True from the moment the launcher is spawned until something kills it.
    // Rofi is a layer surface, so it is invisible to every window list and
    // there is no event to say it has gone — this flag is the only handle on it.
    property bool rofiMaybeUp: false

    // Guarded, because this used to fire on EVERY workspace change: a
    // `sh -c pkill` spawn per arrow press, on a two-core box, during the page
    // transition. Rofi can only ever be up on the PC workspace, so anywhere
    // else with the flag clear there is nothing to kill.
    function closeRofi() {
        if (!rofiMaybeUp && !isPCWorkspace) return
        rofiMaybeUp = false
        closeRofiProcess.running = false
        closeRofiProcess.running = true
    }

    // Rofi is a layer surface, so it never appears in openApps and the shell has
    // no other way to know it is on screen. shell.qml needs this to keep the
    // backdrop drawn underneath it — without it the launcher opened over bare
    // compositor background and read as a panel floating on a black screen.
    readonly property bool launcherRunning: appLauncherProcess.running

    // Second-chance focus, for the case where Down arrives on a workspace whose
    // window list has not come back yet: Hyprland says something is running here
    // but we do not know its address yet, so wait for the list and then focus.
    Timer {
        id: focusWindowTimer
        interval: 250
        repeat: false
        onTriggered: {
            if (openApps.length > 0) {
                focusApp((openApps.find(a => a.isFocused) || openApps[0]).address)
            }
        }
    }

    function launchAppLauncher() {
        console.log("launchAppLauncher: spawning rofi on the PC workspace")
        rofiMaybeUp = true
        beginAppLaunch()
        appLauncherProcess.command = ["/home/camelandpigeon/nuc-tv-shell/system/app-launcher.sh"]
        appLauncherProcess.running = false
        appLauncherProcess.running = true
    }

    Timer {
        id: launchTimeoutTimer
        interval: 15000
        repeat: false
        onTriggered: {
            if (!pendingAppLaunch) return
            pendingAppLaunch = false
            console.log("app launch: timed out waiting for the launched app's window")
            if (isPCWorkspace && state === "app_running" && liveWindowCountOnActiveWorkspace() === 0) {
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

    // Terminal-layout workspaces are places you WORK, not places an app takes
    // over the screen. (This comment named "5 = Terminal, 7 = dev scratch"
    // until 2026-08-21; both were gone with T-064. The test is the TYPE, which
    // is why the code below survived the reorder and the comment did not.) The bar must stay put
    // there: the terminals are tiled, not fullscreen, and hiding the bar the
    // moment they appear leaves no visible way back out to the other
    // workspaces.
    readonly property bool isTerminalWorkspace: {
        const ws = currentWorkspaceConfig()
        return !!(ws && ws.type === "terminal-layout")
    }

    // ---- Where the terminal panes actually ARE, in screen coordinates ----
    //
    // The pane overlay used to compute this arithmetically — outer gap, inner
    // gap, "the left pane is half the width" — and it was out by 171px, because
    // it added the bar's reserved zone to coordinates that were ALREADY inside
    // a surface the compositor had pushed down by that same zone, and because
    // it ran Hyprland's gap values through Theme.sf(). Hyprland's gaps are raw
    // pixels; scaling them is meaningless. Two independent guesses at a layout
    // the compositor already knows exactly.
    //
    // So the numbers come from `hyprctl clients` via window-manager.sh, which
    // the dock already runs on every workspace change — no extra shell-out.
    //
    // Quickshell's own `Hyprland.toplevels` is NOT usable here, and it looks
    // like it should be: `lastIpcObject` carries `at`/`size`, but it is only
    // refreshed on toplevel events, not when the COMPOSITOR resizes a window.
    // Measured 2026-08-15: it reported [21,21] 2518x1398 (the geometry from
    // the instant before the bar mapped) while hyprctl said [21,200] 2518x1219.
    //
    // Cached per workspace because the list arrives asynchronously: a page
    // transition needs the rects on the frame it starts, and the panes on a
    // terminal workspace do not move between visits.
    // ---- PHYSICAL -> LOGICAL pixels. Read before using any hyprctl geometry ----
    //
    // hyprctl reports windows in PHYSICAL output pixels. The Qt scene is
    // LOGICAL: `Screen.devicePixelRatio` is 1.7 on this box, so a 2560x1440
    // output is a 1506x847 scene. They are different units and mixing them is
    // T-052 — the pane reveal used hyprctl rects verbatim, so every hole was
    // drawn 1.7x too big and 1.7x too far down, and the strip under the bar
    // stayed covered for the whole animation.
    //
    // The caches below stay in PHYSICAL pixels on purpose, so `nav dump` can be
    // compared directly against `hyprctl clients` when debugging. Convert at the
    // point of DRAWING, through this one helper, so the two consumers
    // (TerminalWorkspace's panes and ContentGrid's app windows) cannot drift.
    readonly property real physToLogical: 1 / Screen.devicePixelRatio

    function toLogicalRects(list) {
        const out = []
        if (!list) return out
        const f = nav.physToLogical
        for (let i = 0; i < list.length; i++) {
            const r = list[i]
            out.push({ x: r.x * f, y: r.y * f, w: r.w * f, h: r.h * f })
        }
        return out
    }

    property var paneRectCache: ({})

    function cachePaneRects(wsId, list) {
        const out = []
        for (let i = 0; i < list.length; i++) {
            const w = list[i]
            if (!w || w.w <= 0 || w.h <= 0) continue
            out.push({ x: w.x, y: w.y, w: w.w, h: w.h })
        }
        if (out.length === 0) return
        const next = Object.assign({}, nav.paneRectCache)
        next[wsId] = out
        nav.paneRectCache = next
    }

    // Rects for a workspace, or [] if none have ever been seen. Callers fall
    // back to their own layout for the empty case — which is only ever the
    // first visit to a terminal workspace after a shell start.
    function terminalPaneRects(wsId) {
        const c = nav.paneRectCache[wsId]
        return c ? c : []
    }

    // The one remaining shell-out on the navigation path, and it is deliberately
    // narrow: terminal workspaces only. Grid workspaces never run it.
    //
    // ⚠ This comment used to claim the fetch is "fired at the START of the
    // transition so its ~54ms lands during the exit animation". It is NOT —
    // paneGeomSettleTimer fires it 60ms AFTER the page swap, because it has to
    // wait for the new exclusive zone (see that timer). The stale claim cost a
    // session's worth of wrong diagnosis on T-069; the cost it describes is
    // real but it lands in the wrong place.
    //
    // It is also not on the critical path for a REPEAT visit: cachePaneRects
    // never clears, so from the second arrival onward TerminalWorkspace already
    // has measured rects and reveals immediately. This fetch is the first
    // visit after a shell start, plus keeping the cache honest afterwards.
    //
    // It has to be hyprctl and not Hyprland.toplevels — see the openApps
    // comment above for why that model's geometry is stale.
    Process {
        id: paneGeomProcess
        property int wsId: 0
        stdout: SplitParser {
            onRead: (data) => {
                try { nav.cachePaneRects(paneGeomProcess.wsId, JSON.parse(data)) } catch (e) {}
            }
        }
    }

    // The fetch waits for the compositor to have applied the new exclusive zone
    // — read it too early and it returns the panes at their released,
    // full-screen size, which would then snap mid-reveal. The analytic fallback
    // in TerminalWorkspace covers this window exactly, so nothing is missing
    // while it runs.
    Timer {
        id: paneGeomSettleTimer
        interval: 60
        repeat: false
        onTriggered: nav.refreshPaneRects(nav.displayedWorkspace)
    }

    function refreshPaneRects(wsId) {
        if (!wsId || wsId < 1) return
        paneGeomProcess.wsId = wsId
        paneGeomProcess.command = ["/home/camelandpigeon/nuc-tv-shell/system/window-manager.sh",
                                   "list", String(wsId)]
        paneGeomProcess.running = false
        paneGeomProcess.running = true
    }

    // ---- VPN state, polled ONCE for the whole shell ----
    //
    // Lives here rather than in VpnStatusIndicator because there are now two
    // consumers — the bottom-right status block and the dot on the selector
    // bar's pill (T-024) — and a poller per consumer is how this shell has hurt
    // itself before. The audio visualiser leaked one polling process per reload
    // and ten of them were live at ~3.5% of a core each on a 2-core box.
    //
    // /tmp/vpn-status.json is written by vpn/nord-monitor.sh. A partial write
    // parses as garbage, so a failed parse KEEPS THE PREVIOUS STATE rather than
    // reporting "disconnected" — a VPN readout that blinks to DOWN because it
    // caught a half-written file is worse than one that is a second stale.
    property bool vpnConnected: false
    property string vpnStatusText: "Checking..."
    property string vpnCountry: "United Kingdom"
    property string vpnCity: "London"
    property string vpnProtocol: "NORDLYNX"
    property bool vpnKillswitch: true
    property int vpnLatency: 0

    // Server/hostname only, not exposed in the readout — tracked purely to
    // notice a RECONNECT that never dips through disconnected (nord-monitor.sh's
    // BBC-block rotation: `nordvpn connect` while already connected, exit
    // changes, `connected` stays true the whole time). vpnCity alone is not
    // enough — a rotation can land on a different server in the same city.
    property string vpnServer: ""

    // T-051: has vpnConnected ever reflected a real poll? Guards the notice
    // below from firing on the very first load, where default(false) ->
    // real-value is not a transition, just the initial sync.
    property bool vpnStatusEverLoaded: false

    // Consumed by shell.qml's Notice in BarWindow — the one window that stays
    // mapped in app_running, which is exactly when GeForce NOW/Mubi's VPN
    // exception (vpn/vpn-exception.sh) fires this.
    signal vpnNotice(string text)

    FileView {
        id: vpnStatusFile
        path: "/tmp/vpn-status.json"
        onLoaded: {
            try {
                const data = JSON.parse(text())
                const wasConnected = nav.vpnConnected
                const wasServer = nav.vpnServer
                nav.vpnConnected = !!data.connected
                nav.vpnStatusText = data.status || (data.connected ? "Connected" : "Disconnected")
                nav.vpnCountry = data.country || "United Kingdom"
                nav.vpnCity = data.city || ""
                nav.vpnProtocol = data.protocol || "NORDLYNX"
                nav.vpnKillswitch = !!data.killswitch
                nav.vpnLatency = data.latency_ms || 0
                nav.vpnServer = data.server || ""

                if (nav.vpnStatusEverLoaded) {
                    if (wasConnected !== nav.vpnConnected) {
                        nav.vpnNotice(nav.vpnConnected
                            ? "VPN restored — " + (nav.vpnCity || nav.vpnCountry)
                            : "VPN off — kill switch disabled")
                    } else if (nav.vpnConnected && wasServer !== nav.vpnServer
                               && wasServer !== "" && nav.vpnServer !== "") {
                        // Reconnected without ever reporting disconnected — a
                        // BBC-block rotation, most likely. Distinct message
                        // from "restored" since the tunnel never actually
                        // dropped, just moved exits.
                        nav.vpnNotice("VPN reloaded — " + (nav.vpnCity || nav.vpnCountry))
                    }
                }
                nav.vpnStatusEverLoaded = true
            } catch (e) {
                // Partial write — keep what we had.
            }
        }
    }

    Timer {
        interval: 2000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: vpnStatusFile.reload()
    }

    // ---- Which workspace is this? Ask by KEY, never by number ----
    //
    // Workspace IDs are an ordering decision and they have now moved twice
    // (2026-08-15: Gaming 4->3, PC 6->4, Util 3->6). Every `activeWorkspace === 6`
    // scattered through the shell had to be re-checked by hand each time, and a
    // blind find/replace was actively dangerous on this pass because 6 meant PC
    // before and means Util after.
    //
    // `key` in config.json is stable and semantic (media/audio/gaming/pc/
    // terminal/util/dev), so it survives any reorder. Reordering is now a
    // config.json edit plus the Hyprland side — no QML changes at all.
    readonly property string currentKey: {
        const ws = currentWorkspaceConfig()
        return ws && ws.key ? ws.key : ""
    }

    // GOING somewhere by key, as opposed to asking where you are. The absence
    // of this is why VpnStatusIndicator still contained a literal
    // `switchWorkspace(3)` after the 2026-08-15 reorder: 3 was Util when that
    // line was written and is Gaming now, so clicking the VPN readout opened
    // the Gaming page. Nothing failed loudly — it is precisely the silent
    // breakage the key rule above exists to prevent, and the rule only holds if
    // there is a by-key way to do every job.
    //
    // Returns -1 when no workspace carries the key, so callers can decline
    // rather than jumping somewhere arbitrary.
    function workspaceIdForKey(key) {
        const list = nav.workspaces || []
        for (let i = 0; i < list.length; i++) {
            if (list[i].key === key) return list[i].id
        }
        return -1
    }

    function switchToKey(key) {
        const id = workspaceIdForKey(key)
        if (id > 0) switchWorkspace(id)
        return id
    }

    // ---- Roles (T-080) ----
    //
    // A `role` is what a workspace DOES; `key` is what it is called. They were
    // the same thing until now, which meant behaviour was bolted to a name:
    // `key === "util"` gated the settings page, `key === "pc"` gated the dock
    // and the launcher, `key === "terminal"` gated the terminal handling. So a
    // workspace could be reordered freely but not renamed, and there could
    // never be two of anything.
    //
    // Roles in use: "settings", "desktop", "terminal". A workspace with no role
    // is an ordinary page and needs none — media, audio and gaming have none.
    //
    // Ask for a role when the question is "wherever X lives" (the VPN readout
    // jumping to settings, the launcher needing the desktop). Ask for a key
    // only when you genuinely mean one specific named workspace.
    function currentRoleIs(role) {
        if (!role) return false
        const ws = currentWorkspaceConfig()
        return !!(ws && ws.role && ws.role === role)
    }

    // ⚠ Both guards are load-bearing. Most workspaces have NO role, so their
    // `role` is undefined — and a bare `list[i].role === role` therefore
    // MATCHES every role-less page when called with undefined or "". A caller
    // that passed a missing value would silently land on whichever ordinary
    // page came first rather than declining. Caught by the T-080 tests.
    function workspaceIdForRole(role) {
        if (!role) return -1
        const list = nav.workspaces || []
        for (let i = 0; i < list.length; i++) {
            if (list[i].role && list[i].role === role) return list[i].id
        }
        return -1
    }

    function switchToRole(role) {
        const id = workspaceIdForRole(role)
        if (id > 0) switchWorkspace(id)
        return id
    }

    // ---- Position vs identity (T-078) ----
    //
    // `id` used to mean three things at once: the Hyprland workspace number,
    // the position in the bar, and the sort order. That is why reordering was
    // a renumber, and a renumber is what silently desynced windowrules.lua —
    // see T-077 for the full write-up.
    //
    // Split, the rule is: ORDER IS THE ARRAY POSITION. `id` is the Hyprland
    // number and nothing else, stable for the life of the workspace. Ids no
    // longer have to be contiguous, ascending, or 1-based, and NOTHING may do
    // arithmetic on one to reach a neighbour. Everything that used to add or
    // subtract goes through these two.
    //
    // Both return -1 rather than clamping, so a caller that has fallen out of
    // step declines instead of jumping somewhere arbitrary — the same contract
    // as workspaceIdForKey above, for the same reason.
    function indexForId(id) {
        const list = nav.workspaces || []
        for (let i = 0; i < list.length; i++) {
            if (list[i].id === id) return i
        }
        return -1
    }

    function idForIndex(i) {
        const list = nav.workspaces || []
        if (i < 0 || i >= list.length) return -1
        return list[i].id
    }

    // "The workspace n places along from where we are." The clamp lives here,
    // once, instead of at every call site — and it clamps the INDEX, which is
    // the thing that is genuinely bounded by the list.
    function idForStep(delta) {
        const here = indexForId(nav.activeWorkspace)
        if (here < 0) return -1
        const list = nav.workspaces || []
        const want = Math.max(0, Math.min(list.length - 1, here + delta))
        return idForIndex(want)
    }

    // Role-based since T-080, so renaming a workspace cannot silently turn its
    // behaviour off. Every consumer reads these flags rather than the key, so
    // this definition is the only place that had to change — ~35 call sites
    // across the shell were already going through them.
    readonly property bool isPCWorkspace: currentRoleIs("desktop")
    readonly property bool isUtilWorkspace: currentRoleIs("settings")
    // The 3-pane Claude/asciiquarium/shell workspace specifically, NOT the dev
    // scratch — both are type "terminal-layout" but only this one is built by
    // terminal-layout.sh.
    // The one terminal workspace. `dev` stopped existing under T-064 — the
    // ws7 scratch became this, and the 3-pane ws5 was dropped. Do not
    // reintroduce a second key-based terminal flag; `isTerminalWorkspace`
    // (type === "terminal-layout") is the general test, this is the key one.
    // The role, not the key. `isTerminalWorkspace` above stays TYPE-based —
    // "is this page a terminal layout" is genuinely a question about the page's
    // type, whereas this one means "the terminal workspace", which is a role.
    readonly property bool isMainTerminalWorkspace: currentRoleIs("terminal")

    readonly property bool isGridWorkspace: {
        const ws = currentWorkspaceConfig()
        // "apps" was tested here and in two other places and appears in no
        // config; it was an alias for "app-launcher" that never shipped.
        // Removed T-080 — a type that cannot occur is a branch nobody can test.
        return !!(ws && (ws.type === "grid" || ws.type === "widgets" || ws.type === "app-launcher"))
    }

    function currentTileCount() {
        const ws = currentWorkspaceConfig()
        if (isPCWorkspace || (ws && ws.type === "app-launcher")) {
            return appsCount
        }
        return (ws && ws.tiles) ? ws.tiles.length : 0
    }

    function columnsForCount(n) {
        if (isPCWorkspace) return appCols
        if (n <= 0) return 1
        if (n <= 3) return n        // single row for small counts
        return Math.ceil(Math.sqrt(n)) // squarish grid otherwise
    }

    // ---- Taking the keyboard grab back (T-055) ----
    //
    // `WlrLayershell.keyboardFocus` is a BINDING, and Quickshell sends the
    // layer surface's keyboard-interactivity request when that binding's VALUE
    // CHANGES. A shell already sitting in "selector" is already Exclusive, so
    // nothing re-evaluates and nothing is sent.
    //
    // That is the literal sense in which "nothing re-asserts the grab": there
    // was no assertion left to make. `state = "selector"` re-asserts NOTHING
    // when the state is already "selector" — which is why the first fix worked
    // on the paths that happened to be in app_running and did nothing at all on
    // the paths that were not.
    //
    // rofi holds the keyboard while it is up. When it goes, Hyprland has no
    // reason to hand the grab back to a surface that has not asked for it, so
    // the arrows go nowhere until a click re-focuses the surface. That is the
    // user's report, word for word.
    //
    // So force the value to change: drop to None for one tick and let it come
    // back Exclusive. Either way round that is a real reconfigure of the
    // surface, which is the thing that was missing.
    property int regrabSeq: 0

    // ---- Why 90ms and not 1ms ----
    //
    // The first version of this used `interval: 1`, and that is very likely
    // useless. QML property writes inside one frame are coalesced: Quickshell
    // pushes layer-surface state at frame boundaries, so `keyboardReleased`
    // going true and back to false inside a single ~16ms frame can be committed
    // as NO net change, and the compositor is never told anything. A pulse the
    // compositor cannot observe is not a re-assert.
    //
    // The user's own workaround is the evidence for this: what reliably brings
    // the shell back for them is opening an app and then closing or minimising
    // it — a state change that lasts many frames and moves a real window in and
    // out of the focus stack. Nothing shorter has ever worked for them, which
    // is exactly what a sub-frame blip would look like.
    //
    // 90ms is ~5 frames at 60Hz: long enough that None and Exclusive are two
    // separate commits with certainty, short enough to be invisible. The cost is
    // a ~90ms window after rofi closes where keys do not reach the shell, which
    // is far cheaper than the bug.
    Timer {
        id: regrabTimer
        interval: 90
        repeat: false
        onTriggered: {
            keyboardReleased = false
            regrabSeq++
            // ⚠ The counter is load-bearing, not decoration. The qslog DEDUPES
            // identical lines, so a bare "grab re-asserted" would be invisible
            // from the second occurrence on — and repeated occurrences are
            // exactly what this needs to be verified against.
            console.log("regrab #" + regrabSeq + ": keyboard grab re-asserted")
        }
    }

    function regrabKeyboard() {
        // An app genuinely owns the keyboard in this state; taking it back here
        // would be the Kodi black-screen bug from the other direction.
        if (state === "app_running") return
        keyboardReleased = true
        regrabTimer.restart()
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
        // The PC workspace is desktop mode — its taskbar exists to switch
        // between apps that stay open, so closing them would break that model.
        if (isPCWorkspace) return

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
        // T-084: shell.qml checks `powerMenuOpen` ABOVE `keyboardReleased` when
        // deciding the grab, so a power menu left open here would keep the grab
        // and defeat the one documented way out of a stuck one (CLAUDE.md hard
        // rule 4 names Super+Shift+Escape as exactly that). The escape hatch has
        // to beat every feature, this one included.
        powerMenuOpen = false
        keyboardReleased = true
        console.log("KEYBOARD: grab released by user shortcut — press the focusbar bind to take it back")
    }

    function returnToBar() {
        if (soundMgr) soundMgr.playBack()
        // Home means "put me back at the bar", so it takes the power menu down
        // with it. It can only arrive here from a global shortcut while the
        // menu is up — the menu swallows every key that comes through
        // handleKeyEvent (T-084).
        powerMenuOpen = false
        closeRofi()
        const from = state
        // Taking focus back implies un-releasing it, otherwise the bar would
        // become visibly focused while still ignoring every key.
        keyboardReleased = false
        state = "selector"
        // Home means "show me the bar", NOT "go to Media". This used to bounce
        // you to workspace 1 from anything above 6, so pressing Home on the dev
        // terminal threw you onto the Media page — reported as "it always
        // defaults to the media page, which is annoying". Home now leaves you
        // exactly where you are, with the bar up and that workspace's bubble
        // selected.
        closeAppsOnActiveWorkspace()
        // T-025's close half. Deliberately AFTER the close and not gating it —
        // this plays alongside the SIGTERM rather than delaying it, so the
        // droplet shutting over the window covers exactly the time the window
        // takes to die, and Home never waits on an animation. See
        // contractWindowReveal.
        contractWindowReveal()
        requestBarFocus()
        logTransition(from, "selector", "(home / focusbar — apps on this workspace closed)")
    }

    function switchWorkspace(n) {
        if (n === activeWorkspace) return
        if (soundMgr) soundMgr.playWorkspaceSwitch()
        closeRofi()
        activeWorkspace = n
        focusedTile = 0
        searchQuery = ""
    }

    // ---- Key routing (called from shell.qml's Keys.onPressed) ----
    function handleKeyEvent(event) {
        userInteracted = true
        // The power menu is modal over every state, so it gets first refusal on
        // every key and swallows the lot (T-084). In particular Escape must NOT
        // fall through to returnToBar() here — that closes every window on the
        // active workspace, which is a spectacular thing for "close this menu"
        // to do while the user is watching something.
        if (powerMenuOpen) { handlePowerMenuKey(event.key); return }
        if (state === "selector") handleSelectorKey(event.key)
        else if (state === "grid") handleGridKeyEvent(event)
        else if (state === "app_running") handleAppRunningKey(event.key)
    }

    function handleKey(key) {
        handleKeyEvent({ key: key, text: "", modifiers: Qt.NoModifier })
    }

    function handleSelectorKey(key) {
        if (key === Qt.Key_Left) {
            // Steps the POSITION, not the id (T-078). `activeWorkspace - 1`
            // only ever worked because ids happened to be contiguous and in
            // array order; it is what forced a reorder to be a renumber.
            const prev = idForStep(-1)
            if (prev > 0) switchWorkspace(prev)
        } else if (key === Qt.Key_Right) {
            const next = idForStep(1)
            if (next > 0) switchWorkspace(next)
        } else if (key === Qt.Key_Down || key === Qt.Key_Return || key === Qt.Key_Enter) {
            if (soundMgr) soundMgr.playNavTick()
            const ws = currentWorkspaceConfig()
            if (isMainTerminalWorkspace) {
                // One plain terminal, spawned once by autostart.lua and kept for
                // the life of the session. No layout script runs here any more:
                // the 3-pane spawn belonged to the old ws5 (T-064), and calling
                // terminal-layout.sh on arrival is what used to steal the grab.
                state = "app_running"
                logTransition("selector", "app_running", "(terminal workspace)")
                // Regex, not a literal: Hyprland's `title:` selector matches on
                // one. The window autostart spawns is `nuc-terminal`, but a shell
                // that has been up since before T-064 still has the old
                // `nuc-dev-terminal` window on it — match either rather than
                // making Down do nothing until the next reboot.
                focusWindowTitleTimer.pendingTitle = "nuc-(dev-)?terminal"
                focusWindowTitleTimer.restart()
            } else if (isPCWorkspace || (ws && ws.type === "app-launcher")) {
                // Down on the PC workspace means "take me into this screen".
                // What that means depends on whether anything is running:
                //
                //   nothing open -> the launcher, so there is something to do
                //   apps open    -> the apps themselves
                //
                // Popping Rofi over a running app was the old behaviour and it
                // is exactly backwards: the launcher is an overlay that steals
                // focus, so it hid the app you were trying to get back to. The
                // launcher is still one click away on the dock's LAUNCH APP
                // button, which is an explicit request rather than a side
                // effect of navigating.
                if (liveWindowCountOnActiveWorkspace() > 0) {
                    logTransition("selector", "app_running",
                                  "(workspace " + activeWorkspace + ", app(s) already open — focusing instead of launching)")
                    closeRofi()
                    state = "app_running"
                    // openApps may not have caught up yet, so fall back to
                    // whatever Hyprland says is focused on this workspace.
                    const known = openApps.find(a => a.isFocused) || openApps[0]
                    if (known) {
                        focusApp(known.address)
                    } else {
                        Qt.callLater(() => {
                            refreshOpenApps()
                            focusWindowTimer.restart()
                        })
                    }
                } else {
                    logTransition("selector", "app_running",
                                  "(workspace " + activeWorkspace + ", launching rofi app-launcher)")
                    launchAppLauncher()
                }
            } else if (ws && (ws.type === "grid" || ws.type === "widgets")) {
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

        // The Util workspace is a settings menu, not a tile grid: it has two
        // columns and rows of controls, so it does its own arrow handling. The
        // bar owns the keyboard grab in this state, so keys reach it by signal
        // rather than by the page taking focus.
        if (isUtilWorkspace) {
            utilKey(key)
            return
        }

        const count = currentTileCount()
        const cols = isPCWorkspace ? appCols : gridColumns

        // Workspace 6: Live text search input
        if (isPCWorkspace) {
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
            if (soundMgr) soundMgr.playTileFocus()
            focusedTile = Math.max(0, focusedTile - 1)
        } else if (key === Qt.Key_Right) {
            if (soundMgr) soundMgr.playTileFocus()
            focusedTile = Math.min(Math.max(0, count - 1), focusedTile + 1)
        } else if (key === Qt.Key_Down) {
            if (soundMgr) soundMgr.playTileFocus()
            const next = focusedTile + cols
            if (next < count) {
                focusedTile = next
            } else if (focusedTile < count - 1) {
                focusedTile = count - 1
            }
        } else if (key === Qt.Key_Up) {
            if (focusedTile < cols) {
                if (soundMgr) soundMgr.playBack()
                state = "selector"
                logTransition("grid", "selector")
                return
            }
            if (soundMgr) soundMgr.playTileFocus()
            focusedTile -= cols
        } else if (key === Qt.Key_Return || key === Qt.Key_Enter) {
            if (soundMgr) soundMgr.playLaunch()
            if (isPCWorkspace) {
                requestLaunchApp(focusedTile)
            } else {
                launchFocusedTile()
            }
        } else if (key === Qt.Key_Escape) {
            if (soundMgr) soundMgr.playBack()
            if (isPCWorkspace && searchQuery.length > 0) {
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

    // ---- What a tile actually runs (T-081) ----
    //
    // `launch.type` decides how the command is built:
    //   "app"    -> launch.command, verbatim. Anything with its own script or
    //               a plain binary ("steam -bigpicture", "nicotine").
    //   "kiosk"  -> apps/launch-kiosk.sh, assembled from url/profile/
    //               userAgent/vpnException. No `command` field at all.
    //
    // Kiosk tiles used to each name their own launch-<service>.sh, which were
    // the same Chromium flag block three times over. TWO OF THE THREE had
    // silently rotted — a comment inside the backslash-continuation chain cut
    // Mubi and Channel 4 off after four flags, so both opened a bare browser
    // with no URL and no --kiosk. Building the command from data means a new
    // service is a config entry and there is one flag block to keep right.
    //
    // The result is interpolated into `sh -c "setsid ... &"`, so every value
    // that comes from config.json is single-quoted here. A URL with a shell
    // metacharacter in it would otherwise run as a command — and after T-082
    // these fields are typed in from the couch.
    function shellQuote(v) {
        return "'" + String(v).replace(/'/g, "'\\''") + "'"
    }

    function commandForTile(tile) {
        if (!tile || !tile.launch) return ""
        const L = tile.launch

        if (L.type === "kiosk") {
            if (!L.url || !L.profile) {
                console.warn("commandForTile:", tile.id,
                             "is a kiosk tile but is missing url or profile —",
                             "refusing to launch a browser with no page.")
                return ""
            }
            let cmd = "/home/camelandpigeon/nuc-tv-shell/apps/launch-kiosk.sh"
                    + " --profile " + shellQuote(L.profile)
                    + " --url " + shellQuote(L.url)
            if (L.userAgent) cmd += " --user-agent " + shellQuote(L.userAgent)
            if (L.vpnException) cmd += " --vpn-exception"
            return cmd
        }

        return L.command || ""
    }


    // ---- Launching (T-013) ----
    function launchFocusedTile() {
        if (soundMgr) soundMgr.playLaunch()
        const ws = currentWorkspaceConfig()
        if (!ws || !ws.tiles || !ws.tiles[focusedTile]) return
        const tile = ws.tiles[focusedTile]
        const command = commandForTile(tile)
        if (!command) return
        console.log("launchFocusedTile:", tile.label, "->", command, "on ws:", activeWorkspace)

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

        // Seed the reveal at the tile that was pressed, so the app appears to
        // grow out of the thing the user chose rather than out of the middle of
        // the screen. Recorded here because this is the only place that knows a
        // launch came from a tile at all — a window arriving from autostart or a
        // script leaves this at -1 and seeds from its own centre. See T-025.
        revealSeedTile = focusedTile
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
                "setsid " + command + " >/dev/null 2>&1 </dev/null &"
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
            pendingLaunchCommand = command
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

    // The 3-pane terminal spawn that used to live here is GONE (T-064) along
    // with the workspace it built. `system/terminal-layout.sh` is still in the
    // tree — the user asked to drop that workspace "for now" — but NOTHING
    // calls it any more, and nothing on the nav path should: it dispatches
    // focus, which is how it used to steal Quickshell's exclusive grab on mere
    // arrival at the workspace.
}
