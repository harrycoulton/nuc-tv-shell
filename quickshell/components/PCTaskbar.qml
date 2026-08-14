// PCTaskbar.qml — Interactive Floating App Dock & Manager for Workspace 6 (PC / Apps).
//
// Provides full interactive control:
// - "+ LAUNCH APP" button to summon Rofi
// - Click pill to Focus / Switch to window
// - "━" button to Minimize a window (parks it on special:minimized)
// - "✕" button to Gracefully Close window
// - Minimized tray at the right end: dim italic pills, click to bring back.
//   Minimize without this is a one-way trip — nothing else in the shell ever
//   looks at the special:minimized workspace.
// Follows Dune/Liquid-Glass styling: #D4C5A9 warm desert cream, #0B0D0B dark glass surface.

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
        anchors.bottomMargin: 18
        height: 72
        width: Math.min(parent.width - 60, contentRow.implicitWidth + 40)
        radius: 36

        color: Qt.rgba(0.043, 0.051, 0.043, 0.94)
        border.width: 1.5
        border.color: Qt.rgba(0.831, 0.773, 0.663, 0.25)

        Behavior on width { NumberAnimation { duration: 180; easing.type: Easing.OutQuad } }

        Row {
            id: contentRow
            anchors.centerIn: parent
            spacing: 14

            // "+ APPS" / Launcher Button
            Rectangle {
                id: launchButton
                height: 52
                width: launchRow.implicitWidth + 30
                radius: 26
                anchors.verticalCenter: parent.verticalCenter
                color: launchMouse.containsMouse ? Theme.khaki : Qt.rgba(0.831, 0.773, 0.663, 0.12)
                border.width: 1.5
                border.color: launchMouse.containsMouse ? Theme.khakiLight : Qt.rgba(0.831, 0.773, 0.663, 0.30)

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
                        font.pixelSize: 24
                        font.bold: true
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                        text: "LAUNCH APP"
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
                    onClicked: {
                        console.log("Dock: + LAUNCH APP clicked")
                        root.nav.launchAppLauncher()
                    }
                }
            }

            // Divider
            Rectangle {
                width: 1
                height: 36
                anchors.verticalCenter: parent.verticalCenter
                color: Qt.rgba(0.831, 0.773, 0.663, 0.20)
                visible: root.nav && root.nav.openApps.length > 0
            }

            // Open App Window Pills
            Repeater {
                model: root.nav ? root.nav.openApps.length : 0

                delegate: Rectangle {
                    id: pill
                    required property int index
                    readonly property var appData: (root.nav && index >= 0 && index < root.nav.openApps.length)
                        ? root.nav.openApps[index] : null

                    readonly property bool isFocused: appData && (appData.isFocused || root.nav.focusedAppAddress === appData.address)

                    visible: !!appData
                    height: 52
                    width: appData ? Math.min(380, pillRow.implicitWidth + 28) : 0
                    radius: 26

                    color: isFocused
                        ? Theme.bone
                        : (pillMouse.containsMouse ? Qt.rgba(0.831, 0.773, 0.663, 0.18) : Qt.rgba(0.831, 0.773, 0.663, 0.08))

                    border.width: 1.5
                    border.color: isFocused
                        ? Theme.khakiLight
                        : (pillMouse.containsMouse ? Qt.rgba(0.831, 0.773, 0.663, 0.40) : Qt.rgba(0.831, 0.773, 0.663, 0.18))

                    Behavior on color { ColorAnimation { duration: 140 } }
                    Behavior on border.color { ColorAnimation { duration: 140 } }

                    // Main Pill Focus Click Area
                    MouseArea {
                        id: pillMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (pill.appData) {
                                console.log("Dock: app pill clicked -> focus", pill.appData.address)
                                root.nav.focusApp(pill.appData.address)
                            }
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

                        // App Title
                        Text {
                            id: label
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.min(200, implicitWidth)
                            text: pill.appData ? (pill.appData.title || pill.appData.appClass || "App") : ""
                            color: pill.isFocused ? Theme.ink : Theme.bone
                            font.family: Theme.fontPrimary
                            font.pixelSize: 18
                            font.weight: pill.isFocused ? Font.Bold : Font.Medium
                            elide: Text.ElideRight
                        }

                        // Minimize / Float Button (━)
                        Rectangle {
                            id: minBtn
                            width: 30
                            height: 30
                            radius: 15
                            anchors.verticalCenter: parent.verticalCenter
                            color: minMouse.containsMouse
                                ? (pill.isFocused ? Qt.rgba(0.04, 0.05, 0.04, 0.35) : Qt.rgba(0.831, 0.773, 0.663, 0.30))
                                : (pill.isFocused ? Qt.rgba(0.04, 0.05, 0.04, 0.15) : Qt.rgba(0.831, 0.773, 0.663, 0.12))

                            Behavior on color { ColorAnimation { duration: 100 } }

                            Text {
                                anchors.centerIn: parent
                                text: "━"
                                color: pill.isFocused ? Theme.ink : Theme.bone
                                font.pixelSize: 11
                                font.bold: true
                            }

                            MouseArea {
                                id: minMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: (mouse) => {
                                    mouse.accepted = true
                                    if (pill.appData) {
                                        console.log("Dock: minimize/toggle clicked for", pill.appData.address)
                                        root.nav.minimizeApp(pill.appData.address)
                                    }
                                }
                            }
                        }

                        // Close Button (✕)
                        Rectangle {
                            id: closeBtn
                            width: 30
                            height: 30
                            radius: 15
                            anchors.verticalCenter: parent.verticalCenter
                            color: closeMouse.containsMouse
                                ? "#B91C1C"
                                : (pill.isFocused ? Qt.rgba(0.04, 0.05, 0.04, 0.15) : Qt.rgba(0.831, 0.773, 0.663, 0.12))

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
                                    if (pill.appData) {
                                        console.log("Dock: close clicked for", pill.appData.address)
                                        root.nav.closeApp(pill.appData.address)
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Divider before the minimized tray
            Rectangle {
                width: 1
                height: 36
                anchors.verticalCenter: parent.verticalCenter
                color: Qt.rgba(0.831, 0.773, 0.663, 0.20)
                visible: root.nav && root.nav.minimizedApps.length > 0
            }

            // Minimized Window Tray
            // Parked windows live on the special:minimized workspace and appear on
            // no other surface in the shell — this tray is the only way back, so
            // it is not optional chrome.
            Repeater {
                model: root.nav ? root.nav.minimizedApps.length : 0

                delegate: Rectangle {
                    id: minPill
                    required property int index
                    readonly property var appData: (root.nav && index >= 0 && index < root.nav.minimizedApps.length)
                        ? root.nav.minimizedApps[index] : null

                    visible: !!appData
                    height: 52
                    width: appData ? Math.min(320, minPillRow.implicitWidth + 28) : 0
                    radius: 26

                    // Deliberately flatter and dimmer than a live pill — a parked
                    // window should not read as "running on this screen".
                    color: minPillMouse.containsMouse
                        ? Qt.rgba(0.831, 0.773, 0.663, 0.16)
                        : "transparent"
                    border.width: 1.5
                    border.color: minPillMouse.containsMouse
                        ? Qt.rgba(0.831, 0.773, 0.663, 0.40)
                        : Qt.rgba(0.831, 0.773, 0.663, 0.22)

                    Behavior on color { ColorAnimation { duration: 140 } }
                    Behavior on border.color { ColorAnimation { duration: 140 } }

                    MouseArea {
                        id: minPillMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (minPill.appData) {
                                console.log("Dock: restoring minimized window", minPill.appData.address)
                                root.nav.restoreApp(minPill.appData.address)
                            }
                        }
                    }

                    Row {
                        id: minPillRow
                        anchors.centerIn: parent
                        spacing: 10

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "▲"
                            color: Theme.bone
                            opacity: 0.7
                            font.pixelSize: 12
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.min(200, implicitWidth)
                            text: minPill.appData ? (minPill.appData.title || minPill.appData.appClass || "App") : ""
                            color: Theme.bone
                            opacity: 0.7
                            font.family: Theme.fontPrimary
                            font.pixelSize: 18
                            font.weight: Font.Medium
                            font.italic: true
                            elide: Text.ElideRight
                        }

                        Rectangle {
                            width: 30
                            height: 30
                            radius: 15
                            anchors.verticalCenter: parent.verticalCenter
                            color: minCloseMouse.containsMouse ? "#B91C1C" : Qt.rgba(0.831, 0.773, 0.663, 0.12)

                            Behavior on color { ColorAnimation { duration: 100 } }

                            Text {
                                anchors.centerIn: parent
                                text: "✕"
                                color: minCloseMouse.containsMouse ? "#FFFFFF" : Theme.bone
                                font.pixelSize: 14
                                font.bold: true
                            }

                            MouseArea {
                                id: minCloseMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: (mouse) => {
                                    mouse.accepted = true
                                    if (minPill.appData) {
                                        console.log("Dock: close clicked for minimized", minPill.appData.address)
                                        root.nav.closeApp(minPill.appData.address)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
