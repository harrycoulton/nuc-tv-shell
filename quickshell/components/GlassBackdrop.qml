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

    // Take the source item OUT of the visible scene while still rendering it.
    //
    // For a plate that exists only to be refracted — the bar's copy of the
    // wallpaper — this is the correct switch, and `visible: false` is NOT a
    // substitute: QML propagates visibility to children, so hiding the plate
    // also stops AnimatedBackground's `running` binding and the source freezes.
    property bool hideSource: false

    // ---- Refresh rate of the blurred texture ----
    //
    // 0 = rebuild every frame. Anything else is the ms between rebuilds.
    //
    // What comes out of here is a heavy Gaussian blur of a slowly-drifting
    // background. It carries almost no high-frequency detail and nothing that
    // changes fast, so rebuilding it 60 times a second buys nothing visible
    // while costing a full-surface render target every frame. Refreshing it at
    // ~15fps is indistinguishable through the blur and cuts the cost by 4x.
    //
    // The refracting ELEMENTS still animate at full frame rate — only the
    // texture they sample is throttled.
    property int refreshInterval: 0

    readonly property bool _continuous: active && refreshInterval <= 0

    Timer {
        running: root.active && root.refreshInterval > 0
        interval: root.refreshInterval
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            // In chain order. Each lags the one before by a refresh, which is
            // invisible on content this soft.
            captured.scheduleUpdate()
            hSource.scheduleUpdate()
            vSource.scheduleUpdate()
        }
    }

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
        live: root._continuous
        hideSource: root.hideSource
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
        live: root._continuous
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
        live: root._continuous
        hideSource: false
        visible: false
        smooth: true
    }
}
