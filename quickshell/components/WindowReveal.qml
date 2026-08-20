// WindowReveal.qml — uncovering windows we do not own, on the droplet curve.
//
// Extracted from TerminalWorkspace on 2026-08-16 (T-025). It was already the
// right mechanism; it was just welded to the terminal panes.
//
// ---- The mechanism ----
//
// A Hyprland window lives on a layer BELOW our grid surface, so we cannot
// scale it, fade it or mask it. But we sit on top of it, so we can COVER it
// and animate the cover. ContentGrid's backdrop is the same wallpaper as the
// background layer, composed for the same full-output rect, so painting it
// across the screen hides the window completely and is indistinguishable from
// what is behind it. This component supplies a mask of one growing rounded
// rect per window, which ContentGrid applies INVERTED — so each rect is a hole
// the window shows through — plus a liquid rim riding the hole's edge.
//
// It is a reveal, not an overdraw. That distinction is the whole point: a
// separate overlay grown on top of the window can be misaligned with it (and
// was, by 171px), whereas a hole cannot be misaligned with the thing it is a
// hole in.
//
// ---- The seed ----
//
// `seedX`/`seedY` are where the droplet STARTS, in surface-local pixels. The
// hole grows from there and travels to the rect's own centre as it opens, so
// an app appears to grow out of the tile that was pressed. Leave them negative
// and the droplet seeds at the rect's centre, which is what the terminal panes
// want — each pane materialises in place, from the middle outward.
//
// ---- Two things this depends on, both of which have gone wrong once ----
//
//   - The cover must be pixel-aligned with what is behind it. Our surface was
//     once pushed down 179px by the bar's exclusive zone while still composing
//     its background for the full screen, which read as a tear under the bar.
//     Fixed by `exclusionMode: ExclusionMode.Ignore` on gridWindow — do not add
//     an `exclusiveZone` back to that window.
//   - The hole's end state must EXACTLY equal the window's geometry, rounding
//     included. Hyprland's rounding is in raw output pixels and knows nothing
//     about Theme.s(), so never put it through sf(). Any mismatch leaves a
//     sliver of backdrop over the window's corners at rest.

import QtQuick
import "root:/"

