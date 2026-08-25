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

    // Direction of travel passed from ContentGrid (1.0 = moving right, -1.0 = moving left)
    property real dissolveDirection: 1.0

    // ---- Materialise / dematerialise ----
    // Set by ContentGrid from the page transition. `revealIndex` is this tile's
    // place in the stagger queue.
    property bool revealed: true
    property int revealIndex: 0

    GlassReveal {
        id: reveal
        revealed: tile.revealed
        index: tile.revealIndex
        stagger: Theme.revealStagger
        inDuration: Theme.revealIn
        outStagger: Theme.revealOutStagger
        outDuration: Theme.revealOut
    }

    // The blob's REAL size, sweeping outward from a small droplet seed (12%)
    // to full size (100%). As real width/height expands, the refractive bezel
    // and chromatic rim sweep across the full tile area — this sweep IS the
    // liquid glass materialise effect. See docs/GLASS.md.
    readonly property real blobSize: Math.round(height * blobFraction)
    readonly property real revealedBlobSize:
        Math.max(4, Math.round(blobSize * (0.12 + 0.88 * Math.pow(reveal.progress, 0.75))))

    // Directional drift along the direction of travel during page transition
    readonly property real revealDriftX:
        (1.0 - reveal.progress) * Theme.sf(40) * (tile.dissolveDirection >= 0 ? -1.0 : 1.0)

    // Lift and scale on focus, over the skin's shared curve.
    property real lift: focused ? Theme.sf(Theme.gridSelectedLift) : 0

    transform: Translate {
        x: tile.revealDriftX
        y: tile.lift
    }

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
        width: tile.revealedBlobSize
        height: tile.revealedBlobSize
        // Opaque immediately once materialising starts so the sweeping glass
        // rim is optically visible rather than hidden behind an alpha fade.
        opacity: Math.min(1.0, reveal.progress * 3.0)

        // ---- Glass body, clipped to the blob ----
        Item {
            anchors.fill: parent
            visible: !tile.focused

            layer.enabled: true
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: blobMask
            }

            // The real material — hyprglass's model, sampling the shared
            // blurred backdrop.
            LiquidGlass {
                anchors.fill: parent
                visible: tile.backdropSource !== null
                source: tile.backdropSource
                globalX: tile.globalX
                globalY: tile.globalY
                rootWidth: tile.rootWidth
                rootHeight: tile.rootHeight
                glassPreset: "tile"

                cornerRadius: width * 0.48
                roundingPower: 2.2

                // Elevated milky lift while expanding, settling to crisp resting glass
                adaptiveBoost: 0.16 + 0.16 * (1.0 - reveal.progress)
                glassOpacity: Math.min(1.0, reveal.progress * 1.4)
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
        //
        // ---- Asymmetric timing, on purpose ----
        // The glass body above disappears the INSTANT this tile is focused
        // (`visible: !tile.focused`), while this outline used to take the full
        // 550ms tile curve to fade. So for a third of a second the tile was an
        // empty ring with the droplet landing inside it — "a brief outline of
        // the droplet", which is what the user saw. Leaving is now quick enough
        // to go with the body; arriving keeps the slow curve, because there the
        // outline is settling in behind a droplet that is flying away.
        Blob {
            anchors.fill: parent
            shapeIndex: tile.shapeIndex
            fillColor: "transparent"
            strokeColor: tile.focused ? "transparent" : Qt.rgba(0.925, 0.906, 0.863, 0.28)
            strokeWidth: Math.max(1, Theme.sf(2))

            Behavior on strokeColor {
                ColorAnimation { duration: tile.focused ? 90 : Theme.durTile }
            }
        }

        // ---- The app's own icon ----
        //
        // Mono SVGs with fill="#D4C5A9" (Theme.bone) baked in — same white
        // used by the selector bar icons (2026-08-16).
        Image {
            id: appIcon
            anchors.centerIn: parent
            // 0.52 of the blob, up from 0.42 (user's call, 2026-08-15). These
            // are real app logos at TV distance, and the blob grew around them
            // twice without the icon following.
            width: Math.round(parent.width * 0.52)
            height: width
            // Through Theme.iconFor (T-083), so a tile icon can be any file in
            // quickshell/icons/ — including the PNGs under icons/skin/ — and not
            // only a bare name that must resolve to icons/<name>.svg. That
            // restriction is why the settings page could offer workspaces every
            // scanned icon and tiles only a subset of them.
            //
            // Bare names still work: iconFor("kodi") is "icons/kodi.svg", which
            // is exactly what this line used to build by hand.
            source: tile.icon ? Qt.resolvedUrl("../" + Theme.iconFor(tile.icon)) : ""
            sourceSize.width: width * 2
            sourceSize.height: height * 2
            fillMode: Image.PreserveAspectFit
            smooth: true
            visible: status === Image.Ready

            // Late, so the glass body forms first and the icon then resolves
            // inside it. Arriving together reads as one flat card fading in.
            opacity: reveal.lateProgress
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
