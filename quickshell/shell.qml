// shell.qml — Quickshell entry point (T-009/T-010/T-011/T-012/T-024)
//
// Architecture:
//   - BarWindow: 300px top-anchored bar, always mapped.
//     Holds exclusive keyboard focus whenever Quickshell is active
//     (both "selector" and "grid" states), avoiding layer-shell focus
//     loss or race conditions. Releases focus only in "app_running".
//   - GridWindow: mapped only when active workspace has content (Media/DJ/Gaming/PC).
//     Unmapped in "app_running" or on workspace 5 (Terminal).

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pipewire
import Quickshell.Hyprland
import "components"

Scope {
    id: root

    SoundManager {
        id: soundMgr
        nav: nav
    }

    // T-057. A Scope citizen rather than a child of any window: it watches
    // BlueZ over DBus and must keep doing so in app_running, when GridWindow
    // is unmapped. It raises text; it draws nothing.
    BluetoothNotifier {
        id: btNotifier
    }

    NavigationController {
        id: nav
        soundMgr: soundMgr
    }

    // ---- Dev IPC ----
    //
    // Drives the shell from a terminal exactly as the Rii remote would:
    //
    //   quickshell -p ~/nuc-tv-shell/quickshell ipc call nav key Down
    //   quickshell -p ~/nuc-tv-shell/quickshell ipc call nav dump
    //
    // This exists because neither `wtype` nor `ydotool` is installed on this
    // box, so an arrow-key-driven UI otherwise cannot be tested at all without
    // a human at the TV pressing keys — which has repeatedly meant shipping
    // navigation changes unverified. Read-only apart from the keys it injects,
    // and it goes through the same handleKey() path as real input, so it cannot
    // drift from what the remote does.
    IpcHandler {
        target: "nav"

        function key(name: string): string {
            const map = {
                "up": Qt.Key_Up, "down": Qt.Key_Down,
                "left": Qt.Key_Left, "right": Qt.Key_Right,
                "enter": Qt.Key_Return, "return": Qt.Key_Return,
                "escape": Qt.Key_Escape, "esc": Qt.Key_Escape,
                "home": Qt.Key_Home, "backspace": Qt.Key_Backspace
            }
            const k = map[String(name).toLowerCase()]
            if (k === undefined) return "unknown key: " + name
            nav.handleKey(k)
            return "ok: " + name + " -> state=" + nav.state + " ws=" + nav.activeWorkspace
        }

        function gotoWorkspace(id: int): string {
            // Validate against the configured list, not a range (T-078). This
            // is the harness the reorder gets tested through, so it has to
            // refuse a bad id out loud rather than parking activeWorkspace on
            // a workspace that does not exist.
            if (nav.indexForId(id) < 0) return "no such workspace: " + id
            nav.switchWorkspace(id)
            return "ok: workspace " + id
        }

        function returnToBar(): string {
            nav.returnToBar()
            return "ok: state=" + nav.state
        }

        // Fire the glass toast with arbitrary text. Here so the notice can be
        // looked at without having to produce the EVENT that raises it — the
        // VPN one needs a tunnel to drop, and the bluetooth one needs a real
        // device, which on this box means physically waking a controller that
        // has gone to sleep. Checking a wrap or a margin should not cost a trip
        // to the sofa.
        function notice(text: string): string {
            nav.vpnNotice(String(text))
            return "ok: notice"
        }

        function dump(): string {
            return JSON.stringify({
                state: nav.state,
                workspace: nav.activeWorkspace,
                tile: nav.focusedTile,
                openApps: nav.openApps.map(a => a.title),
                minimized: nav.minimizedApps.map(a => a.title),
                workspaces: nav.workspaces,
                // The page actually on screen, which LAGS `workspace` during a
                // transition, plus whether a launch is in flight. Without these
                // two, "what is drawn right now" cannot be read from a script —
                // and that is exactly what a page-flash bug needs.
                displayed: nav.displayedWorkspace,
                launching: nav.launching,
                // The T-025 window-reveal phase. `reveal.on` is what holds the
                // grid's backdrop up over a mapping app, so a launch that ends
                // with it stuck true is the shell covering a running app — the
                // one failure mode of that ticket, and it is readable from a
                // script rather than needing a screenshot to catch.
                reveal: {
                    on: nav.revealingWindow,
                    open: nav.windowRevealed,
                    seedTile: nav.revealSeedTile,
                    fullscreen: nav.windowRevealFullscreen,
                    rects: nav.appWindowRects
                },
                // What the Util page's cursor is on. Check this BEFORE
                // sending an activate key over IPC — the util page has its
                // own two-column cursor that `state`/`tile` say nothing about.
                util: nav.utilCursor,
                // Real pane geometry for the active workspace, straight from
                // Hyprland. This is what the terminal reveal aligns to, and it
                // is in here so it can be checked without a screenshot.
                panes: nav.terminalPaneRects(nav.activeWorkspace)
            })
        }

        function reload(): string {
            nav.reloadConfig()
            return "ok: config reloaded"
        }

        function home(): string {
            nav.returnToBar()
            return "ok: state=" + nav.state
        }

        // The dock's buttons, callable without a mouse. These go through the
        // exact same NavigationController functions the pills click, so a pass
        // here means the button works — not just the script underneath it.
        function minimize(address: string): string {
            nav.minimizeApp(address)
            return "ok: minimize " + address
        }

        function restore(address: string): string {
            nav.restoreApp(address)
            return "ok: restore " + address
        }

        function close(address: string): string {
            nav.closeApp(address)
            return "ok: close " + address
        }

        // TEMPORARY (T-073) — what does Quickshell's Pipewire service actually
        // expose about other clients' streams? Remove once T-073 is settled.
        function pwdump(): string {
            const out = []
            const nodes = (Pipewire.nodes && Pipewire.nodes.values) ? Pipewire.nodes.values : []
            for (let i = 0; i < nodes.length; i++) {
                const n = nodes[i]
                if (!n) continue
                out.push({
                    name: n.name === undefined ? "<none>" : String(n.name),
                    desc: n.description === undefined ? "<none>" : String(n.description),
                    isStream: n.isStream === undefined ? "<none>" : n.isStream,
                    isSink: n.isSink === undefined ? "<none>" : n.isSink,
                    ready: n.ready === undefined ? "<none>" : n.ready,
                    hasAudio: n.audio !== undefined && n.audio !== null,
                    props: n.properties === undefined ? "<none>"
                           : Object.keys(n.properties).slice(0, 40)
                })
            }
            return JSON.stringify({ count: nodes.length, nodes: out }, null, 1)
        }

        function soundStatus(): string {
            return JSON.stringify({
                playing: soundMgr.isPlaying,
                position: soundMgr.position,
                duration: soundMgr.duration,
                volume: soundMgr.currentVolume,
                fadingIn: soundMgr.isFadingIn,
                fadingOut: soundMgr.isFadingOut
            })
        }

        function playAmbient(): string {
            soundMgr.fadeIn()
            return "ok: ambient fadeIn"
        }

        function pauseAmbient(): string {
            // Mirrors what an app taking the screen does, so the next return to
            // the shell picks a fresh random offset.
            soundMgr.wantsRandomOnResume = true
            soundMgr.fadeOut()
            return "ok: ambient fadeOut"
        }

        function randomSeek(): string {
            soundMgr.seekRandom()
            return "ok: random seek"
        }

        function sfx(name: string): string {
            if (name === "tick") soundMgr.playNavTick()
            else if (name === "focus") soundMgr.playTileFocus()
            else if (name === "switch") soundMgr.playWorkspaceSwitch()
            else if (name === "launch") soundMgr.playLaunch()
            else if (name === "back") soundMgr.playBack()
            return "ok: sfx " + name
        }
    }

    // Seed the skin's scale from the real output.
    //
    // Every authored pixel value in Theme is at the mockup's 3840x2160, and
    // Theme.s() rescales against this. Bound rather than set once, because the
    // display genuinely changes under this shell: it has run at both 4K and
    // 1440p in a day, and a monitor hotplug is a known event here.
    //
    // Note the handoff doc's "the NUC outputs 1920x1080, halve every number"
    // is wrong for this machine — DP-1 is 2560x1440. Deriving the factor
    // instead of hardcoding it means neither figure can go stale.
    // Caer font family loaders
    FontLoader { id: fontCaerNone; source: "file:///home/camelandpigeon/nuc-tv-shell/quickshell/fonts/Caer-SpreadStyle-None.otf" }
    FontLoader { id: fontCaer025;  source: "file:///home/camelandpigeon/nuc-tv-shell/quickshell/fonts/Caer-SpreadStyle-025.otf" }
    FontLoader { id: fontCaer050;  source: "file:///home/camelandpigeon/nuc-tv-shell/quickshell/fonts/Caer-SpreadStyle-050.otf" }

    Binding {
        target: Theme
        property: "screenHeight"
        value: barWindow.screen ? barWindow.screen.height : 2160
    }
    Binding { target: Theme; property: "fontPrimary"; value: nav ? nav.fontPrimary : "Caer" }
    Binding { target: Theme; property: "fontPopups";  value: nav ? nav.fontPopups : "Caer" }
    Binding { target: Theme; property: "fontClock";   value: nav ? nav.fontClock : "Caer" }
    Binding { target: Theme; property: "fontVpn";     value: nav ? nav.fontVpn : "Caer" }
    Binding { target: Theme; property: "fontUtil";    value: nav ? nav.fontUtil : "Caer" }

    GlobalShortcut {
        name: "focusbar"
        description: "Refocus SelectorBar"
        onPressed: {
            console.log("[GlobalShortcut] focusbar triggered!")
            nav.returnToBar()
        }
    }

    // Counterpart to focusbar: hands the exclusive keyboard grab back to
    // Hyprland without killing the shell. See NavigationController's
    // releaseKeyboard() for why this exists.
    GlobalShortcut {
        name: "release"
        description: "Release Quickshell's exclusive keyboard grab"
        onPressed: {
            console.log("[GlobalShortcut] release triggered!")
            nav.releaseKeyboard()
        }
    }

    // The power key (T-084). Hyprland catches XF86Sleep and forwards it here as
    // a global shortcut, exactly like focusbar/release — so it works in every
    // nav state INCLUDING app_running, where this shell holds no keyboard grab
    // at all and could not otherwise see a key. See binds.lua.
    //
    // The suspend that used to happen instead is stopped upstream of this by a
    // systemd inhibitor (system/power-key-inhibit.sh); without that running,
    // logind still suspends the box and this shortcut never gets its moment.
    GlobalShortcut {
        name: "powermenu"
        description: "Open the power menu (power off / reboot)"
        onPressed: {
            console.log("[GlobalShortcut] powermenu triggered!")
            nav.openPowerMenu()
        }
    }

    // ---- Wallpaper: true background layer, behind every normal window ----
    //
    // Until now nothing rendered below WlrLayer.Top, so a translucent kitty
    // pane on the terminal workspaces had nothing behind it but the
    // compositor's clear colour — background_opacity just tinted the pane
    // darker, it never revealed the animated background through it. This
    // sits on WlrLayer.Background instead (the same layer hyprpaper uses),
    // so it renders underneath every normal window and Hyprland's per-window
    // blur can sample it, same as any rice that pairs a background-layer
    // wallpaper with a transparent+blurred terminal.
    //
    // Always mapped, all workspaces — cheap when it isn't the visible thing:
    // on the grid workspaces (Media/DJ/Gaming/PC) it sits behind that
    // workspace's own ContentGrid backdrop (Top layer) or a fullscreen app,
    // so it is never actually seen there. `running` is pinned to terminal
    // workspaces only for exactly that reason — animating it everywhere
    // would double the ambient-shader GPU cost checkpoint 19 spent a session
    // getting down to ~0.2-30%, for a layer nobody can see the rest of the
    // time.
    PanelWindow {
        id: wallpaperWindow

        anchors { top: true; left: true; right: true; bottom: true }
        implicitWidth: screen ? screen.width : 3840
        implicitHeight: screen ? screen.height : 2160

        color: "transparent"

        // Pure decoration — never swallows a click or a key.
        Region { id: wallpaperClickThrough }
        mask: wallpaperClickThrough

        WlrLayershell.layer: WlrLayer.Background
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        WlrLayershell.namespace: "nuc-tv-shell-wallpaper"

        // MUST ignore other surfaces' exclusive zones, not merely decline to
        // reserve one of its own. With a plain `exclusiveZone: 0` the
        // compositor still PUSHED this surface down by the bar's zone —
        // `hyprctl layers` showed it at `0 179 2560 1261` instead of
        // `0 0 2560 1440`, so the top 179px of the screen had no wallpaper
        // behind it on the terminal workspaces.
        //
        // That gap is what the bar's own Backdrop strip used to paper over,
        // and that strip is exactly where the visible seam came from: two
        // INDEPENDENT AnimatedBackground instances, each integrating its own
        // uTime, so the animated plate above the line was permanently out of
        // phase with the one below it. The join read as a tear across the
        // screen. One surface spanning the whole output cannot disagree with
        // itself, so the strip is gone and this is the only wallpaper now.
        exclusionMode: ExclusionMode.Ignore

        Backdrop {
            anchors.fill: parent
            source: (nav.config && nav.config.wallpaper) ? nav.config.wallpaper : ""
            nav: nav
            running: true
        }
    }

    // ---- Bar: always mapped, all workspaces ----
    PanelWindow {
        id: barWindow

        anchors {
            top: true
            left: true
            right: true
        }
        implicitWidth: screen ? screen.width : 3840
        // Single knob for the whole bar — SelectorBar derives bubble size,
        // icon size and spacing from this, so changing it here rescales the
        // whole bar in proportion.
        //
        // CLAUDE.md specs "~60-80px on 1080p" (= 120-160px at 4K), but 160 was
        // rendered on the actual TV and rejected: the spec figure predates the
        // content tiles, and at 160 the bubbles read undersized next to them.
        // 300-at-4K was the deliberate on-hardware choice that replaced it.
        //
        // The skin supersedes both. The bar is now a floating PILL inside this
        // surface rather than the surface itself, so the surface has to hold
        // the pill's top offset (84) plus its tallest state (276) plus air
        // beneath — see Theme.barSurfaceHeight.
        //
        // Still derived from screen height rather than a flat pixel count, for
        // the original reason: as a constant, 300px was 14% of a 4K screen but
        // would have been 21% at 1440p and 28% at 1080p, and the bar would have
        // swallowed the display.
        //
        // This height is FIXED across bar states on purpose. Only the pill
        // inside it animates. An exclusiveZone that changes size resizes every
        // tiled window by a frame, which is the bug class behind the Kodi black
        // screen — see SelectorBar.qml's header.
        implicitHeight: Theme.s(Theme.barSurfaceHeight)

        // ---- Getting out of the way while an app is running ----
        //
        // Apps were coming up at 3838x1858 — that is the screen MINUS this
        // bar's 300px exclusive zone. They weren't "failing to go fullscreen",
        // they were correctly tiling into the space the bar left them.
        //
        // Fullscreen was the wrong fix for that. It can't be set from a window
        // rule on this Hyprland build at all, and `hl.dsp.window.*` ignores its
        // target and acts on the focused window, so every attempt either did
        // nothing or fullscreened the user's terminal. Releasing the exclusive
        // zone gets the same result with none of that: the app simply tiles to
        // the full 3840x2160 on its own.
        //
        // The surface stays MAPPED on purpose even while hidden — system/
        // quickshell-watchdog.sh treats "quickshell alive but nuc-tv-shell-bar
        // absent" as breakage, so unmapping here would make it restart the
        // shell every 40s. Instead it goes transparent, empty and click-through.
        // Single source of truth: nav.state. The bar and the grid MUST key off
        // the same signal — an earlier attempt drove the bar off a window count
        // while the grid stayed on nav.state, and the two disagreed: the bar
        // correctly got out of the way while the grid kept its opaque backdrop
        // mapped straight over the app.
        //
        // NavigationController now promotes to "app_running" whenever a window
        // opens on the active workspace, so externally-launched apps reach this
        // state too.
        // Also step aside while a launch is in flight, so the app's window maps
        // straight into the full screen instead of tiling into a reduced area
        // and then visibly resizing once the zone is released.
        //
        // Terminal workspaces are the exception: the bar NEVER retracts there,
        // it only shrinks to its dimmed size (user's call, 2026-08-15 — "waybar
        // is always visible on those pages").
        //
        // This is not the old exception coming back. That one reserved the
        // FULL surface height, which is what put the pill over an empty black
        // band. What is reserved now is Theme.barDimmedBottom — the small
        // pill's bottom edge — so the panes sit directly under it and the
        // focused pill overlaps them slightly instead of pushing them around.
        readonly property bool steppedAside:
            (nav.state === "app_running" || nav.launching) && !nav.isTerminalWorkspace

        // Exclusive zone: reserve space below the bar for tiled workspaces (Terminals/PC),
        // but release it to 0 when an app is running or launching so fullscreen media apps
        // get the full screen without any reservation.
        // ---- Reserving space ----
        //
        // Nothing on the grid workspaces: there the bar is a floating pill over
        // a full-bleed backdrop, and reserving space is what would make it read
        // as a strip bolted to the top.
        //
        // On the terminal workspaces it reserves exactly the SMALL pill's
        // bottom edge. Three sizes were possible and only this one behaves:
        //   0                  -> the pill covers the top line of a terminal
        //   barSurfaceHeight   -> a permanent empty band above the panes
        //   barDimmedBottom    -> panes start just under the small pill, and
        //                         the focused pill overlaps them slightly
        //
        // Critically this value does NOT change as the pill animates between
        // its two sizes. An exclusive zone that changes size resizes every
        // tiled window by a frame, which is the bug class behind the Kodi black
        // screen — the pill grows over the terminals instead.
        //
        // ---- Reserved EARLY, released LATE. Both halves matter. ----
        //
        // Changing this re-tiles every window on the affected workspace, so the
        // only safe moment to do it is while those windows are not on screen.
        // Keying it to one workspace id cannot achieve that, because the two
        // edges need opposite timing — measured on hardware, polling
        // `hyprctl clients` every ~20ms across a switch:
        //
        //   Keyed to the SELECTED workspace (the original): the strip is
        //   released on the keypress, ~150ms before the compositor switches, so
        //   leaving a terminal workspace re-tiled the panes up to the top edge
        //   while they were still fully visible. That is the flash.
        //
        //   Keyed to the DISPLAYED workspace: the release is correctly hidden,
        //   but arriving is now the broken edge — the panes sat at y=21 for
        //   ~50ms AFTER the workspace became visible, before the strip came
        //   back and dropped them to y=226.
        //
        // So: reserve if EITHER page is a terminal one. Turning on follows the
        // SELECTED workspace, which is early — the incoming panes re-tile while
        // their workspace is still hidden. Turning off follows the DISPLAYED
        // one, which is late — the outgoing panes re-tile after theirs has
        // gone. Terminal-to-terminal never changes it at all.
        WlrLayershell.exclusiveZone:
            (nav.isTerminalWorkspace || nav.displayedIsTerminal)
                ? Theme.terminalReservePx() : 0

        // NEVER opaque. This surface used to paint a flat near-black band the
        // full width of the screen, which is precisely the "dark strip along
        // the top" the pill was supposed to float over — and because the band
        // was flat while the backdrop below it carried a gradient (and, at the
        // time, the halftone dither), the join read as a hard seam.
        //
        // With this transparent, the grid surface below is now full-height (it
        // no longer gets pushed down by an exclusive zone), so on grid
        // workspaces the dune backdrop, bloom and dither run continuously up to
        // the top edge and the pill genuinely floats on them.
        color: "transparent"

        // Empty region == click-through. Without this the invisible bar would
        // still swallow every pointer event across the top 300px of the app.
        Region { id: barClickThrough }
        mask: steppedAside ? barClickThrough : null

        // Overlay, NOT Top. Since the bar stopped reserving space, gridWindow
        // is anchored from y=0 too — and it is created after the bar, so on the
        // same layer it stacked on top and painted straight over it. The bar
        // vanished while `hyprctl layers` still reported it mapped, which is a
        // confusing way to fail. Overlay puts it unambiguously above the grid.
        // Safe over apps as well: when steppedAside it is transparent, empty
        // and click-through, so it paints nothing and swallows nothing.
        WlrLayershell.layer: WlrLayer.Overlay
        // Exclusive in selector/grid so bare arrow keys reach the shell without
        // a modifier (CLAUDE.md's core input rule). Released in app_running so
        // the app gets its keys — and released on demand via the "release"
        // global shortcut, so a stuck grab no longer means killing the shell.
        // `nav.launching` is in here for a REASON, and it is the fix for the
        // Kodi black screen that cost most of 2026-08-14.
        //
        // While the bar holds an exclusive keyboard grab, Hyprland will not
        // activate a newly-mapped window. Kodi asks for fullscreen on startup,
        // the request is never granted because it is not the active window, and
        // it is left rendering into a stale undersized surface — alive,
        // responsive over JSON-RPC, reporting "Home", drawing pure black.
        //
        // Releasing on `app_running` alone was too late: that only fires once
        // the window has already mapped and lost the race. Releasing on
        // `launching` drops the grab BEFORE the app starts, so the window can be
        // activated and its fullscreen request honoured.
        //
        // Proven by isolation: identical launch with the grab manually released
        // beforehand gave `Surface size changed: 2550x1397 -> 2560x1440` and
        // `fullscreen: 2`, where every run holding the grab stopped at
        // 2550x1397 and stayed black.
        //
        // ⚠ T-053: THE BAR NO LONGER HOLDS THE KEYBOARD GRAB. taskbarWindow
        // does, for every workspace — see the long note there. Do not give this
        // surface Exclusive again without reading it: two layer surfaces taking
        // turns with the grab does NOT work on Hyprland 0.56.2. Handing it from
        // the dock back to the bar left the bar Exclusive at the Wayland level
        // while every key was silently dropped, and re-asserting QML focus did
        // not recover it. One owner, always.
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        WlrLayershell.namespace: "nuc-tv-shell-bar"

        // ---- No wallpaper is DRAWN here (removed 2026-08-15) ----
        //
        // This surface used to draw its own Backdrop across the reserved zone,
        // and it was removed because two AnimatedBackground instances animated
        // on separate uTime accumulators: the strip drifted out of phase with
        // the main plate and the join read as a hard tear across the screen.
        // wallpaperWindow (Background layer, full output, ExclusionMode.Ignore)
        // covers that band properly now, so nothing needs to be painted here.
        //
        // Do NOT draw a visible wallpaper on this surface again.

        // ---- ...but there IS an invisible copy, purely to refract ----
        //
        // The selector bubbles are glass, and glass needs something behind it:
        // refraction of a uniform field is invisible. This surface sits ABOVE
        // the grid and the wallpaper, both of which are separate Wayland
        // surfaces, and a Qt Quick texture cannot be shared across
        // QQuickWindows — so the bubbles cannot sample what is actually behind
        // them. Without this plate they render as dark opaque discs sitting on
        // top of the background rather than lenses into it.
        //
        // The old drift argument does NOT apply any more: `nav.globalTime` is a
        // master clock (added in 072672d) and AnimatedBackground reads it in
        // preference to its own accumulator, so every instance is frame-locked
        // by construction. Two copies can no longer disagree.
        //
        // It is composed for the WHOLE screen and then cropped to this
        // surface's band, so the pixels line up exactly with the wallpaper
        // behind. It is never drawn — GlassBackdrop.hideSource takes it out of
        // the visible scene while still rendering it. `visible: false` would
        // not do: QML propagates visibility to children and would stop the
        // animation dead.
        // ---- Rendered at QUARTER SCALE, on purpose ----
        //
        // This plate is only ever seen through a Gaussian blur, so every pixel
        // above what the blur needs is wasted fill rate. That is not a
        // theoretical saving: composing this at full 3840-wide resolution cost
        // 9.5% of a core (21.8% -> 31.3%, measured), because AnimatedBackground
        // is a genuinely expensive per-pixel shader and this is a second copy
        // of it. The blur is the cheap part; the background is not.
        //
        // composeWidth/Height scale with it so the pattern is identical, just
        // smaller. srcRect in the glass shader is normalised, so the sampling
        // is resolution-independent and the bubbles cannot tell the difference.
        readonly property real glassPlateScale: 0.25

        Backdrop {
            id: barGlassPlate
            width: Math.max(1, Math.round(barWindow.width * barWindow.glassPlateScale))
            height: Math.max(1, Math.round(barWindow.height * barWindow.glassPlateScale))
            source: (nav.config && nav.config.wallpaper) ? nav.config.wallpaper : ""
            nav: nav
            running: true
            composeWidth: (barWindow.screen ? barWindow.screen.width : 3840)
                          * barWindow.glassPlateScale
            composeHeight: (barWindow.screen ? barWindow.screen.height : 2160)
                           * barWindow.glassPlateScale
            offsetX: 0
            offsetY: 0
        }

        GlassBackdrop {
            id: barGlass
            width: barGlassPlate.width
            height: barGlassPlate.height
            sourceItem: barGlassPlate
            hideSource: true
            active: nav.state !== "app_running"
            // Already quarter-scale, so no further downscale.
            downscale: 1
            blurRadius: 5
            // ~15fps. Seen only through the blur, so indistinguishable.
            refreshInterval: 66
        }

        SelectorBar {
            anchors.fill: parent
            nav: nav
            visible: true
            backdropSource: barGlass.output
        }

        NavKeyCatcher {
            id: barKeyCatcher
            nav: nav
            holdsGrab: barWindow.WlrLayershell.keyboardFocus === WlrKeyboardFocus.Exclusive
        }

        // Small debug readout — temporary. Do not delete without replacing the
        // diagnostic: combined with `grim`, this is how the state machine's
        // exact state gets read off the TV without adding any IPC.
        Text {
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.topMargin: 8
            anchors.rightMargin: 16
            // `grab:` and `rg:` are here for T-055 and are the whole point of
            // this readout right now. `grab:` is the live value of the
            // taskbar's keyboardFocus binding — whether the shell believes it
            // holds the keyboard — and `rg:` counts grab re-asserts. Between
            // them, a photo of a dead bar answers the question the ticket has
            // never been able to answer: did the shell ask for the keyboard
            // back and get refused (grab:Y, rg went up), or did it never ask
            // (rg unchanged)?
            text: "state:" + nav.state + " ws:" + nav.activeWorkspace
                  + " tile:" + nav.focusedTile
                  + "  grab:" + (taskbarWindow.WlrLayershell.keyboardFocus === WlrKeyboardFocus.Exclusive ? "Y" : "n")
                  + " rg:" + nav.regrabSeq
            color: Theme.boneDim
            font.family: Theme.fontMono
            font.pixelSize: 14
            opacity: barWindow.steppedAside ? 0.0 : 0.5
            visible: opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: 320 } }
        }
    }

    // ---- Notice overlay: floats BELOW the bar, reserves no screen space ----
    //
    // T-051's VPN exception toast used to live inside barWindow, but the user
    // asked for it below the bar instead — and barWindow's height is FIXED
    // across states ON PURPOSE (see its own header): a changing exclusive
    // zone resizes every tiled window by a frame, which is the exact bug
    // class behind the Kodi black-screen incident. So this is a SEPARATE
    // surface, `exclusiveZone: 0`, mirroring taskbarWindow below — it draws
    // on top wherever it sits and nothing tiles around it or shifts because
    // of it. Always click-through (unlike the taskbar, this never wants
    // input) and always mapped, same "never unmap, go transparent instead"
    // rule as every other surface here — it has to survive app_running,
    // which is the one state the VPN exception actually fires in.
    PanelWindow {
        id: noticeWindow

        visible: true
        anchors { top: true; left: true; right: true }
        implicitWidth: screen ? screen.width : 3840
        // Bar's real height plus room for the pill and a margin below it —
        // NOT Theme.barSurfaceHeight itself, which stays untouched so
        // contentTopPx() and every consumer of it are unaffected.
        //
        // Raised from sf(240) on 2026-08-20: the notice WRAPS now and sizes to
        // its text, so a three-line message is roughly sf(420) tall on its own.
        // At the old height it was silently CLIPPED at the window edge — this
        // surface has exclusiveZone 0 and is click-through, so making it taller
        // costs nothing but a slightly larger blur plate, and nothing tiles
        // around it or shifts because of it.
        implicitHeight: Theme.s(Theme.barSurfaceHeight) + Theme.sf(560)

        color: "transparent"

        Region { id: noticeClickThrough }
        mask: noticeClickThrough

        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        WlrLayershell.namespace: "nuc-tv-shell-notice"
        WlrLayershell.exclusiveZone: 0

        // ---- No blurred plate here any more (T-060) ----
        //
        // This window used to carry its own quarter-scale Backdrop +
        // GlassBackdrop so the toast had something to refract. It was the
        // wrong picture: a client's copy of the WALLPAPER, while this surface
        // is deliberately mapped over running apps. The toast wears hyprglass
        // now (`nuc-tv-shell-notice` in hyprland/config/hyprglass.lua), which
        // refracts what is really behind it, so the plate had nothing left to
        // feed and was a full-surface blur running at 15fps on an Iris 640 for
        // no picture at all. Note its `active:` was already
        // `nav.state !== "app_running"` — it froze in exactly the state this
        // surface exists for.
        // ONE toast, not one per source. Renamed from `vpnNotice` under T-057
        // when bluetooth became the second caller: the ticket asked for the
        // bluetooth notice to speak the same language as the VPN one, and the
        // surest way to do that is for it to be the same object. A second
        // Notice here would also be able to overlap the first.
        // Top-right CORNER, over everything including the selector bar — the
        // user's call, 2026-08-20. `Theme.sf(140)` is the clock/VPN block's own
        // right margin in ContentGrid, matched so the toast lands in the same
        // right-hand column rather than near it.
        //
        // Drawing over the bar needs nothing extra: this window is already on
        // WlrLayer.Overlay, above every surface the shell owns. It used to be
        // pushed down past `barSurfaceHeight` to avoid the pill; that gap is
        // what is being given up here, deliberately.
        Notice {
            id: shellNotice
            anchors.right: parent.right
            anchors.rightMargin: Theme.sf(140)
            y: Theme.sf(40)
            rootWidth: noticeWindow.width
            rootHeight: noticeWindow.height
        }

        Connections {
            target: nav
            function onVpnNotice(text) { shellNotice.show(text) }
        }

        Connections {
            target: btNotifier
            function onNotice(text) { shellNotice.show(text) }
        }
    }

    // ---- Grid: only mapped for grid-type workspaces (Media/DJ/Gaming/PC) ----
    PanelWindow {
        id: gridWindow

        // NEVER unmap this surface. It stays mapped and goes transparent +
        // click-through instead, exactly like the bar.
        //
        // Unmapping it was breaking Kodi. Proven by isolation:
        //   Kodi alone (no shell)        -> recovers to full size, fullscreen 2, renders
        //   Kodi started, THEN shell     -> stays fullscreen 2, renders fine
        //   Kodi started WITH shell up   -> stuck at (screen-10 x screen-43), black
        // So the shell only breaks Kodi during Kodi's own startup, and what
        // happens there is this surface unmapping the instant the window opens
        // and the state flips to app_running — right while Kodi is negotiating
        // its fullscreen transition. That negotiation fails and Kodi is left
        // rendering into a stale surface: alive, responsive over JSON-RPC,
        // reporting "Home", drawing nothing.
        //
        // A permanently-mapped transparent surface removes the churn entirely.
        // It costs nothing: with no colour, no content and an empty mask it
        // paints nothing and swallows no input.
        // The surface stays mapped on every workspace (see the Kodi note above);
        // what changes is whether it draws anything.
        visible: true

        // The backdrop is a wallpaper for an EMPTY screen, never something to
        // paint over real windows.
        //
        //   app_running          -> an app owns the screen
        //   terminal workspace   -> the panes are the content; covering them
        //                           meant "the terminals aren't visible until
        //                           we arrow down", which is exactly wrong
        //   any windows present  -> same reasoning on ws6: pressing Home over a
        //                           running app should show you the app with the
        //                           bar over it, not hide it behind wallpaper
        //
        // On ws1-4 nothing changes: while you are browsing them there are no
        // windows, so the backdrop draws as before.
        // ...EXCEPT while the launcher is up with nothing else running. Rofi is
        // a layer surface with a translucent panel, so with the backdrop hidden
        // it floated on bare compositor near-black. It is a menu over the
        // desktop, not an app that owns the screen.
        // ---- ...and one more exception: the window reveal (T-025) ----
        //
        // `nav.revealingWindow` is the phase between the app's window mapping
        // and the droplet having finished opening over it. Through it, this
        // surface must keep drawing: the reveal works by leaving the backdrop
        // painted across the whole screen and punching a growing hole in it,
        // so the instant this goes false there is nothing left to cut a hole
        // in and the app appears as the hard cut this ticket removed.
        //
        // The phase is bounded by an unconditional timer in
        // NavigationController — nothing may leave the grid covering a running
        // app because a rect fetch failed.
        readonly property bool contentHidden:
            nav.revealingWindow
                ? false
                : ((nav.launcherRunning && nav.activeWorkspaceWindowCount === 0)
                    ? false
                    : (nav.state === "app_running"
                       || (nav.activeWorkspaceWindowCount > 0 && nav.state === "app_running")))

        Region { id: gridClickThrough }
        // Click-through during the reveal too. `contentHidden` is false there
        // on purpose (above), but the surface is only painting a transition
        // over an app that already owns the screen — it must not start
        // swallowing pointer events for those few hundred milliseconds.
        mask: (nav.isTerminalWorkspace || contentHidden || nav.revealingWindow)
              ? gridClickThrough : null

        anchors {
            top: true
            left: true
            right: true
            bottom: true
        }

        implicitWidth: screen ? screen.width : 3840
        implicitHeight: screen ? screen.height : 2160

        color: "transparent"




        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        WlrLayershell.namespace: "nuc-tv-shell-grid"

        // Must be explicit. This surface is anchored on all four edges, and
        // without this it takes a default exclusive zone and reserves screen
        // space while mapped. Apps starting during selector/grid state then
        // size themselves to the reduced area — Kodi's Wayland surface went
        // 3840x2160 -> 3830x2117 (and 2560x1440 -> 2550x1397 at 1440p: the
        // same constant 10px/43px loss at any resolution) and NEVER recovered
        // when the grid unmapped, leaving it alive, responsive over JSON-RPC,
        // reporting "Home" — and drawing black.
        // taskbarWindow already sets this; gridWindow was the one that didn't.
        //
        // ExclusionMode.Ignore covers it: it maps to a layer-shell exclusive
        // zone of -1, which reserves nothing (what the Kodi fix needs) AND
        // ignores every other surface's zone. Do NOT also set `exclusiveZone`
        // here — writing that property switches the mode back to Normal, which
        // is exactly how this surface ended up respecting the bar's zone again.
        //
        // ...and it must IGNORE the bar's zone, for the same reason
        // wallpaperWindow does (see its comment). Declining to reserve space is
        // not the same as declining to be pushed: with a plain exclusiveZone of
        // 0 the compositor still moved this surface down by the bar's zone on
        // the terminal workspaces — `hyprctl layers` showed the grid at
        // `0 179 2560 1261` instead of `0 0 2560 1440`.
        //
        // That offset broke two things at once, and both were visible on the TV:
        //
        //   1. The backdrop composed itself for 2560x1261 while the wallpaper
        //      layer behind it composed for 2560x1440, so the animated pattern
        //      was at a different scale AND 179px out of place. Switching into
        //      a terminal workspace made that copy briefly visible on top of
        //      the real one, and the join read as a tear across the screen just
        //      under the bar — the "top bar distortion".
        //   2. Every coordinate inside ContentGrid was silently 179px out
        //      relative to the actual screen, which is why TerminalWorkspace's
        //      pane overlay never lined up with the real kitty panes.
        //
        // On the grid workspaces the bar reserves nothing, so this changes
        // nothing there.
        exclusionMode: ExclusionMode.Ignore

        // Offset below the bar when it's visible. The grid surface spans the
        // whole screen (the bar reserves no space any more), so without this
        // the content centres in the full height and the top row of tiles is
        // clipped behind the bar.
        // Fill the whole surface. Do NOT offset by the bar height here.
        //
        // The bar reserves its own space via exclusiveZone, so the compositor
        // already places this surface below it — `hyprctl layers` shows the
        // grid at `0 200 2560 1240`, not `0 0 2560 1440`. Offsetting again
        // inside it double-counted the bar: tiles sat low instead of centred,
        // and the 200px strip left at the top of the surface was transparent,
        // showing the Hyprland desktop background through it as a band that
        // didn't match the wallpaper.
        ContentGrid {
            nav: nav
            anchors.fill: parent
            // Hidden rather than unmapped — the surface stays, only its
            // contents go. See gridWindow's comment for why that distinction
            // matters to Kodi.
            visible: !gridWindow.contentHidden
        }

        // Launch overlay — covers the grid from the moment Enter is pressed
        // until the app's window actually maps. Without it the user pressed
        // Enter and got bare Hyprland desktop for as long as the app took to
        // start (15-20s for Chromium).
        LaunchRipple {
            anchors.fill: parent

            // Held past `launching` on purpose (T-025 follow-up).
            //
            // `launching` clears the instant the window MAPS, but the droplet
            // cannot start until the window's geometry has been fetched — about
            // 90ms later, measured. Binding this to `launching` alone left that
            // gap showing a bare, motionless backdrop between the ripple
            // stopping and the reveal starting: a small dead beat at exactly
            // the moment the user is waiting for something to happen.
            //
            // `revealingWindow && !windowRevealed` is precisely that window —
            // the reveal phase is up but its droplet has not begun — so the
            // ripple carries the wait right up to the frame the hole opens, and
            // goes the instant it does. It must not outlive that: from
            // `windowRevealed` on there is a real window coming through the
            // hole and the ripple would be drawing over it.
            visible: nav.launching || (nav.revealingWindow && !nav.windowRevealed)
            appName: nav.launchingLabel
        }


    }

    // ---- Taskbar: Workspace 6 (PC/Apps) ----
    // Overlay layer (above Top, where bar/grid live) so it always paints on
    // top of windows and remains fully interactive.
    // Mouse-only — never takes keyboard focus.
    PanelWindow {
        id: taskbarWindow

        // NEVER unmap this surface — it goes transparent and click-through
        // instead, exactly like the bar and the grid.
        //
        // It used to be `visible: nav.isPCWorkspace`, which created and
        // destroyed a Wayland layer surface every single time the user stepped
        // onto or off the PC workspace. Each of those is a full round trip with
        // the compositor — surface create, configure, layer re-arrange, and the
        // same again in reverse — and it happens during the page transition, so
        // it lands as a hitch on the way in AND on the way out. The user
        // reported the PC workspace as "a bottleneck for lag between spaces",
        // and it is the only workspace that maps a surface on arrival.
        //
        // This is the same lesson gridWindow already carries, for the same
        // reason: a permanently-mapped transparent surface costs nothing, and
        // surface churn is expensive and lands at the worst possible moment.
        visible: true

        anchors {
            bottom: true
            left: true
            right: true
        }
        // Derived from the dock, never a fixed number. This surface clips its
        // contents, so a hardcoded height silently guillotines the top of the
        // dock the moment the dock is scaled up — which is exactly what a 96px
        // constant did when the pills grew for TV distance.
        implicitHeight: taskbar.implicitHeight

        color: "transparent"

        // Off the PC workspace this must swallow nothing across the bottom of
        // whatever app is running; on it, it must take pointer input.
        //
        // ⚠ T-053: do NOT write this as `mask: cond ? null : someRegion`.
        // Quickshell applies a mask's input region when the surface is created
        // and when the mask is set to a Region — but assigning `null` later
        // does NOT clear a region that is already applied. The shell starts on
        // the Media page, so the empty region was applied at creation and stuck
        // there for the surface's whole life: the dock had never received a
        // single pointer event, which is why clicking a pill, minimise or close
        // all did nothing. Verified by forcing `mask: null` and watching the
        // hover highlight and PointingHandCursor appear for the first time.
        //
        // So keep ONE Region for the surface's lifetime and resize it instead.
        // Zero-sized == empty == click-through.
        // ---- T-068: the region is the PLATE, not the strip ----
        //
        // This used to be the whole surface — full screen width, the whole
        // ~187px band — while the thing anyone can actually click is the dock
        // plate floating in the middle of it. Everything to the left and right
        // of the plate, and the bands above and below it, was transparent,
        // hit-testable, and owned by the shell. Any app UI in that strip was
        // simply unreachable, which is the user's report: "I can't click on
        // apps where the UI is same height as app dock."
        //
        // Sized from PCTaskbar's exported plate geometry, so it follows the
        // dock as it animates wider and narrower with the app pills.
        //
        // **Kept live in `app_running` too**, deliberately — the ticket left
        // that open. The dock's minimise and close buttons are how the user
        // manages a RUNNING app; a region that empties when an app opens would
        // take away the only reason those buttons exist. Plate-sized means it
        // costs the app nothing but the plate itself.
        Region {
            id: taskbarInputRegion
            x:      nav.isPCWorkspace ? Math.round(taskbar.plateX) : 0
            y:      nav.isPCWorkspace ? Math.round(taskbar.plateY) : 0
            width:  nav.isPCWorkspace ? Math.round(taskbar.plateWidth)  : 0
            height: nav.isPCWorkspace ? Math.round(taskbar.plateHeight) : 0
        }
        mask: taskbarInputRegion

        WlrLayershell.layer: WlrLayer.Overlay
        // ---- This surface owns the keyboard grab for the whole shell (T-053) ----
        //
        // It used to live on barWindow. It is here because an exclusive layer
        // surface on Hyprland 0.56.2 captures POINTER input as well as
        // keyboard, and no other layer surface gets mouse events while it is
        // held. With the bar holding it, the PC dock was mouse-dead in exactly
        // the state it exists for: press Home, see the dock, click a pill,
        // nothing happens.
        //
        // Moving it here rather than swapping it per workspace is deliberate.
        // The per-workspace swap was built and measured first, and it does NOT
        // work: walking off the PC workspace handed the grab back to the bar,
        // the bar reported Exclusive, and every real key was dropped from there
        // on. Re-asserting QML activeFocus on the handover did not recover it,
        // so the failure is in the compositor's layer-focus handling, not in
        // QML. ONE surface owns the grab, always.
        //
        // Nothing is lost by it living on a 187px strip: the grab is not about
        // geometry, and keys go to `nav.handleKeyEvent` either way. The only
        // visible consequence is that the pointer is captured here rather than
        // by the bar in selector state — and in selector state nothing outside
        // the dock was ever clickable anyway, because the bar was capturing it.
        //
        // The release conditions are UNCHANGED from the bar's. `launching` in
        // particular must keep dropping the grab BEFORE the app starts — that
        // is the Kodi black-screen fix, and it is load-bearing.
        // T-084: the power menu is checked FIRST and wins over every release
        // condition below it. The menu can be opened over a running app, and in
        // `app_running` this surface has deliberately dropped the grab — so
        // without this there is nobody to catch Escape or Enter and the menu
        // would be a picture you cannot dismiss. The grab is still owned by
        // exactly ONE surface (hard rule 4): the power menu's own surface never
        // takes it, it stays keyboardFocus None and is painted-only.
        //
        // `launching` is still honoured whenever the menu is closed, so the
        // Kodi black-screen fix is untouched — nothing opens the power menu on
        // the launch path.
        WlrLayershell.keyboardFocus:
            nav.powerMenuOpen
                ? WlrKeyboardFocus.Exclusive
                : (nav.state === "app_running" || nav.keyboardReleased || nav.launching)
                    ? WlrKeyboardFocus.None
                    : WlrKeyboardFocus.Exclusive
        WlrLayershell.namespace: "nuc-tv-shell-taskbar"
        WlrLayershell.exclusiveZone: 0

        // Keys land here rather than on the bar while the dock holds the grab.
        // Same component, same nav — nothing branches on which surface caught it.
        NavKeyCatcher {
            nav: nav
            holdsGrab: taskbarWindow.WlrLayershell.keyboardFocus === WlrKeyboardFocus.Exclusive
        }

        PCTaskbar {
            id: taskbar
            anchors.fill: parent
            nav: nav
            // The surface stays; only its contents go. Nothing is painted and
            // no binding inside it re-evaluates while it is hidden.
            visible: nav.isPCWorkspace
        }
    }

    // ---- Volume OSD: vertical pill at the left edge, over any window ----
    //
    // A permanently-mapped, fully click-through Overlay surface. Thin enough
    // that it never covers useful content; tall enough to hold the pill at any
    // vertical position. `exclusiveZone: 0` so nothing tiles around it.
    // Always visible: same "never unmap, go transparent instead" rule as every
    // other surface here — the OSD must appear over apps and media players too,
    // which is exactly the app_running state where surfaces get unmapped.
    //
    // Its glass comes from hyprglass at the compositor, keyed on the namespace
    // below — not from a QML shader over a copy of the wallpaper. See T-060.
    PanelWindow {
        id: volumePopupWindow

        visible: true
        anchors { top: true; left: true; bottom: true }
        // Wide enough to contain the pill plus its left margin (52 + 150 + gutter).
        implicitWidth: Theme.sf(260)

        color: "transparent"

        Region { id: volumeClickThrough }
        mask: volumeClickThrough

        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        WlrLayershell.namespace: "nuc-tv-shell-volume"
        WlrLayershell.exclusiveZone: 0

        // No blurred plate here either (T-060) — the OSD wears hyprglass
        // (`nuc-tv-shell-volume`), for the same reason the notice does. This
        // one was the worse of the two: its `active: true` meant a permanent
        // full-height blur of a wallpaper the OSD is almost never actually
        // sitting on, since the whole point of the surface is to appear over
        // a media player.
        VolumePopup {
            id: volumePopup
            rootWidth:  volumePopupWindow.width
            rootHeight: volumePopupWindow.height
        }
    }

    // ---- Power menu: full-screen overlay, over anything and everything ----
    //
    // Permanently mapped and permanently click-through, like the notice and the
    // volume OSD — "never unmap a layer surface to hide it" (CLAUDE.md). Only
    // the painting inside it comes and goes.
    //
    // `WlrLayer.Overlay` puts it above every other surface this shell owns and
    // above every normal window, which is the whole point: it has to be
    // readable over a fullscreen Kodi or a game.
    //
    // `exclusionMode: Ignore` for the same reason gridWindow needs it — the
    // bar reserves an exclusive zone, and without this the surface would be
    // pushed down by it and the "centred" card would sit low by the bar's
    // height. Its glass is hyprglass's, keyed on the namespace below.
    //
    // ⚠ And that is why there is NO `WlrLayershell.exclusiveZone: 0` here,
    // unlike the notice and volume surfaces. STATE.md records it against
    // gridWindow: writing `exclusiveZone` AT ALL switches the mode back to
    // Normal and the offset comes straight back. This surface was first
    // written with both, and `hyprctl layers` duly reported it at
    // `0 173 1920 907` — pushed down by the bar's 173px zone — rather than
    // the full 1920x1080. The two properties are alternatives, not partners.
    //
    // keyboardFocus stays None: keys reach the menu through taskbarWindow's
    // grab and NavKeyCatcher, never through a second grabbing surface (T-053).
    PanelWindow {
        id: powerMenuWindow

        visible: true
        anchors { top: true; left: true; right: true; bottom: true }

        color: "transparent"

        Region { id: powerClickThrough }
        mask: powerClickThrough

        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        WlrLayershell.namespace: "nuc-tv-shell-power"
        exclusionMode: ExclusionMode.Ignore

        PowerMenu {
            id: powerMenu
            nav: nav
        }
    }

    Component.onCompleted: {
        console.log("nuc-tv-shell: quickshell up (bar + grid surfaces), gridWindow:", gridWindow.width, "x", gridWindow.height)
    }

}


