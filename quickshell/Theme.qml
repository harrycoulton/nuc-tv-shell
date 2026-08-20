// Theme.qml — the visual source of truth for the skin (design/SKIN-CONTEXT.md).
//
// This is a SKIN, not a rewrite. Nothing here knows about workspaces, IPC,
// launching or navigation — it is only palette, geometry, shape and motion.
// If you find yourself wanting to put behaviour in this file, it belongs in
// NavigationController instead.
//
// ---- Scaling ----
// The mockup was authored at 3840x2160. The handoff doc says "the NUC outputs
// 1920x1080, halve every number" — that is WRONG for this machine: DP-1 runs
// at 2560x1440 (hyprctl monitors, 2026-08-14), and it has run at 3840x2160
// within the last day. So rather than baking in any one factor, every authored
// pixel value goes through s(), which scales against the real surface height.
// At 4K s() is identity, at 1440p it is 2/3, at 1080p it is 1/2 — all correct,
// and correct again automatically if the display changes.
//
// screenHeight is pushed in from shell.qml on startup.

pragma Singleton

// QtQuick is imported for the `color` property type, which is not available
// from the Quickshell module alone — a Singleton derives from QtObject, and
// without this every `property color` here fails to resolve.
import QtQuick
import Quickshell

Singleton {
    id: theme

    // Set by shell.qml once the surface exists. 2160 = authored scale, so the
    // fallback is a no-op rather than a guess.
    property real screenHeight: 2160

    readonly property real scale: screenHeight > 0 ? screenHeight / 2160 : 1.0

    // Scale an authored (4K) pixel value to the current surface.
    function s(px) { return Math.round(px * theme.scale) }
    // Unrounded, for anything feeding a shader or an animation curve where
    // integer snapping would visibly quantise the motion.
    function sf(px) { return px * theme.scale }

    // ---- Palette (design/skin-config.json) ----
    // Bone on near-black. Khaki is meta text and small state dots ONLY, green
    // is live/connected status ONLY. Amber and violet are never fills — they
    // appear only as edge refraction at ~26% strength.
    readonly property color bg:        "#070807"
    readonly property color bgLow:     "#040504"
    readonly property color surface:   "#0B0D0B"
    readonly property color bone:      "#D4C5A9"
    readonly property color boneDim:   Qt.rgba(0.831, 0.773, 0.663, 0.45)
    readonly property color ink:       "#0A0C0B"
    readonly property color khaki:     "#BDB76B"
    readonly property color khakiLight: "#D4C98A"
    readonly property color green:     "#4ADE80"
    readonly property color amber:     "#E8A04C"
    readonly property color violet:    "#9B72CF"
    readonly property real  refraction: 0.26

    // ---- Type ----
    property string fontPrimary: "Caer"
    property string fontMono:    "IBM Plex Mono"
    property string fontPopups:  "Caer"
    property string fontClock:   "Caer"
    property string fontVpn:     "Caer"
    property string fontUtil:    "Caer"

    // Authored sizes; pass through s() at the point of use.
    readonly property int fsClock:    250
    readonly property int fsMeta:      50
    readonly property int fsMetaSmall: 42
    readonly property int fsHeadline:  96

    // Nothing on screen may render below this, at authored scale — couch
    // legibility floor from the handoff doc.
    readonly property int fsMinOnScreen: 32

    // ---- Top bar ----
    // The pill floats inside the layer surface; it is NOT the surface itself.
    // heightFocused/heightDimmed animate the PILL only — the surface keeps a
    // constant height so its exclusiveZone never changes. A bar whose exclusive
    // zone toggled resized every tiled app by a frame, which is the same bug
    // class that produced the Kodi black screen (2026-08-14). Do not "simplify"
    // this by animating the window height.
    readonly property int barTop:            84
    readonly property int barHeightFocused: 276
    // Raised from 200 on 2026-08-15 (user's call — the bar was too small once
    // focus dropped away from it). This feeds barDimmedBottom, which is what
    // the terminal workspaces reserve, so the panes move down with it; the
    // pane reveal reads its geometry from Hyprland, so it follows on its own.
    readonly property int barHeightDimmed:  240
    readonly property int barCell:          230
    readonly property int barGap:            90
    readonly property int barPadX:           80
    readonly property int barIconSelected:  152
    readonly property int barIcon:          138
    readonly property int barIconDimmed:    126
    readonly property real barBlurFocused:   42
    readonly property real barBlurDimmed:    68
    readonly property real barSatFocused:   1.10
    readonly property real barSatDimmed:    0.60
    readonly property int barDimLiftY:      -16

    // Total surface height the bar needs: top offset + focused pill + a little
    // air beneath, so the pill never clips against the surface edge.
    readonly property int barSurfaceHeight: barTop + barHeightFocused + 60

    // Bottom edge of the pill in its SMALLEST (dimmed) state, including the
    // little upward lift that state carries. Still used for the pill's own
    // layout; it is NO LONGER what the terminal workspaces reserve — see
    // contentTopPx below.
    readonly property int barDimmedBottom: barTop + barDimLiftY + barHeightDimmed

    // ---- Hyprland's own numbers, in RAW OUTPUT PIXELS ----
    //
    // gaps_out 20 and gaps_in 12 from hyprland/config/workspaces.lua,
    // border_size 1 and rounding 18 from decorations.lua. A window's reported
    // `at` includes its border, so the outer inset is 20+1 and the gap between
    // two neighbours is 2*(12+1).
    //
    // Do NOT put these through s()/sf(). Hyprland knows nothing about the
    // skin's authored-at-4K scale, and scaling them is what put the terminal
    // pane overlay 171px away from the panes.
    readonly property int hyprGapOuter: 21
    readonly property int hyprGapInner: 26
    readonly property int hyprRounding: 18

    // ---- The one line everything below the bar starts on ----
    //
    // The util page's cards and the terminal panes used to begin at different
    // heights (280px and 226px at 1440p) because one was measured from the bar
    // SURFACE and the other from the dimmed pill's bottom edge. The user asked
    // for them to agree; this is the value they agree on.
    //
    // It sits below the focused pill rather than under it, so the pill no
    // longer overlaps the top line of a terminal. That costs a 40px band above
    // the panes when the bar is focused, which is the price of the alignment
    // and was the explicit ask.
    function contentTopPx() { return s(barSurfaceHeight) }

    // What the bar reserves on the terminal workspaces. Hyprland then adds its
    // own outer gap on top of the reserved strip, so this backs that out — the
    // pane's top edge lands exactly on contentTopPx().
    function terminalReservePx() { return Math.max(0, contentTopPx() - hyprGapOuter) }

    // ---- Where a bar bubble is, in SCREEN pixels ----
    //
    // The grid needs this, not just the bar: the selection droplet flows from
    // the bar bubble down into the tile when focus enters the grid, and it is
    // drawn in the grid's surface (which spans the whole output), so it has to
    // know where the bubble it is leaving actually sits.
    //
    // Both the bar and the grid go through these, so the two cannot disagree.
    // Deriving it twice is precisely the mistake that put the terminal pane
    // overlay 171px away from the panes.
    function barPillWidth(count) {
        return count * sf(barCell)
             + Math.max(0, count - 1) * sf(barGap)
             + 2 * sf(barPadX)
    }
    function barPillLeft(surfaceWidth, count) {
        return Math.round((surfaceWidth - barPillWidth(count)) / 2)
    }
    function barPillHeight(focused) {
        return sf(focused ? barHeightFocused : barHeightDimmed)
    }
    function barPillTop(focused) {
        return sf(barTop) + (focused ? 0 : sf(barDimLiftY))
    }
    function barBubbleCenterX(surfaceWidth, count, index) {
        return barPillLeft(surfaceWidth, count)
             + sf(barPadX) + index * (sf(barCell) + sf(barGap)) + sf(barCell) / 2
    }
    function barBubbleCenterY(focused) {
        return barPillTop(focused) + barPillHeight(focused) / 2
    }
    // The mercury body's diameter inside a bubble — not the bubble itself.
    function barBubbleBodySize(focused) {
        return Math.min(sf(barCell), barPillHeight(focused)) * 0.82
    }

    // ---- Mercury selection ----
    // Three overlaid soft bodies, each spring-driven at a different stiffness,
    // smooth-unioned in the shader. The group stretches into a bridge, pinches
    // off and settles. The lead body arrives in ~220ms which is what makes it
    // read fast even though the full settle is 450-650ms — do NOT slow the lead
    // down to make the trail look better.
    readonly property var mercuryBodies: [
        { k: 210, damping: 0.74, size: 1.00 },
        { k: 130, damping: 0.82, size: 0.82 },
        { k:  88, damping: 0.90, size: 0.62 }
    ]
    readonly property real mercuryVelocityDivisor: 2600
    readonly property real mercuryStretchMax:      0.42
    readonly property real mercuryRotateFactor:    0.0022
    // SDF smooth-union radius, as a fraction of body radius. The handoff doc
    // gives this as the cheaper, better equivalent of the mockup's CSS
    // blur+threshold goo filter (sigma 26 bar / 34 tiles).
    readonly property real mercurySmoothK:         0.35
    // Opacity follows the target this fast (per second, as an exponential
    // approach) — matches the mockup's `o += (target - o) * min(dt*9, 1)`.
    readonly property real mercuryFadeRate:        9.0

    // ---- Blobs ----
    // Every interactive shape is an off-round organic blob, and each one is a
    // DIFFERENT blob — that is the whole point of the language, so never
    // collapse these to a single radius. CSS border-radius 8-value form:
    //   [tlH, trH, brH, blH,  tlV, trV, brV, blV] as fractions.
    // Every edge sums to exactly 1.0 by construction, so each shape is four
    // elliptical quarter-arcs with no straight segments between them.
    readonly property var blobs: [
        [0.46, 0.54, 0.58, 0.42,  0.52, 0.44, 0.56, 0.48],
        [0.58, 0.42, 0.45, 0.55,  0.44, 0.58, 0.42, 0.56],
        [0.40, 0.60, 0.52, 0.48,  0.60, 0.40, 0.60, 0.40],
        [0.52, 0.48, 0.38, 0.62,  0.46, 0.56, 0.44, 0.54],
        [0.62, 0.38, 0.55, 0.45,  0.54, 0.48, 0.52, 0.46],
        [0.44, 0.56, 0.48, 0.52,  0.58, 0.42, 0.58, 0.42],
        [0.50, 0.50, 0.62, 0.38,  0.42, 0.60, 0.40, 0.58],
        [0.56, 0.44, 0.52, 0.48,  0.50, 0.52, 0.48, 0.50],
        [0.38, 0.62, 0.44, 0.56,  0.56, 0.46, 0.54, 0.44],
        [0.60, 0.40, 0.48, 0.52,  0.48, 0.56, 0.44, 0.52],
        [0.48, 0.52, 0.56, 0.44,  0.62, 0.38, 0.62, 0.38],
        [0.54, 0.46, 0.40, 0.60,  0.40, 0.62, 0.38, 0.60]
    ]

    function blob(i) { return theme.blobs[((i % 12) + 12) % 12] }

    // ---- Grid ----
    readonly property int  gridTop:           620
    readonly property int  gridTileWidth:     700
    readonly property int  gridTileHeight:    520
    readonly property int  gridGap:            90
    // Blob diameter / tile height. Raised 0.68 -> 0.86 -> 0.94 across two
    // passes on 2026-08-15, both the user's call on the real panel. The tile
    // RECT is unchanged, so this only spends the empty margin the blob was
    // sitting in: at 0.94 two neighbouring blobs still clear each other by
    // ~300 authored px horizontally and ~120 vertically, and the focus scale
    // (1.03) plus lift (-20) still fit inside the cell.
    readonly property real gridBlobFraction:  0.94
    readonly property int  gridSelectedLift:  -20
    readonly property real gridSelectedScale: 1.03

    // Apps launcher (workspace 6) — denser, smaller blobs.
    readonly property int  appsTileWidth:     480
    readonly property int  appsTileHeight:    300
    readonly property int  appsGapX:           56
    readonly property int  appsGapY:           50
    readonly property int  appsCols:            6
    readonly property real appsBlobFraction:  0.62

    // ---- Halftone ----
    //
    // OFF. The handoff doc argues for it ("keep it — it is what stops the glass
    // reading as Apple"), and it does do that, but on the actual TV a 7px dot
    // grid across the whole frame reads as a CRT shadow mask. User called it
    // on sight, 2026-08-14, and on a 55" panel at couch distance they are
    // right: what looks like fine print texture in a 3840px mockup viewed on a
    // desktop becomes visible scanlines on a television.
    //
    // Kept as a switch rather than deleted, because the doc's reasoning is
    // sound and it may be worth revisiting at a much lower opacity or a coarser
    // pitch once hyprglass gives the glass some real depth of its own.
    readonly property bool halftoneEnabled: false

    readonly property int  halftoneFrameGrid: 7
    readonly property int  halftoneTileGrid:  8
    readonly property real halftoneFrameOpacity: 0.45
    readonly property real halftoneTileOpacity:  0.20

    // ---- Backdrop ----
    readonly property real duneHeightFraction: 0.62
    readonly property real bloomOpacityLow:    0.42
    readonly property real bloomOpacityHigh:   0.66
    readonly property int  hazeSeconds:         34

    // ---- Motion ----
    // The bar geometry and tile lift share one curve; cubic-bezier(.22,1,.28,1)
    // has no named Qt equivalent, so it is applied as an explicit bezier.
    readonly property var  easeBezier: [0.22, 1.0, 0.28, 1.0]
    readonly property int  durBar:    600
    readonly property int  durTile:   550
    readonly property int  durIcon:   340
    // The selected icon inverts 140ms LATE on purpose, so the mercury body
    // arrives underneath it first.
    readonly property int  delayIconInvert: 140

    readonly property int  durRipple:    1400
    readonly property int  rippleStagger: 280
    readonly property real rippleFrom:   0.35
    readonly property real rippleTo:     2.40

    // ---- Glass reveal (page transition) ----
    // Every element that materialises on a page change reads these, so the bar,
    // the tiles and the util rows cannot disagree about timing. They must also
    // match NavigationController's revealStagger/revealIn/revealOut, which size
    // the pause between the out phase and the model swap.
    //
    // Arriving is slower than leaving on purpose: leaving should feel decisive,
    // arriving should feel like it settles.
    //
    // ---- Keep the WHOLE cycle short ----
    // The first version ran 42ms stagger x 7 slots + 360ms in, which with the
    // out phase came to ~1.2s end to end. Holding Right on the remote fires a
    // workspace change every ~150ms, so the transition restarted continuously
    // and nothing ever finished materialising — which reads as a stutter, not
    // as an animation. Budget the whole cycle under ~650ms so a fast scroll
    // still completes between presses.
    readonly property int  revealStagger:    26
    readonly property int  revealIn:        280
    readonly property int  revealOutStagger: 16
    readonly property int  revealOut:       130
    readonly property int  durDissolve:   340

    // ---- Terminal pages arrive faster than grid pages (T-069) ----
    //
    // The user reported the terminal transition as "slightly delayed" when no
    // other page drew the same complaint, and the reason is what the page is
    // made of rather than what it costs: a grid page materialises as a row of
    // small tiles, each finishing in its own place, while a terminal page is
    // ONE full-screen cover opening over the panes. The same 280ms curve reads
    // as deliberate on the first and as a wait on the second.
    //
    // So only the pane droplets run shorter. Nothing else moves — the bar, the
    // tiles and every grid page keep `revealIn`, which they are inside budget
    // on and which the user has never complained about.
    //
    // ⚠ THE CEILING IS NOT ARBITRARY. `ContentGrid`'s backdrop only EXISTS while
    // `nav.transitioning` is true, and the droplet mask is only enabled then.
    // The transition runs 194ms (out) + 384ms (in) = 578ms, and the droplets
    // start at the swap 194ms in — so they must finish before 578ms or the
    // cover would vanish mid-reveal and the panes would pop. At 180 they finish
    // at 374ms, leaving ~204ms of slack. Raising this past ~380 starts eating
    // that slack; raising it past 384 breaks the reveal outright.
    //
    // The out phase is deliberately NOT shortened here. Closing the droplets
    // faster than the page transition's own out pause just means staring at a
    // fully closed cover for the remainder, which is slower, not faster.
    readonly property int  revealInTerminal: 180

    // ---- Icon mapping ----
    // The skin ships six selector icons named for the mockup's workspace keys;
    // this project's live config.json uses its own keys and its own workspace
    // numbering, which is plumbing and deliberately NOT being changed here.
    // This table is the seam between the two. Six keys, no more: `dev` was
    // retired with the ws7 scratch under T-064.
    readonly property var selectorIcon: ({
        "media":    "media",
        "audio":    "audio",
        "util":     "utilities",
        "gaming":   "gaming",
        "terminal": "terminal",
        "pc":       "computer"
    })

    function iconFor(key) {
        const name = theme.selectorIcon[key]
        return name ? ("icons/skin/" + name + ".png") : ""
    }
}
