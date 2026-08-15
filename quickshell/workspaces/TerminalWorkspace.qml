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
    property alias holeMask: maskLayer

    // ---- Pane geometry ----
    //
    // Live from Hyprland via nav (see NavigationController.terminalPaneRects).
    // The fallback below is only reached on the first visit to a terminal
    // workspace after a shell start, before the window list has been fetched
    // once.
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

    readonly property var paneRects: {
        const live = nav ? nav.terminalPaneRects(workspaceId) : []
        return (live && live.length > 0) ? live : fallbackRects
    }

    // ---- The mask ----
    //
    // Never drawn directly — ContentGrid uses it as an inverted mask source, so
    // every white pixel here is a pixel of backdrop that gets removed and a
    // pixel of terminal that shows through.
    Item {
        id: maskLayer
        anchors.fill: parent
        visible: false
        layer.enabled: true

        Repeater {
            model: root.paneRects

            delegate: Item {
                required property int index
                required property var modelData

                GlassReveal {
                    id: reveal
                    revealed: root.revealed
                    index: parent.index
                    stagger: Theme.revealStagger
                    inDuration: Theme.revealIn
                    outStagger: Theme.revealOutStagger
                    outDuration: Theme.revealOut
                }

                // Same droplet curve the tiles and the bubbles use, so the
                // whole shell expands at one rate.
                readonly property real f: 0.12 + 0.88 * Math.pow(reveal.progress, 0.75)
                readonly property real dw: Math.max(2, modelData.w * f)
                readonly property real dh: Math.max(2, modelData.h * f)

                // Starts as a circle, ends as the window's own rounded
                // rectangle. That end state matters: any mismatch leaves a
                // sliver of backdrop over the pane's corners at rest.
                readonly property real dr:
                    root.hyprRounding
                    + (Math.min(dw, dh) / 2 - root.hyprRounding) * (1.0 - reveal.progress)

                // Exposed so the rim layer can ride the same numbers rather
                // than recomputing them and drifting.
                readonly property real dx: modelData.x + (modelData.w - dw) / 2
                readonly property real dy: modelData.y + (modelData.h - dh) / 2

                Rectangle {
                    x: parent.dx
                    y: parent.dy
                    width: parent.dw
                    height: parent.dh
                    radius: parent.dr
                    color: "white"
                    // Gone entirely at p=0 so a fully-covered page has no
                    // stray 2px dot in the middle of each pane.
                    opacity: reveal.progress > 0.001 ? 1.0 : 0.0
                }
            }
        }
    }

    // ---- The rim ----
    //
    // Drawn normally, over the masked backdrop, so it reads as the meniscus at
    // the edge of the hole. Two rings: a bright inner hairline and a wider,
    // softer khaki bloom just outside it.
    //
    // It fades out as the droplet completes — at rest there is no ring around
    // a terminal pane, only the pane.
    Repeater {
        model: root.paneRects

        delegate: Item {
            required property int index
            required property var modelData

            GlassReveal {
                id: rimReveal
                revealed: root.revealed
                index: parent.index
                stagger: Theme.revealStagger
                inDuration: Theme.revealIn
                outStagger: Theme.revealOutStagger
                outDuration: Theme.revealOut
            }

            readonly property real p: rimReveal.progress
            readonly property real f: 0.12 + 0.88 * Math.pow(p, 0.75)
            readonly property real dw: Math.max(2, modelData.w * f)
            readonly property real dh: Math.max(2, modelData.h * f)
            readonly property real dr:
                root.hyprRounding + (Math.min(dw, dh) / 2 - root.hyprRounding) * (1.0 - p)
            readonly property real dx: modelData.x + (modelData.w - dw) / 2
            readonly property real dy: modelData.y + (modelData.h - dh) / 2

            // Present through the middle of the sweep and gone at both ends:
            // nothing to see before the droplet exists, and nothing left
            // ringing the pane once it has arrived.
            readonly property real rimAlpha: Math.sin(Math.PI * Math.min(1, Math.max(0, p)))

            // Soft outer bloom.
            Rectangle {
                x: parent.dx - Theme.sf(10)
                y: parent.dy - Theme.sf(10)
                width: parent.dw + Theme.sf(20)
                height: parent.dh + Theme.sf(20)
                radius: parent.dr + Theme.sf(10)
                color: "transparent"
                border.width: Math.max(1, Theme.sf(10))
                border.color: Qt.rgba(0.741, 0.718, 0.420, 0.20 * parent.rimAlpha)
            }

            // Bright meniscus.
            Rectangle {
                x: parent.dx
                y: parent.dy
                width: parent.dw
                height: parent.dh
                radius: parent.dr
                color: "transparent"
                border.width: Math.max(1, Theme.sf(3))
                border.color: Qt.rgba(0.88, 0.84, 0.48, 0.85 * parent.rimAlpha)
            }
        }
    }
}
