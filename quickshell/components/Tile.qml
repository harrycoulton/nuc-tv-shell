// Tile.qml — T-012: basic functional tile. No glass material or focus
// animation yet (that's T-024/T-026) — plain rounded rect + label.

import QtQuick

Rectangle {
    id: tile

    property string label: ""
    property bool focused: false
    property string icon: ""

    // Resolution-independent sizing.
    //
    // Every size below is authored against a 2160px-tall reference and then
    // multiplied by uiScale, so the tile keeps the SAME PHYSICAL SIZE on the
    // TV whatever resolution the panel is driven at. Previously these were
    // absolute pixels tuned for 4K, which meant dropping to 1440p made the
    // whole UI ~50% larger relative to the screen and 1080p doubled it.
    //
    // ContentGrid passes this down from the grid surface's real height.
    property real uiScale: 1.0

    width: Math.round(480 * uiScale)
    height: Math.round(420 * uiScale)
    radius: Math.round(28 * uiScale)
    color: "#1A1A18"
    border.width: focused ? Math.max(2, Math.round(3 * uiScale)) : 1
    border.color: focused ? "#BDB76B" : "#333333"
    scale: focused ? 1.05 : 1.0

    Behavior on scale { NumberAnimation { duration: 120 } }
    Behavior on border.color { ColorAnimation { duration: 120 } }

    // Icon enlarged from 144 to 208 (2026-08-14) — the old size read as small
    // and lost against the tile at couch distance.
    Image {
        id: tileIcon
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: Math.round(44 * tile.uiScale)
        width: Math.round(208 * tile.uiScale)
        height: Math.round(208 * tile.uiScale)
        source: tile.icon ? ("../icons/" + tile.icon + ".svg") : ""
        // Rasterise at 2x the drawn size so SVGs stay crisp.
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
        anchors.bottomMargin: Math.round(38 * tile.uiScale)
        text: tile.label
        color: "#F5F5F0"
        font.pixelSize: Math.round(34 * tile.uiScale)
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: tile.clicked()
    }
}
