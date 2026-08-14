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

    // Everything below scales from the bar's own height, so the bar can be
    // resized from the single implicitHeight in shell.qml without any of the
    // bubble/icon/spacing numbers drifting out of proportion.
    readonly property real bubbleSize: Math.round(height * 0.6667)   // 300 -> 200
    readonly property real iconSize: Math.round(bubbleSize * 0.5)    // 200 -> 100
    readonly property real bubbleSpacing: Math.round(bubbleSize * 0.32) // 200 -> 64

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

    // Live TV Clock on left
    Item {
        id: clockBlock
        anchors.left: parent.left
        anchors.leftMargin: Math.round(bar.bubbleSpacing * 0.8)
        anchors.verticalCenter: parent.verticalCenter
        height: Math.round(bar.height * 0.42)
        width: clockColumn.implicitWidth

        property string currentTime: "00:00"
        property string currentDate: ""

        Timer {
            interval: 1000
            running: true
            repeat: true
            triggeredOnStart: true
            onTriggered: {
                const now = new Date()
                clockBlock.currentTime = Qt.formatTime(now, "hh:mm")
                clockBlock.currentDate = Qt.formatDate(now, "ddd, d MMM")
            }
        }

        Column {
            id: clockColumn
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2

            Text {
                text: clockBlock.currentTime
                color: "#F5F5F0"
                font.pixelSize: Math.round(bar.height * 0.16)
                font.bold: true
            }

            Text {
                text: clockBlock.currentDate
                color: "#A0A090"
                font.pixelSize: Math.round(bar.height * 0.09)
            }
        }
    }

    // Workspace icon bubbles (Centered)
    Row {
        anchors.centerIn: parent
        spacing: bar.bubbleSpacing

        Repeater {
            model: nav.workspaces
            delegate: Item {
                id: tabItem
                readonly property bool active: modelData.id === nav.activeWorkspace

                width: Math.round(bar.bubbleSize * 1.1)
                height: Math.round(bar.bubbleSize * 1.1)

                // Circular icon bubble (vessel)
                Rectangle {
                    id: bubble
                    anchors.centerIn: parent
                    width: bar.bubbleSize
                    height: bar.bubbleSize
                    radius: bar.bubbleSize / 2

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
                        radius: bar.bubbleSize / 2 - 4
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
                        width: bar.iconSize
                        height: bar.iconSize
                        source: "../icons/" + modelData.key + ".svg"
                        // Rasterise at 2x so the SVG stays crisp at TV distance
                        sourceSize.width: bar.iconSize * 2
                        sourceSize.height: bar.iconSize * 2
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

    // Live NordVPN & Kill Switch Indicator on right
    VpnStatusIndicator {
        id: vpnIndicator
        anchors.right: parent.right
        anchors.rightMargin: Math.round(bar.bubbleSpacing * 0.8)
        anchors.verticalCenter: parent.verticalCenter
        nav: bar.nav
    }
}
