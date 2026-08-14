// PCTaskbar.qml — TV-scale Floating App Dock for Workspace 5 & 6.
//
// Shows open applications as interactive glass pills, provides quick focus
// switching, window closing, and a direct "+ APPS" launcher button.
// Follows Dune/Liquid-Glass design language: #ECE7DC bone cream, #0B0D0B dark glass surface.

import QtQuick
import "root:/"

Item {
    id: root
    required property var nav

    anchors.fill: parent

    // Floating Glass Dock Bar
    Rectangle {
        id: dockPill
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 16
        height: 68
        width: Math.min(parent.width - 80, contentRow.implicitWidth + 36)
        radius: 34

        color: Qt.rgba(0.043, 0.051, 0.043, 0.92)
        border.width: 1
        border.color: Qt.rgba(0.925, 0.906, 0.863, 0.22)

        Behavior on width { NumberAnimation { duration: 200; easing.type: Easing.OutQuad } }

        Row {
            id: contentRow
            anchors.centerIn: parent
            spacing: 12

            // "+ APPS" Launcher Button
            Rectangle {
                id: launchButton
                height: 50
                width: launchRow.implicitWidth + 28
                radius: 25
                anchors.verticalCenter: parent.verticalCenter
                color: launchMouse.containsMouse ? Theme.khaki : Qt.rgba(0.925, 0.906, 0.863, 0.10)
                border.width: 1
                border.color: launchMouse.containsMouse ? Theme.khakiLight : Qt.rgba(0.925, 0.906, 0.863, 0.25)

                Behavior on color { ColorAnimation { duration: 120 } }
                Behavior on border.color { ColorAnimation { duration: 120 } }

                Row {
                    id: launchRow
                    anchors.centerIn: parent
                    spacing: 8

                    Text {
                        text: "+"
                        color: launchMouse.containsMouse ? Theme.ink : Theme.khaki
                        font.family: Theme.fontMono
                        font.pixelSize: 22
                        font.bold: true
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                        text: "ROFI"
                        color: launchMouse.containsMouse ? Theme.ink : Theme.bone
                        font.family: Theme.fontPrimary
                        font.pixelSize: 18
                        font.weight: Font.Bold
                        font.letterSpacing: 2
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                MouseArea {
                    id: launchMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.nav.launchAppLauncher()
                }
            }

            // Divider
            Rectangle {
                width: 1
                height: 32
                anchors.verticalCenter: parent.verticalCenter
                color: Qt.rgba(0.925, 0.906, 0.863, 0.18)
                visible: root.nav && root.nav.openApps.length > 0
            }

            // Open App Pills
            Repeater {
                model: root.nav ? root.nav.openApps.length : 0

                delegate: Rectangle {
                    id: pill
                    required property int index
                    readonly property var appData: (root.nav && index >= 0 && index < root.nav.openApps.length)
                        ? root.nav.openApps[index] : null

                    readonly property bool isFocused: root.nav && appData
                        && root.nav.focusedAppAddress === appData.address

                    visible: !!appData
                    height: 50
                    width: appData ? Math.min(340, pillRow.implicitWidth + 32) : 0
                    radius: 25

                    color: isFocused
                        ? Theme.bone
                        : (pillMouse.containsMouse ? Qt.rgba(0.925, 0.906, 0.863, 0.16) : Qt.rgba(0.925, 0.906, 0.863, 0.07))

                    border.width: 1
                    border.color: isFocused
                        ? Theme.khakiLight
                        : (pillMouse.containsMouse ? Qt.rgba(0.925, 0.906, 0.863, 0.35) : Qt.rgba(0.925, 0.906, 0.863, 0.15))

                    Behavior on color { ColorAnimation { duration: 150 } }
                    Behavior on border.color { ColorAnimation { duration: 150 } }

                    MouseArea {
                        id: pillMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (pill.appData) root.nav.focusApp(pill.appData.address)
                        }
                    }

                    Row {
                        id: pillRow
                        anchors.centerIn: parent
                        spacing: 10

                        // Active Indicator Dot
                        Rectangle {
                            width: 8
                            height: 8
                            radius: 4
                            anchors.verticalCenter: parent.verticalCenter
                            color: pill.isFocused ? Theme.ink : Theme.green
                            visible: pill.isFocused
                        }

                        // App Label
                        Text {
                            id: label
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.min(220, implicitWidth)
                            text: pill.appData ? ((pill.appData.title && pill.appData.title.length > 0) ? pill.appData.title : pill.appData.appClass) : ""
                            color: pill.isFocused ? Theme.ink : Theme.bone
                            font.family: Theme.fontPrimary
                            font.pixelSize: 18
                            font.weight: pill.isFocused ? Font.Bold : Font.Medium
                            elide: Text.ElideRight
                        }

                        // Close (X) button
                        Rectangle {
                            id: closeBtn
                            width: 28
                            height: 28
                            radius: 14
                            anchors.verticalCenter: parent.verticalCenter
                            color: closeMouse.containsMouse ? "#B91C1C" : (pill.isFocused ? Qt.rgba(0.04, 0.05, 0.04, 0.15) : Qt.rgba(0.925, 0.906, 0.863, 0.12))

                            Behavior on color { ColorAnimation { duration: 100 } }

                            Text {
                                anchors.centerIn: parent
                                text: "✕"
                                color: closeMouse.containsMouse ? "#FFFFFF" : (pill.isFocused ? Theme.ink : Theme.bone)
                                font.pixelSize: 14
                                font.bold: true
                            }

                            MouseArea {
                                id: closeMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: (mouse) => {
                                    mouse.accepted = true
                                    if (pill.appData) root.nav.closeApp(pill.appData.address)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
