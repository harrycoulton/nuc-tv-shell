// Tile.qml — T-012: basic functional tile. No glass material or focus
// animation yet (that's T-024/T-026) — plain rounded rect + label.

import QtQuick

Rectangle {
    id: tile

    property string label: ""
    property bool focused: false

    // Sized for this machine's real panel (3840x2160 @ scale 1 — confirmed
    // via `hyprctl monitors`), not the spec's assumed 1080p. CLAUDE.md's
    // "200-300px wide on 1080p" guidance means roughly double that in real
    // pixels here for the same physical/couch-distance size — 2026-08-13.
    width: 480
    height: 380
    radius: 28
    color: "#1A1A18"
    border.width: focused ? 3 : 1
    border.color: focused ? "#BDB76B" : "#333333"
    scale: focused ? 1.05 : 1.0

    Behavior on scale { NumberAnimation { duration: 120 } }
    Behavior on border.color { ColorAnimation { duration: 120 } }

    // Icon placeholder — real icons come later (T-026)
    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: 56
        width: 120
        height: 120
        radius: width / 2
        color: tile.focused ? "#BDB76B" : "#4ADE80"
        opacity: 0.6
    }

    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 40
        text: tile.label
        color: "#F5F5F0"
        font.pixelSize: 32
    }
}
