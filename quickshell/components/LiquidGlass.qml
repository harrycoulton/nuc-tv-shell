// LiquidGlass.qml — the one glass material. Everything that should look like
// glass inside our own surfaces uses this: selector bubbles, tiles, util rows,
// the bar, the blobs.
//
// ============================================================================
// HOW TO ANIMATE IT
// ============================================================================
// Animate `width`, `height`, `x`, `y` and `glassOpacity`. That is the whole
// mechanism. The material itself is static and has no notion of time.
//
// The dissolve in the reference clip is a window RECTANGLE growing and later
// shrinking with this material painted on it. As the rect moves, the rim — with
// its exponential refraction and chromatic fringing — sweeps across whatever is
// behind, and that sweep is what reads as "materialising". You get it for free
// from any geometry animation; you cannot get it from a phase uniform, which is
// what the previous attempt tried and why it never looked right.
//
// ============================================================================
// SIZING — READ BEFORE USING THIS ON SOMETHING SMALL
// ============================================================================
// `edgeThickness` is a FRACTION OF THE SHORTER SIDE, and the refraction band
// decays exponentially from the rim over that distance. On a large element the
// bezel is a thin frame around a big clear body, and the effect reads as glass.
// On a small one the bezel is most of the element, so every pixel is rim, and
// all you see is fringing — which is exactly what happened when this was first
// tried on 90px selector icons.
//
// So on anything small: turn edgeThickness DOWN (0.05-0.08, not 0.15), turn
// chromatic aberration down or off, and lean on `fresnelStrength` /
// `specularStrength`, which add their own light and do not depend on the
// backdrop at all. `glassPreset` below does this for you.
//
// ============================================================================
// IT NEEDS SOMETHING TO REFRACT
// ============================================================================
// Refraction of a uniform field is invisible — a smooth dark gradient, bent, is
// still a smooth dark gradient. Over a flat region of our #0A0A0A background the
// only layers that survive are the fresnel rim, the specular and the adaptive
// boost. That is not a bug in the shader and no amount of extra refraction
// strength will fix it; it needs contrast behind it, or it needs to lean on the
// self-lit layers.

import QtQuick

