// Tile.qml — T-012: basic functional tile. No glass material or focus
// animation yet (that's T-024/T-026) — plain rounded rect + label.

import QtQuick

Rectangle {
    id: tile

    property string label: ""
    property bool focused: false

    width: 250
    height: 200
    radius: 16
    color: "#1A1A18"
    border.width: focused ? 2 : 1
    border.color: focused ? "#BDB76B" : "#333333"
    scale: focused ? 1.05 : 1.0

    Behavior on scale { NumberAnimation { duration: 120 } }
    Behavior on border.color { ColorAnimation { duration: 120 } }

    // Icon placeholder — real icons come later (T-026)
    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: 28
        width: 64
        height: 64
        radius: width / 2
        color: tile.focused ? "#BDB76B" : "#4ADE80"
        opacity: 0.6
    }

    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 24
        text: tile.label
        color: "#F5F5F0"
        font.pixelSize: 18
    }
}
