// Blob.qml — an off-round organic blob, the skin's only interactive shape.
//
// The mockup expresses these as CSS border-radius in its 8-value form
// ("46% 54% 58% 42% / 52% 44% 56% 48%"), which QML's Rectangle.radius cannot
// express at all — it has one radius, and these shapes need four independent
// elliptical corners. So the shape is drawn as a real path.
//
// The four horizontal fractions sum to 1.0 across each edge and so do the
// vertical ones (that is how the mockup's table is built), which means the
// straight segments of a normal rounded rect are all zero-length here: the
// outline is four elliptical quarter-arcs joined corner to corner. That is
// exactly what makes it read as organic rather than as a squircle.
//
// Blob spec layout, matching Theme.blobs:
//   [tlH, trH, brH, blH,  tlV, trV, brV, blV]   all fractions of w / h

import QtQuick
import QtQuick.Shapes
import "root:/"

Item {
    id: root

    // Pass a spec directly, or an index into Theme.blobs via shapeIndex.
    property var spec: Theme.blob(shapeIndex)
    property int shapeIndex: 0

    property color fillColor: "transparent"
    property color strokeColor: "transparent"
    property real strokeWidth: 0

    // Convenience for the callers that animate a blob's identity over time.
    readonly property real tlH: spec[0] * width
    readonly property real trH: spec[1] * width
    readonly property real brH: spec[2] * width
    readonly property real blH: spec[3] * width
    readonly property real tlV: spec[4] * height
    readonly property real trV: spec[5] * height
    readonly property real brV: spec[6] * height
    readonly property real blV: spec[7] * height

    Shape {
        anchors.fill: parent
        // CurveRenderer antialiases in the shader rather than relying on
        // multisampling, which the Iris 640 would otherwise pay for on every
        // blob on screen.
        preferredRendererType: Shape.CurveRenderer
        asynchronous: false

        ShapePath {
            fillColor: root.fillColor
            strokeColor: root.strokeColor
            strokeWidth: root.strokeWidth
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin

            startX: root.tlH
            startY: 0

            PathArc {
                x: root.width;  y: root.trV
                radiusX: root.trH; radiusY: root.trV
                direction: PathArc.Clockwise
            }
            PathArc {
                x: root.width - root.brH; y: root.height
                radiusX: root.brH; radiusY: root.brV
                direction: PathArc.Clockwise
            }
            PathArc {
                x: 0; y: root.height - root.blV
                radiusX: root.blH; radiusY: root.blV
                direction: PathArc.Clockwise
            }
            PathArc {
                x: root.tlH; y: 0
                radiusX: root.tlH; radiusY: root.tlV
                direction: PathArc.Clockwise
            }
        }
    }
}
