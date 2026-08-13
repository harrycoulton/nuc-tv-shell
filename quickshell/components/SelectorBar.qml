// SelectorBar.qml — T-011 / T-024: workspace selector bar.
// Top-anchored layer-shell surface with large circular glass icon bubbles
// for each of the 6 workspaces, sized for 4K TV / couch viewing without text.
//
// Keyboard navigation: Left/Right switches workspace, Down enters grid/content.
// Touchpad/mouse: Clicking any bubble jumps straight to that workspace and refocuses the bar.

import QtQuick

Rectangle {
    id: bar

    required property var nav

    anchors.fill: parent
    color: "#121210"

    // Subtle bottom border line to separate bar from workspace content
    Rectangle {
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        height: 2
        color: "#262622"
    }

    MouseArea {
        // Catches clicks on the bar background (between/around bubbles)
        anchors.fill: parent
        onClicked: nav.returnToBar()
    }

    Row {
        anchors.centerIn: parent
        spacing: 64

        Repeater {
            model: nav.workspaces
            delegate: Item {
                id: tabItem
                readonly property bool active: modelData.id === nav.activeWorkspace

                width: 220
                height: 220

                // Circular icon bubble (vessel)
                Rectangle {
                    id: bubble
                    anchors.centerIn: parent
                    width: 200
                    height: 200
                    radius: 100

                    // Dune / Liquid Glass palette: active vs inactive
                    color: tabItem.active ? "#2A2A20" : "#1A1A17"
                    border.width: tabItem.active ? 3.5 : 2
                    border.color: tabItem.active ? "#BDB76B" : "#383832"
                    scale: tabItem.active ? 1.08 : 1.0

                    Behavior on scale {
                        NumberAnimation { duration: 180; easing.type: Easing.OutQuad }
                    }
                    Behavior on color {
                        ColorAnimation { duration: 180 }
                    }
                    Behavior on border.color {
                        ColorAnimation { duration: 180 }
                    }

                    // Subtle inner glow for active bubble
                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 4
                        radius: 96
                        color: "transparent"
                        border.width: 2
                        border.color: tabItem.active ? "#4ADE80" : "transparent"
                        opacity: tabItem.active ? 0.35 : 0.0

                        Behavior on opacity {
                            NumberAnimation { duration: 180 }
                        }
                    }

                    Image {
                        anchors.centerIn: parent
                        width: 100
                        height: 100
                        source: "../icons/" + modelData.key + ".svg"
                        sourceSize.width: 200
                        sourceSize.height: 200
                        opacity: tabItem.active ? 1.0 : 0.42
                        smooth: true

                        Behavior on opacity {
                            NumberAnimation { duration: 180 }
                        }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        nav.switchWorkspace(modelData.id)
                        nav.returnToBar()
                    }
                }
            }
        }
    }
}
