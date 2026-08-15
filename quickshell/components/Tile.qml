// Tile.qml — a blob tile.
//
// Skinned to design/SKIN-CONTEXT.md. The tile is no longer a rounded rectangle
// with a label under it; it is an organic blob of glass with the app's icon at
// its centre, and each tile in a grid gets a DIFFERENT blob from Theme.blobs.
//
// Two things here are easy to mistake for omissions and are neither:
//
//   - There is no label. The handoff doc sets `tileLabels: false` and drops the
//     workspace title/count header with it. The app icons carry identification.
//   - When focused, the glass fill and border go fully TRANSPARENT. That is not
//     the tile disappearing — the grid's mercury body is directly behind it, so
//     the mercury becomes the tile's fill. If you restore a focus border here
//     you will be drawing a ring around the mercury and the effect collapses.
//
// SIZING: still defines no absolute pixels. ContentGrid sets width/height and
// everything inside derives from those, so the tile adapts to any resolution
// and any tile count. Unchanged from before the skin.

import QtQuick
import QtQuick.Effects
import "root:/"

Item {
    id: tile

    property string label: ""
    property bool focused: false
    property string icon: ""

    // Which blob this tile wears. ContentGrid passes the tile's index so
    // neighbours never share a shape.
    property int shapeIndex: 0

    // Smaller blobs (the apps launcher) use a tighter fraction than the
    // standard grids.
    property real blobFraction: Theme.gridBlobFraction

    // Live backdrop texture source & screen geometry for glass refraction
    property var backdropSource: null
    property real globalX: 0
    property real globalY: 0
    property real rootWidth: 1920
    property real rootHeight: 1080

    signal clicked()

    readonly property real blobSize: Math.round(height * blobFraction)

    // Lift and scale on focus, over the skin's shared curve.
    //
    // Driven through an animatable `lift` property rather than putting the
    // conditional straight in a Translate: a Behavior can only attach to a
    // property, and a ternary inside the transform would snap instead of
    // easing.
    property real lift: focused ? Theme.sf(Theme.gridSelectedLift) : 0

    transform: Translate { y: tile.lift }

    scale: focused ? Theme.gridSelectedScale : 1.0

    Behavior on lift {
        NumberAnimation {
            duration: Theme.durTile
            easing.type: Easing.Bezier
            easing.bezierCurve: [0.22, 1.0, 0.28, 1.0, 1.0, 1.0]
        }
    }
    Behavior on scale {
        NumberAnimation {
            duration: Theme.durTile
            easing.type: Easing.Bezier
            easing.bezierCurve: [0.22, 1.0, 0.28, 1.0, 1.0, 1.0]
        }
    }

    Item {
        id: blobArea
        anchors.centerIn: parent
        width: tile.blobSize
        height: tile.blobSize

        // ---- Glass body, clipped to the blob ----
        //
        // The glass shader and the halftone are drawn into a rectangle and then
        // masked by the blob shape, rather than trying to texture the Shape
        // itself — QML's Shape can fill with a colour or a gradient but not
        // with a tiled image, and the halftone has to be inside the blob edge
        // or it reads as a square of dots sitting behind a round tile.
        Item {
            anchors.fill: parent
            visible: !tile.focused

            layer.enabled: true
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: blobMask
            }

            // Real Liquid Glass surface sampling the live backdrop
            GlassSurface {
                anchors.fill: parent
                visible: tile.backdropSource !== null
                source: tile.backdropSource
                globalX: tile.globalX
                globalY: tile.globalY
                rootWidth: tile.rootWidth
                rootHeight: tile.rootHeight
                refraction: 0.15
                chroma: 0.24
                fresnel: 0.60
                specular: 0.40
                dim: 0.18
            }

            // Fallback gradient if no backdrop source is bound
            Rectangle {
                anchors.fill: parent
                visible: tile.backdropSource === null
                gradient: Gradient {
                    GradientStop { position: 0.0; color: Qt.rgba(0.831, 0.773, 0.663, 0.22) }
                    GradientStop { position: 0.55; color: Qt.rgba(0.831, 0.773, 0.663, 0.10) }
                    GradientStop { position: 1.0; color: Qt.rgba(0.027, 0.035, 0.031, 0.52) }
                }
            }

            Halftone {
                anchors.fill: parent
                variant: "tile"
            }
        }

        // Mask source for the above. Rendered white into its own layer and
        // never drawn directly.
        Blob {
            id: blobMask
            anchors.fill: parent
            shapeIndex: tile.shapeIndex
            fillColor: "white"
            visible: false
            layer.enabled: true
        }

        // ---- Edge ----
        // Hairline only, and gone entirely when focused so the mercury reads as
        // the fill rather than as something sitting inside a ring.
        Blob {
            anchors.fill: parent
            shapeIndex: tile.shapeIndex
            fillColor: "transparent"
            strokeColor: tile.focused ? "transparent" : Qt.rgba(0.925, 0.906, 0.863, 0.28)
            strokeWidth: Math.max(1, Theme.sf(2))

            Behavior on strokeColor { ColorAnimation { duration: Theme.durTile } }
        }

        // ---- The app's own icon ----
        //
        // The mockup shows a centred placeholder blob here and says outright
        // that the real icon comes from the app. These are real logos, so they
        // are drawn as-is rather than tinted — unlike the selector icons, which
        // ARE masks and do get tinted.
        Image {
            id: appIcon
            anchors.centerIn: parent
            width: Math.round(parent.width * 0.42)
            height: width
            source: tile.icon ? Qt.resolvedUrl("../icons/" + tile.icon + ".svg") : ""
            sourceSize.width: width * 2
            sourceSize.height: height * 2
            fillMode: Image.PreserveAspectFit
            smooth: true
            visible: status === Image.Ready
        }

        // Fallback for a tile whose icon is missing: the mockup's placeholder
        // core, so the tile still reads as a tile instead of as an empty blob.
        Blob {
            anchors.centerIn: parent
            width: Math.round(parent.width * 0.42)
            height: width
            shapeIndex: tile.shapeIndex + 3
            visible: appIcon.status !== Image.Ready
            fillColor: tile.focused ? Qt.rgba(0.039, 0.047, 0.043, 0.88)
                                    : Qt.rgba(0.925, 0.906, 0.863, 0.36)
        }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: tile.clicked()
    }
}
