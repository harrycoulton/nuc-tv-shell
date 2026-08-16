// GlassReveal.qml — per-element materialise/dematerialise timing.
//
// ---- Why this replaced the fullscreen dissolve ----
// The page transition used to be ONE shader pass over the whole grid: the
// entire screen warped and un-warped as a single sheet. Nothing individually
// moved, so it read as a shimmer or a stutter rather than as things arriving.
// It also meant tiles, icons and util rows could not have their own timing,
// because there was only one effect and it belonged to the screen.
//
// Now every element materialises on its own, slightly after its neighbour. The
// stagger is what turns "the screen flickered" into "the page assembled".
//
// ---- What to do with `progress` ----
// Drive GEOMETRY with it — width, height, x, y — and `glassOpacity`. Not a
// shader phase. The glass material has no notion of time; the effect comes from
// the element's rectangle changing size while the material is painted on it, so
// that the refracting rim sweeps across the content behind. See docs/GLASS.md.
//
// Scaling via `scale:` is NOT equivalent and is the easy mistake here: `scale`
// is a transform, so the shader's `fullSize` never changes, the bezel is never
// recomputed, and you get a uniformly zoomed picture of the rim instead of the
// rim actually travelling. Animate real width/height.

import QtQuick

Item {
    id: reveal

    // Drive this from the page's revealed state.
    property bool revealed: true

    // Position in the stagger queue — normally the element's index.
    property int index: 0

    // Timing. Arriving is slower than leaving: leaving should feel decisive,
    // arriving should feel like it settles.
    property int stagger: 42
    property int inDuration: 360
    property int outStagger: 22
    property int outDuration: 170

    // 0 = fully gone, 1 = fully present.
    readonly property real progress: priv.p

    // Convenience curve for anything that should only appear late in the
    // arrival (icon glyphs, labels) rather than tracking the glass itself.
    readonly property real lateProgress: Math.max(0.0, (priv.p - 0.35) / 0.65)

    visible: false

    QtObject {
        id: priv
        property real p: 0.0
    }

    Component.onCompleted: {
        if (reveal.revealed) inAnim.start()
    }

    SequentialAnimation {
        id: inAnim
        PauseAnimation { duration: reveal.index * reveal.stagger }
        NumberAnimation {
            target: priv; property: "p"; to: 1.0
            duration: reveal.inDuration
            // Overshoot-free settle. The glass is heavy; it should not bounce.
            easing.type: Easing.Bezier
            easing.bezierCurve: [0.22, 1.0, 0.28, 1.0, 1.0, 1.0]
        }
    }

    SequentialAnimation {
        id: outAnim
        PauseAnimation { duration: reveal.index * reveal.outStagger }
        NumberAnimation {
            target: priv; property: "p"; to: 0.0
            duration: reveal.outDuration
            easing.type: Easing.InQuad
        }
    }

    // Snap to absent and materialise again, WITHOUT playing the leaving
    // animation first.
    //
    // For a content swap — the util menu changing category — the outgoing
    // content is already gone by the time we hear about it: the model changed
    // underneath and the delegates are showing the NEW rows. Running the out
    // animation there would dissolve the arriving content, backwards. So this
    // cuts straight to absent and lets the arrival play.
    //
    // Only for swaps. A page transition still goes through `revealed`, which
    // is symmetric on purpose (see TerminalWorkspace: the droplets close over
    // the panes on the way out).
    function replay() {
        inAnim.stop()
        outAnim.stop()
        priv.p = 0.0
        if (reveal.revealed) inAnim.start()
    }

    onRevealedChanged: {
        // Holding an arrow key restarts this well inside a full cycle, so both
        // animations have to be stopped explicitly — leaving one running lets
        // the old direction finish on top of the new one and the element
        // visibly stutters, which is the exact artefact this replaced.
        inAnim.stop()
        outAnim.stop()
        if (revealed) inAnim.start()
        else outAnim.start()
    }
}
