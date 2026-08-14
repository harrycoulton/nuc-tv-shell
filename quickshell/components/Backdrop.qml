// Backdrop.qml — the shell's wallpaper, as one reusable piece.
//
// Two surfaces draw it and they must not drift apart:
//   - ContentGrid, full screen, behind the tiles on the grid workspaces
//   - the bar surface, as a short strip, on the terminal workspaces where the
//     panes occupy everything below the bar's reserved zone and the strip above
//     them would otherwise be bare compositor background
//
// The strip is the reason `composeWidth`/`composeHeight` exist. It must render
// the TOP SLICE of the same full-screen composition — the sky of the dune photo
// — not a whole photo squeezed into 179px. So the image is always laid out at
// the size the photo is composed for, and the item clips.
//
// Structure is deliberately flat: a photograph and an even scrim, nothing else.
// The layered version this replaced (near-black plate over the top third, image
// confined to the lower 62%, horizon line, breathing green bloom, drifting haze)
// read on the actual TV as a black half with a green smear through it, and its
// animations repainted the whole surface every frame.

import QtQuick
import "root:/"

Item {
    id: backdrop

    // Absolute path or file:// URL. Empty renders as the flat background.
    property string source: ""

    // The size the photograph is composed for. Defaults to this item's own
    // size, which is what a full-screen instance wants; a clipped strip sets
    // these to the full screen so its slice lines up with the full-screen draw.
    property real composeWidth: width
    property real composeHeight: height

    clip: true

    Rectangle {
        anchors.fill: parent
        color: Theme.bg
    }

    Image {
        width: backdrop.composeWidth
        height: backdrop.composeHeight
        source: backdrop.source
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: true
        // Only paint once decoded, so a slow or missing file shows the flat
        // background rather than a white flash.
        visible: status === Image.Ready
        // Decode at the real drawn size — a 4K photo scaled down by Qt without
        // this hint costs a lot of memory on a 16GB box. Both instances point
        // at the same file at the same size, so this is one decode, cached.
        sourceSize.width: backdrop.composeWidth
        sourceSize.height: backdrop.composeHeight
    }

    // Flat, even scrim. Deliberately NOT a gradient: a gradient is what made the
    // old backdrop look like two stitched-together halves. This only exists so
    // bone-coloured tiles and labels stay legible over an arbitrary photograph,
    // so it is as light as it can be and still do that.
    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0.016, 0.020, 0.016, 0.55)
    }
}
