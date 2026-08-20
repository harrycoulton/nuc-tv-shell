// TerminalWorkspace.qml — the terminal panes materialising through liquid glass.
//
// ---- Why the previous version could not work ----
//
// It drew an expanding gradient box on TOP of each pane and faded it out. Two
// things were wrong with that, and the second is the interesting one:
//
//   1. It was in the wrong place. It added the bar's reserved zone to
//      coordinates that were already inside a surface the compositor had
//      pushed down by that same zone, and it ran Hyprland's gap values through
//      Theme.sf() — but Hyprland's gaps are raw output pixels and know nothing
//      about the skin's authored-at-4K scale. Net error: 171px.
//   2. Even in the right place it would only ever have been a box fading off
//      over terminals that were ALREADY fully drawn. Nothing was revealed,
//      because a thing drawn on top of finished content cannot reveal it.
//
// ---- What it does now ----
//
// The panes are real Hyprland windows on a layer BELOW this surface, so they
// cannot be animated from here — but they can be COVERED. ContentGrid's
// backdrop (the same wallpaper, pixel-aligned with the background layer) is
// painted over the whole screen during a page transition, and this component
// supplies the mask that punches expanding droplet-shaped holes in it.
//
// So the terminal is uncovered from the middle of each pane outward: the hole
// starts as a small circle and grows into the pane's own rounded rectangle,
// with a liquid rim riding its edge. It is the same materialise as the app
// bubbles — geometry expanding under a static glass material — just applied to
// the hole instead of to the element.
//
// It runs in both directions off `revealed`, so leaving a terminal workspace
// closes the droplets over the panes before the page swaps.
//
// ---- Where the mechanism actually lives now (2026-08-16, T-025) ----
//
// All of the above is `components/WindowReveal.qml`. It was generalised out of
// here when app windows needed exactly the same treatment, and this file kept
// the one thing that is genuinely terminal-specific: working out where the
// panes ARE. Do not re-inline the droplet code — two copies of it is how the
// mask and the rim drifted apart in the first version.

import QtQuick
import "root:/"
import "../components"