Item {
    id: root

    // Windows to uncover, in surface-local pixels: [{ x, y, w, h }, ...].
    property var rects: []

    // Drives both directions. false runs the droplets closed again.
    property bool revealed: true

    // Where the droplet is born. Negative means "the rect's own centre".
    property real seedX: -1
    property real seedY: -1

    // Hyprland's corner rounding, in RAW OUTPUT PIXELS. See the header.
    property int rounding: Theme.hyprRounding

    // Timings. Defaults are the shell-wide reveal curve, so anything using this
    // cannot drift from the tiles and the util cards.
    property int stagger: Theme.revealStagger
    property int inDuration: Theme.revealIn
    property int outStagger: Theme.revealOutStagger
    property int outDuration: Theme.revealOut

    // The mask ContentGrid punches its backdrop with. White = covered,
    // transparent = revealed, and ContentGrid inverts it.
    property alias holeMask: maskLayer

    // Whether the rim is drawn. The rim is a meniscus at the edge of the hole,
    // so it only makes sense while the hole is actually being cut.
    property bool rimVisible: true

    // ---- Geometry of one droplet at a given progress ----
    //
    // Kept as a function rather than duplicated into the mask and the rim
    // delegates: the two used to compute the same six expressions separately in
    // TerminalWorkspace, which is two chances to drift and no way to notice.
    // Where the hole grows FROM. "centre" is the original behaviour and what an
    // app window wants — it blooms out of the middle of the window.
    //
    // "top" exists for the terminal panes (T-052). Centre-out means the hole's
    // top edge is `centre - h*f/2`, which only reaches the pane's own top edge
    // when f hits 1.0 — so the strip directly under the bar is, mathematically,
    // the LAST thing revealed on every single arrival. The user reported it as
    // "the bottom three quarters render but the top quarter doesn't appear for
    // a split second", and that is exactly what it is. The bottom edge is just
    // as late, but it sits against the screen edge where nothing draws the eye;
    // the top strip sits under the bar, full width, against a bright backdrop.
    //
    // Anchoring the top edge fills that strip first and leaves the bottom for
    // last instead.
    property string growFrom: "centre"

    function dropletFor(rect, p) {
        // The shared droplet curve. Starts at 12% rather than 0 so the hole is
        // a visible bead the moment it exists, not a sub-pixel dot.
        const f = 0.12 + 0.88 * Math.pow(p, 0.75)
        const dw = Math.max(2, rect.w * f)
        const dh = Math.max(2, rect.h * f)

        const rectCx = rect.x + rect.w / 2
        const rectCy = rect.y + rect.h / 2

        // Travel from the seed to the rect's centre. Eased harder than the
        // size (p^0.6 against p^0.75) so the droplet has arrived over the
        // window before it has finished opening — otherwise it reads as a
        // shape sliding across the screen rather than one growing into place.
        const useSeed = root.seedX >= 0 && root.seedY >= 0
        const t = useSeed ? Math.pow(p, 0.6) : 1.0
        const cx = useSeed ? (root.seedX + (rectCx - root.seedX) * t) : rectCx
        // growFrom "top" pins the hole's top edge to the rect's top edge, so the
        // droplet opens downward instead of outward from the middle. A seed
        // still wins if one is given — that is the app-window case and it has
        // its own reason to travel.
        const cy = useSeed ? (root.seedY + (rectCy - root.seedY) * t)
                           : (root.growFrom === "top" ? (rect.y + dh / 2) : rectCy)

        return {
            x: cx - dw / 2,
            y: cy - dh / 2,
            w: dw,
            h: dh,
            // Circle at the start, the window's own rounded rectangle at the
            // end. The end state is what has to be exact.
            r: root.rounding + (Math.min(dw, dh) / 2 - root.rounding) * (1.0 - p)
        }
    }

    // ---- The mask ----
    //
    // Never drawn directly — ContentGrid uses it as an inverted mask source, so
    // every white pixel here is a pixel of backdrop that gets removed and a
    // pixel of window that shows through.
    Item {
        id: maskLayer
        anchors.fill: parent
        visible: false
        layer.enabled: true

        Repeater {
            model: root.rects

            delegate: Item {
                required property int index
                required property var modelData

                GlassReveal {
                    id: reveal
                    revealed: root.revealed
                    index: parent.index
                    stagger: root.stagger
                    inDuration: root.inDuration
                    outStagger: root.outStagger
                    outDuration: root.outDuration
                }

                readonly property var d: root.dropletFor(modelData, reveal.progress)

                Rectangle {
                    x: parent.d.x
                    y: parent.d.y
                    width: parent.d.w
                    height: parent.d.h
                    radius: parent.d.r
                    color: "white"
                    // Gone entirely at p=0, so a fully-covered page has no
                    // stray 2px bead sitting in the middle of each window.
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
    // a window, only the window.
    Repeater {
        model: root.rimVisible ? root.rects : []

        delegate: Item {
            required property int index
            required property var modelData

            GlassReveal {
                id: rimReveal
                revealed: root.revealed
                index: parent.index
                stagger: root.stagger
                inDuration: root.inDuration
                outStagger: root.outStagger
                outDuration: root.outDuration
            }

            readonly property var d: root.dropletFor(modelData, rimReveal.progress)

            // Present through the middle of the sweep and gone at both ends:
            // nothing to see before the droplet exists, and nothing left
            // ringing the window once it has arrived.
            readonly property real rimAlpha:
                Math.sin(Math.PI * Math.min(1, Math.max(0, rimReveal.progress)))

            // Soft outer bloom.
            Rectangle {
                x: parent.d.x - Theme.sf(10)
                y: parent.d.y - Theme.sf(10)
                width: parent.d.w + Theme.sf(20)
                height: parent.d.h + Theme.sf(20)
                radius: parent.d.r + Theme.sf(10)
                color: "transparent"
                border.width: Math.max(1, Theme.sf(10))
                border.color: Qt.rgba(0.741, 0.718, 0.420, 0.20 * parent.rimAlpha)
            }

            // Bright meniscus.
            Rectangle {
                x: parent.d.x
                y: parent.d.y
                width: parent.d.w
                height: parent.d.h
                radius: parent.d.r
                color: "transparent"
                border.width: Math.max(1, Theme.sf(3))
                border.color: Qt.rgba(0.88, 0.84, 0.48, 0.85 * parent.rimAlpha)
            }
        }
    }
}
