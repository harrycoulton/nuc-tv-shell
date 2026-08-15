// GlassBackdrop.qml — the shared, blurred backdrop every glass element samples.
//
// ---- Why one shared texture ----
// hyprglass blurs each window's own backdrop, and needs a `uvPadding` hack so
// the kernel can reach past the window edge to pick up colour from outside it.
// We don't need that: we blur the whole screen ONCE, and each glass element
// samples its own region out of the result. Colour bleed across an element's
// boundary comes for free, and N glass elements cost one blur instead of N.
//
// ---- Cost ----
// This is the only continuously-running full-surface work in the shell, so it
// is also the thing most likely to eat a core. Two defences:
//
//   1. `downscale` — the blur runs at 1/4 linear resolution by default, so
//      1/16th the fill rate. Frosted glass is low-frequency by definition;
//      there is nothing in the output that needs 4K sampling. It also buys
//      reach: a 10-texel kernel at quarter-res spans ~40 screen pixels.
//   2. `active` — every ShaderEffectSource here is gated on it. A live source
//      rebuilds its render target every frame for as long as it exists, whether
//      or not anything samples it. This shell has already paid ~30% of a core
//      once for leaving full-surface work running at rest; do not let it
//      happen again by defaulting this to true somewhere.

import QtQuick

Item {
    id: root

    // The item to blur — normally the Backdrop.
    property Item sourceItem: null

    // Linear downscale factor for the blur chain.
    property real downscale: 4.0

    // Kernel radius in texels OF THE DOWNSCALED TEXTURE. blur.frag caps at 12
    // taps, so values above that are clamped and only cost sigma, not samples.
    property real blurRadius: 10.0

    // Master gate. Owners must drive this from real visibility.
    property bool active: false

    // What glass elements sample. Bind LiquidGlass.source to this.
    readonly property alias output: vSource

    readonly property int texW: Math.max(1, Math.round(width / downscale))
    readonly property int texH: Math.max(1, Math.round(height / downscale))

    visible: false

    // ---- Capture the backdrop at reduced resolution ----
    ShaderEffectSource {
        id: captured
        sourceItem: root.sourceItem
        width: root.texW
        height: root.texH
        textureSize: Qt.size(root.texW, root.texH)
        live: root.active
        hideSource: false
        visible: false
        smooth: true
    }

    // ---- Horizontal pass ----
    ShaderEffect {
        id: hEffect
        width: root.texW
        height: root.texH
        visible: false
        blending: false

        property var source: captured
        property vector2d direction: Qt.vector2d(1.0 / Math.max(1, root.texW), 0.0)
        property real blurRadius: root.blurRadius

        fragmentShader: Qt.resolvedUrl("../shaders/blur.frag.qsb")
    }

    ShaderEffectSource {
        id: hSource
        sourceItem: hEffect
        width: root.texW
        height: root.texH
        textureSize: Qt.size(root.texW, root.texH)
        live: root.active
        hideSource: false
        visible: false
        smooth: true
    }

    // ---- Vertical pass ----
    ShaderEffect {
        id: vEffect
        width: root.texW
        height: root.texH
        visible: false
        blending: false

        property var source: hSource
        property vector2d direction: Qt.vector2d(0.0, 1.0 / Math.max(1, root.texH))
        property real blurRadius: root.blurRadius

        fragmentShader: Qt.resolvedUrl("../shaders/blur.frag.qsb")
    }

    ShaderEffectSource {
        id: vSource
        sourceItem: vEffect
        width: root.texW
        height: root.texH
        textureSize: Qt.size(root.texW, root.texH)
        live: root.active
        hideSource: false
        visible: false
        smooth: true
    }
}