Item {
    id: root

    property var nav: null
    property var backdropSource: null

    // The workspace being DRAWN, which lags the selected one for the length of
    // the exit animation. Reading nav.activeWorkspace here would swap the pane
    // geometry mid-exit — see ContentGrid's note on displayedWorkspace.
    property int workspaceId: nav ? nav.activeWorkspace : 5
    property bool revealed: nav ? nav.pageRevealed : true

    // The mask ContentGrid punches its backdrop with. White = covered,
    // transparent = revealed, and ContentGrid inverts it.
    property alias holeMask: paneReveal.holeMask

    // ---- Pane geometry ----
    //
    // Live from Hyprland via nav (see NavigationController.terminalPaneRects).
    //
    // ⚠ The comment here used to say the fallback below "is only reached on the
    // first visit to a terminal workspace after a shell start". That was wrong,
    // and it hid T-052: instrumenting this binding showed FALLBACK on EVERY
    // arrival, one tick before LIVE lands. The fallback's geometry does not
    // match the real panes either — measured on ws5, it produced
    // x21 y165 w719 h661 against a real x21 y265 w1246 h564, because it mixes
    // this item's coordinate space with raw-output-pixel gaps. So every switch
    // into a terminal workspace cut its holes in the wrong places for a frame
    // and then snapped. That is the tear the user reported.
    //
    // Hyprland's gaps and rounding, in RAW OUTPUT PIXELS — see Theme. Never
    // put these through sf(); Hyprland knows nothing about the skin's scale.
    readonly property int hyprGapOuter: Theme.hyprGapOuter
    readonly property int hyprGapInner: Theme.hyprGapInner
    readonly property int hyprRounding: Theme.hyprRounding

    // What the bar reserves on these workspaces. The same expression shell.qml
    // derives its exclusiveZone from, so the two cannot drift.
    readonly property real reservedTop: Theme.terminalReservePx()

    // How many panes are actually there. This comes from nav.openApps, which is
    // a live binding over Hyprland's toplevel model — no shell-out, correct on
    // the frame the workspace changes — so even the fallback knows the
    // difference between ws5's three panes and ws7's one. It is only the
    // GEOMETRY that model cannot be trusted for.
    readonly property int paneCount: {
        if (!nav) return 3
        return nav.activeWorkspace === workspaceId ? Math.max(1, nav.openApps.length) : 3
    }

    readonly property var fallbackRects: {
        const x0 = hyprGapOuter
        const y0 = reservedTop + hyprGapOuter
        const w = width - 2 * hyprGapOuter
        const h = height - y0 - hyprGapOuter
        if (w <= 0 || h <= 0) return []

        const halfW = (w - hyprGapInner) / 2
        const halfH = (h - hyprGapInner) / 2

        // One window fills the area — that is ws7, the dev scratch.
        if (paneCount <= 1) return [{ x: x0, y: y0, w: w, h: h }]
        if (paneCount === 2) return [
            { x: x0,                        y: y0, w: halfW, h: h },
            { x: x0 + halfW + hyprGapInner, y: y0, w: halfW, h: h }
        ]
        // The 3-pane layout terminal-layout.sh builds: one full-height pane on
        // the left, two stacked on the right. Anything beyond three falls back
        // to this too — dwindle would split further, but by then the live rects
        // have almost certainly arrived.
        return [
            { x: x0,                          y: y0,                          w: halfW, h: h },
            { x: x0 + halfW + hyprGapInner,   y: y0,                          w: halfW, h: halfH },
            { x: x0 + halfW + hyprGapInner,   y: y0 + halfH + hyprGapInner,   w: halfW, h: halfH }
        ]
    }

    // hyprctl rects are PHYSICAL pixels and this scene is LOGICAL — see
    // NavigationController.toLogicalRects, which owns the conversion and
    // explains why (T-052).
    readonly property var liveRects: nav ? nav.toLogicalRects(nav.terminalPaneRects(workspaceId)) : []
    readonly property bool haveLive: !!(liveRects && liveRects.length > 0)

    // Predicting pane geometry is the mistake. terminal-layout.sh already
    // learned this the hard way and now ASSERTS its shape instead of guessing
    // it; the same applies here. So we do not lead with a guess — we hold the
    // cover fully closed until the real rects arrive, which is one tick, and
    // the reveal then runs against geometry that is actually true.
    //
    // The watchdog is the fail-OPEN: if the rects never arrive at all (the
    // shell-out died, say), uncovering late with a guessed shape still beats
    // leaving the user's terminals hidden behind an opaque cover forever.
    // Prediction is the last resort here, not the first frame.
    property bool gaveUpWaiting: false
    onHaveLiveChanged: if (haveLive) gaveUpWaiting = false

    Timer {
        id: liveRectWatchdog
        interval: 800
        running: root.visible && !root.haveLive
        onTriggered: root.gaveUpWaiting = true
    }

    readonly property var paneRects: {
        if (haveLive) return liveRects
        if (gaveUpWaiting) return fallbackRects
        return []
    }

    // ---- The droplets ----
    //
    // Everything about how a hole is cut, grown and rimmed lives in
    // WindowReveal. No seed is given, so each pane materialises in place from
    // its own centre outward — which is what a page arrival should look like.
    // (An app window seeds at the tile that launched it instead; same
    // component, different seed. See ContentGrid.)
    WindowReveal {
        id: paneReveal
        anchors.fill: parent
        rects: root.paneRects
        // Nothing to reveal until we know where the panes are. With no rects
        // the mask is empty and ContentGrid's inverse keeps the cover whole,
        // which is exactly the state this should sit in while it waits.
        revealed: root.revealed && (root.haveLive || root.gaveUpWaiting)
        // Hyprland's rounding is a PHYSICAL pixel count too — same conversion.
        rounding: root.hyprRounding * (nav ? nav.physToLogical : 1)
        // Faster in than a grid page, and only in. See Theme.revealInTerminal
        // for why this one page differs and what the ceiling on it is.
        inDuration: Theme.revealInTerminal
    }
}