Item {
    id: root

    // The shared blurred backdrop — bind to a GlassBackdrop's `output`.
    property var source: null

    // Where this element sits on screen, in the backdrop's coordinate space.
    // Passed analytically rather than via mapToItem() so it stays correct
    // under a focus lift/scale transform.
    property real globalX: 0
    property real globalY: 0
    property real rootWidth: 1920
    property real rootHeight: 1080

    // Material presence. Animate this for a fade in/out; it is applied as
    // premultiplied alpha so the element does not wash out on the way down.
    property real glassOpacity: 1.0

    // ------------------------------------------------------------------------
    // Defaults are the `nucglass` preset from hyprland/config/hyprglass.lua,
    // verbatim. That preset is what the terminal panes, the bar pill and Rofi
    // are already wearing, and it has been tuned on the real TV. Matching it
    // here is the point: a tile and a terminal window should be the SAME
    // material, not two different effects that both happen to be shiny.
    //
    // If you retune one, retune the other. They are meant to stay in step.
    // ------------------------------------------------------------------------

    // ---- Geometry ----
    property real cornerRadius: 22        // pixels
    property real roundingPower: 4.0      // 4 = squircle, 2 = circular

    // ---- Refraction ----
    property real edgeThickness: 0.11     // bezel, fraction of the shorter side
    property real refractionStrength: 0.90
    property real chromaticAberration: 0.95
    property real lensDistortion: 0.70

    // ---- Self-lit layers (work on any backdrop) ----
    property real fresnelStrength: 0.95
    property real specularStrength: 1.00

    // ---- Tone (nucglass `dark` theme) ----
    property real brightness: 0.98
    property real contrast: 1.02
    property real saturation: 0.95
    property real vibrancy: 0.30
    property real vibrancyDarkness: 0.5

    // adaptive_dim was 0.35 in an early version of hyprglass.lua and made every
    // glassed surface read as a dark slab — the opposite of glassy. Low dim
    // lets what is behind actually come through and stay colourful.
    property real adaptiveDim: 0.12

    // Additive lift. Not set by the hyprglass preset (it takes the plugin
    // default), but it matters more for us: a multiplicative brightness cannot
    // lift #0A0A0A at all, and most of our backdrop is exactly that. This is
    // the "milky" component — in the reference clip the screen's mean luminance
    // roughly DOUBLES the instant the glass appears.
    property real adaptiveBoost: 0.14

    // 0xD4C5A9 at 0x2E strength — the skin's bone/cream, so the glass catches
    // warm desert light rather than hyprglass's stock blue-grey.
    property color tintColor: Qt.rgba(0.831, 0.773, 0.663, 0.18)

    // ------------------------------------------------------------------------
    // Presets. `custom` leaves every property above untouched.
    //
    //   surface — large panels: the bar, the util page, a full page transition.
    //   tile    — mid-size app tiles.
    //   bubble  — small round things: selector icons, blobs. Thin bezel, no
    //             aberration, self-lit. See the SIZING note above.
    // ------------------------------------------------------------------------
    property string glassPreset: "custom"

    onGlassPresetChanged: applyPreset()
    Component.onCompleted: if (glassPreset !== "custom") applyPreset()

    function applyPreset() {
        switch (glassPreset) {
        case "surface":
            // Exactly nucglass. Large panels have room for the full effect.
            edgeThickness = 0.11;  refractionStrength = 0.90;
            chromaticAberration = 0.95; lensDistortion = 0.70;
            fresnelStrength = 0.95; specularStrength = 1.00;
            adaptiveDim = 0.12;    adaptiveBoost = 0.14;
            break;
        case "tile":
            // A tile is ~260px, so the same 0.11 bezel is a much larger share
            // of it than on a 1300px panel. Pull the bezel and the aberration
            // back a little so the tile keeps a clear body.
            edgeThickness = 0.09;  refractionStrength = 0.70;
            chromaticAberration = 0.60; lensDistortion = 0.60;
            fresnelStrength = 1.05; specularStrength = 1.05;
            adaptiveDim = 0.12;    adaptiveBoost = 0.16;
            break;
        case "bubble":
            // The case that failed before. At ~110px every pixel is within the
            // bezel at nucglass settings, so the body disappears and only
            // fringing survives. Thin bezel to keep a clear centre, aberration
            // OFF so it cannot degenerate into rainbow, and the self-lit layers
            // pushed up because they are the only ones that do not need
            // contrast behind them. See the SIZING note at the top.
            edgeThickness = 0.06;  refractionStrength = 0.45;
            chromaticAberration = 0.0;  lensDistortion = 0.35;
            fresnelStrength = 1.45; specularStrength = 1.40;
            adaptiveDim = 0.10;    adaptiveBoost = 0.22;
            break;
        }
    }

    ShaderEffect {
        id: effect
        anchors.fill: parent
        visible: root.source !== null && root.glassOpacity > 0.001
        blending: true

        property var source: root.source

        property vector4d srcRect: Qt.vector4d(
            root.rootWidth  > 0 ? root.globalX / root.rootWidth  : 0.0,
            root.rootHeight > 0 ? root.globalY / root.rootHeight : 0.0,
            root.rootWidth  > 0 ? root.width   / root.rootWidth  : 1.0,
            root.rootHeight > 0 ? root.height  / root.rootHeight : 1.0
        )

        property vector2d fullSize: Qt.vector2d(Math.max(1, root.width),
                                                Math.max(1, root.height))

        property color tintColor: root.tintColor

        property real radius: root.cornerRadius
        property real roundingPower: root.roundingPower
        property real edgeThickness: root.edgeThickness
        property real refractionStrength: root.refractionStrength
        property real chromaticAberration: root.chromaticAberration
        property real lensDistortion: root.lensDistortion
        property real fresnelStrength: root.fresnelStrength
        property real specularStrength: root.specularStrength
        property real glassOpacity: root.glassOpacity

        property real brightness: root.brightness
        property real contrast: root.contrast
        property real saturation: root.saturation
        property real vibrancy: root.vibrancy
        property real vibrancyDarkness: root.vibrancyDarkness
        property real adaptiveDim: root.adaptiveDim
        property real adaptiveBoost: root.adaptiveBoost

        fragmentShader: Qt.resolvedUrl("../shaders/liquid_glass.frag.qsb")
    }
}
