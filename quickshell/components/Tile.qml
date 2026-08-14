// Tile.qml — T-012: basic functional tile. No glass material or focus
// animation yet (that's T-024/T-026) — plain rounded rect + label.
//
// SIZING: this component defines NO absolute pixel sizes. Its width/height are
// set by ContentGrid from the space actually available, and everything inside
// is a fraction of that height. So the tile adapts to any resolution and any
// number of tiles without a single magic number, and there is no reference
// resolution to keep in sync.

import QtQuick

Rectangle {
    id: tile

    property string label: ""
    property bool focused: false
    property string icon: ""

    // --- proportions, all relative to the tile's own height ---
    readonly property real iconFraction: 0.56   // icon is 56% of tile height
    readonly property real labelFraction: 0.085 // label text size
    readonly property real padFraction: 0.075   // inner padding

    radius: height * 0.07
    color: "#1A1A18"
    border.width: focused ? Math.max(2, height * 0.007) : 1
    border.color: focused ? "#BDB76B" : "#333333"
    scale: focused ? 1.05 : 1.0

    Behavior on scale { NumberAnimation { duration: 120 } }
    Behavior on border.color { ColorAnimation { duration: 120 } }

    Image {
        id: tileIcon
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: tile.height * tile.padFraction
        width: tile.height * tile.iconFraction
        height: width
        source: tile.icon ? ("../icons/" + tile.icon + ".svg") : ""
        // Rasterise at 2x the drawn size so SVGs stay crisp when the tile grows.
        sourceSize.width: width * 2
        sourceSize.height: height * 2
        fillMode: Image.PreserveAspectFit
        smooth: true
        opacity: tile.focused ? 1.0 : 0.72

        Behavior on opacity { NumberAnimation { duration: 120 } }
    }

    signal clicked()

    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: tile.height * tile.padFraction
        width: tile.width * 0.88
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
        text: tile.label
        color: "#F5F5F0"
        font.pixelSize: tile.height * tile.labelFraction
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: tile.clicked()
    }
}
