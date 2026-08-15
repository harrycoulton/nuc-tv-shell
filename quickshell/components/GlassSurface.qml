// GlassSurface.qml — in-surface liquid glass material component.
//
// Uses the ported hyprglass refraction model (shaders/glass.frag) to render
// true refracted, chromatically-dispersed, frosted glass for UI elements
// (tiles, widgets, pills) drawn inside Quickshell layer surfaces.

import QtQuick
import "root:/"

Item {
    id: root

    // Texture source: an active ShaderEffectSource (e.g. over Backdrop)
    property var source: null

    // Normalized rectangle within the backdrop source texture [0..1]
    // xy = top-left origin, zw = dimensions (width, height)
    property real globalX: 0
    property real globalY: 0
    property real rootWidth: 1920
    property real rootHeight: 1080

    property vector4d srcRect: Qt.vector4d(
        rootWidth > 0 ? globalX / rootWidth : 0.0,
        rootHeight > 0 ? globalY / rootHeight : 0.0,
        rootWidth > 0 ? width / rootWidth : 1.0,
        rootHeight > 0 ? height / rootHeight : 1.0
    )

    // Aspect ratio of this element
    readonly property real aspect: height > 0 ? width / height : 1.0

    // Material parameters (hyprglass model tuning)
    property real cornerRadius: 0.22      // Fraction of min dimension for squircle SDF
    property real refraction: 0.12        // Edge refraction intensity
    property real chroma: 0.22            // Chromatic aberration spread
    property real lens: 0.035             // Center dome magnification
    property real edgeThickness: 0.15     // Bezel width as fraction of min dimension
    property real fresnel: 0.50           // Rim lighting intensity
    property real specular: 0.40          // Top specular highlight
    property real dim: 0.18               // Background darkening factor
    property color tintColor: Qt.rgba(0.831, 0.773, 0.663, 0.15) // Dune bone tint

    // Render the shader effect only when source is provided and item is visible
    ShaderEffect {
        id: effect
        anchors.fill: parent
        visible: root.visible && root.source !== null
        blending: true

        property var source: root.source
        property vector4d srcRect: root.srcRect
        property color tintColor: root.tintColor

        property real aspect: root.aspect
        property real cornerRadius: root.cornerRadius
        property real refraction: root.refraction
        property real chroma: root.chroma
        property real lens: root.lens
        property real edgeThickness: root.edgeThickness
        property real fresnel: root.fresnel
        property real specular: root.specular
        property real dim: root.dim

        fragmentShader: Qt.resolvedUrl("../shaders/glass.frag.qsb")
    }
}
