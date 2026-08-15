// AnimatedBackground.qml — Animated Y2K Arrakis procedural shader background.
//
// 7 Plates / Modes: Drape, Moiré, Photocopy, Hexfield, Warp, Vortex, Weave
// 5 Inks: Mono, Duotone, Sand, Riso CMY, Heatmap
//
// Rendered via a GLSL fragment shader compiled with Qt Shader Baker (qsb).

import QtQuick
import "root:/"

Item {
    id: animBg

    // "Moiré", "Drape", "Photocopy", "Hexfield", "Warp", "Vortex", "Weave"
    property string variant: "Moiré"
    // "Duotone", "Mono", "Sand", "Riso CMY", "Heatmap"
    property string ink: "Duotone"

    property real pitch: 2.0
    property real speed: 1.0
    property real grain: 0.5
    property real brightness: 0.9
    property real warp: 0.16

    // Virtual composition size (for aligning clipped slices with the full screen)
    property real composeWidth: width
    property real composeHeight: height
    property real offsetX: 0
    property real offsetY: 0

    property bool running: true

    readonly property var modes: ["Drape", "Moiré", "Photocopy", "Hexfield", "Warp", "Vortex", "Weave"]
    readonly property var inks: ["Mono", "Duotone", "Sand", "Riso CMY", "Heatmap"]

    readonly property int modeIndex: {
        const v = (variant || "").toLowerCase()
        if (v.startsWith("drape")) return 0
        if (v.startsWith("moir") || v.startsWith("moire")) return 1
        if (v.startsWith("photo")) return 2
        if (v.startsWith("hex")) return 3
        if (v.startsWith("warp")) return 4
        if (v.startsWith("vort")) return 5
        if (v.startsWith("weav")) return 6
        return 1
    }
    readonly property int inkIndex: {
        const v = (ink || "").toLowerCase()
        if (v.startsWith("mono")) return 0
        if (v.startsWith("duo")) return 1
        if (v.startsWith("sand")) return 2
        if (v.startsWith("riso") || v.startsWith("cmy")) return 3
        if (v.startsWith("heat")) return 4
        return 1
    }

    property var nav: null

    property real localTime: 0.0
    property real uTime: (nav && nav.globalTime !== undefined) ? (nav.globalTime * speed) : localTime

    FrameAnimation {
        running: (!nav || nav.globalTime === undefined) && animBg.running && animBg.visible
        onTriggered: {
            const dt = Math.min(frameTime, 1.0 / 30.0)
            animBg.localTime += dt * animBg.speed
        }
    }

    ShaderEffect {
        anchors.fill: parent
        visible: animBg.visible

        fragmentShader: Qt.resolvedUrl("../shaders/animated_background.frag.qsb")

        property vector2d uRes: Qt.vector2d(Math.max(animBg.composeWidth, 1), Math.max(animBg.composeHeight, 1))
        property vector2d uItemSize: Qt.vector2d(Math.max(animBg.width, 1), Math.max(animBg.height, 1))
        property vector2d uOffset: Qt.vector2d(animBg.offsetX, animBg.offsetY)
        property real uTime: animBg.uTime
        property real uMode: animBg.modeIndex
        property real uInk: animBg.inkIndex
        property real uPitch: animBg.pitch
        property real uGrain: animBg.grain
        property real uDim: animBg.brightness
        property real uWarp: animBg.warp
    }
}
