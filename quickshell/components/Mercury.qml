// Mercury.qml — the bone-white selection body that flows between targets.
//
// This is the skin's signature motion and it is deliberately NOT a QML
// transition on a moving rectangle. It is three overlaid soft bodies, each on
// its own spring, smooth-unioned in mercury.frag. Because the three springs
// have different stiffness they separate while travelling, the union stretches
// into a bridge behind the lead body, and the bridge pinches off and settles.
//
// Integrator, per body, per axis (from the mockup's rAF loop):
//     c  = 2 * sqrt(k) * damping          (critical damping, scaled)
//     v += (k * (target - x) - c * v) * dt
//     x += v * dt
//
// The lead body reaches the target in ~220ms and the whole group settles in
// ~450-650ms. That split is the entire trick: it reads as fast because of the
// lead, and as liquid because of the trail. Do not "fix" the trail by speeding
// it up or the motion becomes an ordinary slide.

import QtQuick
import Quickshell
import "root:/"

Item {
    id: mercury

    // Where the body should be, in this item's local pixels.
    property real targetX: 0
    property real targetY: 0
    property real targetW: 0
    property real targetH: 0

    // 0 hides the body (without teleporting it), 1 shows it.
    property real targetAlpha: 1.0

    property color tint: Theme.bone

    // ---- The glass ----
    //
    // Bind `source` to the same GlassBackdrop output the tiles and bubbles
    // refract and the body becomes an actual droplet of liquid glass instead of
    // a tinted smudge. Leave it null and the shader falls back to the old flat
    // fill, so nothing that has not been wired up yet renders as a hole.
    //
    // globalX/globalY/rootWidth/rootHeight place this item inside that shared
    // texture, exactly as LiquidGlass does — passed analytically rather than via
    // mapToItem() so it stays correct under a lift or scale transform.
    property var source: null
    property real globalX: 0
    property real globalY: 0
    property real rootWidth: 0
    property real rootHeight: 0

    // Material. Defaults sit between LiquidGlass's "bubble" and "tile" presets:
    // a mercury body is bubble-sized in the bar and tile-sized over the grid,
    // and unlike those it is CONSTANTLY MOVING, so the bezel is kept thin and
    // the chromatic spread low — fringing that reads as a nice prismatic catch
    // on a still element smears into a rainbow while it is flying.
    property real edgeThickness:      0.30
    property real refractionStrength: 0.78
    property real chromaticAberration: 0.22
    property real fresnelStrength:    0.55
    property real specularStrength:   0.85
    property real adaptiveBoost:      0.18

    // Blur-equivalent union radius. Scales with body size so the pinch looks
    // the same whether this is running in the bar or over the tiles.
    property real smoothK: Theme.mercurySmoothK * Math.max(1, Math.min(targetW, targetH) * 0.5)

    // Physics only runs while this is true. The grid mercury is pointless work
    // when the grid is not on screen, and the bodies snap on re-arm anyway.
    property bool running: true

    // --- body state ---
    // Kept in a plain array rather than as QML properties: this is integrated
    // every frame and property bindings would re-evaluate the whole dependency
    // graph 60 times a second for no benefit.
    property var bodies: []
    property bool primed: false

    function reset() {
        mercury.bodies = Theme.mercuryBodies.map(function () {
            return { x: mercury.targetX, y: mercury.targetY, vx: 0, vy: 0, o: mercury.targetAlpha }
        })
        mercury.primed = true
    }

    // Snap rather than fly in from wherever the item happened to be created.
    onRunningChanged: if (running && !primed) reset()
    Component.onCompleted: if (running) reset()

    // ---- Settling ----
    //
    // The integrator must NOT keep ticking once the springs have arrived. Left
    // running it redraws the shader over the full width of the bar 60 times a
    // second forever, which measured at ~34% of one core on the Iris 640 while
    // the shell was sitting completely idle. Springs approach their target
    // asymptotically and never exactly reach it, so "settled" has to be a
    // tolerance, not an equality test.
    //
    // awake is re-armed by any change to the target — that is what makes this
    // safe: if a target moves while settled, the animation restarts before the
    // next frame.
    property bool awake: true

    readonly property real settleEpsilonPos: 0.25   // px
    readonly property real settleEpsilonVel: 2.0    // px/s
    readonly property real settleEpsilonAlpha: 0.004

    onTargetXChanged: awake = true
    onTargetYChanged: awake = true
    onTargetWChanged: awake = true
    onTargetHChanged: awake = true
    onTargetAlphaChanged: awake = true

    function settled() {
        const bodies = mercury.bodies
        if (!bodies || bodies.length === 0) return false
        for (let i = 0; i < bodies.length; i++) {
            const b = bodies[i]
            if (Math.abs(b.vx) > settleEpsilonVel) return false
            if (Math.abs(b.vy) > settleEpsilonVel) return false
            if (Math.abs(mercury.targetX - b.x) > settleEpsilonPos) return false
            if (Math.abs(mercury.targetY - b.y) > settleEpsilonPos) return false
            if (Math.abs(mercury.targetAlpha - b.o) > settleEpsilonAlpha) return false
        }
        return true
    }

    FrameAnimation {
        running: mercury.running && mercury.primed && mercury.awake
        onTriggered: {
            // Clamp dt to 1/30s. A dropped frame or a resumed-from-idle tick
            // would otherwise hand the integrator a huge dt and throw the
            // springs across the screen — explicit in the mockup too.
            const dt = Math.min(frameTime, 1.0 / 30.0)
            const specs = Theme.mercuryBodies
            const bodies = mercury.bodies
            if (!bodies || bodies.length !== specs.length) return

            for (let i = 0; i < specs.length; i++) {
                const spec = specs[i]
                const b = bodies[i]
                const c = 2.0 * Math.sqrt(spec.k) * spec.damping

                b.vx += (spec.k * (mercury.targetX - b.x) - c * b.vx) * dt
                b.vy += (spec.k * (mercury.targetY - b.y) - c * b.vy) * dt
                b.x += b.vx * dt
                b.y += b.vy * dt

                // Exponential approach, matching the mockup's o += (t-o)*min(dt*9,1).
                b.o += (mercury.targetAlpha - b.o) * Math.min(dt * Theme.mercuryFadeRate, 1.0)
            }

            mercury.frame++

            // Snap exactly onto the target on the last tick, so the body does
            // not park a fraction of a pixel off and leave a visible seam
            // against the icon it is sitting under.
            if (mercury.settled()) {
                for (let i = 0; i < bodies.length; i++) {
                    const b = bodies[i]
                    b.x = mercury.targetX
                    b.y = mercury.targetY
                    b.vx = 0
                    b.vy = 0
                    b.o = mercury.targetAlpha
                }
                mercury.frame++
                mercury.awake = false
            }
        }
    }

    // Bumped every tick purely to invalidate the uniform bindings below. The
    // bodies array is mutated in place (see above), so QML has no other way to
    // know it changed.
    property int frame: 0

    function bodyVec(i) {
        const specs = Theme.mercuryBodies
        const bodies = mercury.bodies
        // `frame` is read so this re-evaluates each tick. Do not remove.
        const _ = mercury.frame
        if (!bodies || i >= bodies.length) return Qt.vector4d(-9999, -9999, 1, 1)

        const b = bodies[i]
        const scale = specs[i].size

        // Velocity-derived squash and stretch. The mockup applies this as a
        // CSS scale() on each body; here it folds straight into the ellipse
        // radii, which is the same thing for an axis-aligned body.
        //
        // The mockup also rotates each body by vx * 0.0022deg. That is dropped:
        // an axis-aligned ellipse cannot express it without a rotation matrix
        // per body, and at these velocities it is a few degrees on a shape
        // whose outline is already being wobbled by the shader.
        const sx = Math.min(Math.abs(b.vx) / Theme.mercuryVelocityDivisor, Theme.mercuryStretchMax)
        const sy = Math.min(Math.abs(b.vy) / Theme.mercuryVelocityDivisor, Theme.mercuryStretchMax)

        const w = mercury.targetW * scale * (1 + sx - sy * 0.5)
        const h = mercury.targetH * scale * (1 + sy - sx * 0.5)

        return Qt.vector4d(b.x, b.y, Math.max(w, 0) / 2, Math.max(h, 0) / 2)
    }

    // Average body opacity — the shader fades the union as a whole rather than
    // per body, which avoids the trail ghosting through the lead during a fade.
    readonly property real unionAlpha: {
        const _ = mercury.frame
        const bodies = mercury.bodies
        if (!bodies || bodies.length === 0) return 0
        let sum = 0
        for (let i = 0; i < bodies.length; i++) sum += bodies[i].o
        return sum / bodies.length
    }

    ShaderEffect {
        anchors.fill: parent
        visible: mercury.running
        blending: true

        fragmentShader: Qt.resolvedUrl("../shaders/mercury.frag.qsb")

        property vector4d body0: mercury.bodyVec(0)
        property vector4d body1: mercury.bodyVec(1)
        property vector4d body2: mercury.bodyVec(2)
        property color tint: mercury.tint
        property vector2d resolution: Qt.vector2d(Math.max(width, 1), Math.max(height, 1))
        property real smoothK: Math.max(mercury.smoothK, 0.001)
        property real bodyAlpha: mercury.unionAlpha

        property var source: mercury.source

        // Falls back to "this item IS the whole backdrop" when the owner has
        // not given its position, which is the common case: the grid's mercury
        // fills the grid surface.
        property vector4d srcRect: Qt.vector4d(
            mercury.rootWidth  > 0 ? mercury.globalX / mercury.rootWidth  : 0.0,
            mercury.rootHeight > 0 ? mercury.globalY / mercury.rootHeight : 0.0,
            mercury.rootWidth  > 0 ? mercury.width   / mercury.rootWidth  : 1.0,
            mercury.rootHeight > 0 ? mercury.height  / mercury.rootHeight : 1.0
        )

        property real edgeThickness: mercury.edgeThickness
        property real refractionStrength: mercury.refractionStrength
        property real chromaticAberration: mercury.chromaticAberration
        property real fresnelStrength: mercury.fresnelStrength
        property real specularStrength: mercury.specularStrength
        property real adaptiveBoost: mercury.adaptiveBoost
        property real hasSource: mercury.source ? 1.0 : 0.0
    }
}
