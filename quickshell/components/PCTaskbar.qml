// PCTaskbar.qml — bottom strip for workspace 6 (PC), lists windows currently
// open there so you can switch between them without going back to the
// launcher grid first. Mouse-only (no keyboard grab) — matches CLAUDE.md's
// "ws6 is mouse-driven via the Rii i8 touchpad" spec.
//
// Backed by NavigationController.openApps, which is rebuilt from live
// Hyprland IPC state rather than tracked incrementally, so it also picks up
// windows that ended up on ws6 some other way (e.g. leftovers from testing).

import QtQuick

Rectangle {
    id: root
    required property var nav

    height: 88
    color: "#121210"

    Rectangle {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: 2
        color: "#262622"
    }

    Row {
        anchors.centerIn: parent
        spacing: 16

        Repeater {
            // Index-based model, deliberately NOT `model: root.nav.openApps`
            // with `modelData` in the delegate — confirmed via live testing
            // 2026-08-13 that a Repeater bound directly to a plain JS array
            // can leave delegates showing a stale snapshot after the array
            // is reassigned (openApps gets a brand new array on every
            // refresh). A pill kept showing an address that no longer
            // existed in openApps, so every click on it failed to find a
            // match — and the repeated failed clicks were what eventually
            // landed on a different, freshly-reflowed pill and closed the
            // wrong window. Reading root.nav.openApps[index] live on every
            // access can't go stale the same way.
            model: root.nav ? root.nav.openApps.length : 0

            delegate: Rectangle {
                id: pill
                required property int index
                readonly property var appData: (root.nav && index >= 0 && index < root.nav.openApps.length)
                    ? root.nav.openApps[index] : null

                readonly property bool isFocused: root.nav && appData
                    && root.nav.state === "app_running"
                    && root.nav.focusedAppAddress === appData.address

                visible: !!appData
                width: appData ? Math.min(320, label.implicitWidth + closeButton.width + 64) : 0
                height: 60
                radius: 30
                color: isFocused ? "#2A2A20" : "#1A1A17"
                border.width: isFocused ? 2.5 : 1.5
                border.color: isFocused ? "#BDB76B" : "#383832"

                Behavior on color { ColorAnimation { duration: 140 } }
                Behavior on border.color { ColorAnimation { duration: 140 } }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onPressed: console.log("pill pressed, index:", pill.index, "appData:", JSON.stringify(pill.appData))
                    onClicked: {
                        if (pill.appData) root.nav.toggleApp(pill.appData.address)
                        else console.log("pill clicked but appData is null, index:", pill.index)
                    }
                }

                Row {
                    anchors.centerIn: parent
                    spacing: 10

                    // Close (X) — to the left of the title, per spec. Must be
                    // declared AFTER the full-pill MouseArea above: in QML,
                    // later siblings paint on top and win hit-testing for
                    // overlapping areas, so this is what makes the X actually
                    // clickable instead of the full-pill area swallowing
                    // every click first.
                    Rectangle {
                        id: closeButton
                        width: 38
                        height: 38
                        radius: 19
                        anchors.verticalCenter: parent.verticalCenter
                        color: closeArea.containsMouse ? "#4A2323" : "transparent"

                        Behavior on color { ColorAnimation { duration: 100 } }

                        Text {
                            anchors.centerIn: parent
                            text: "✕"
                            color: closeArea.containsMouse ? "#F5A0A0" : "#8E8E82"
                            font.pixelSize: 19
                        }

                        MouseArea {
                            id: closeArea
                            anchors.fill: parent
                            anchors.margins: -4
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onPressed: console.log("close X pressed, index:", pill.index, "appData:", JSON.stringify(pill.appData))
                            onClicked: (mouse) => {
                                mouse.accepted = true
                                if (pill.appData) root.nav.closeApp(pill.appData.address)
                                else console.log("close X clicked but appData is null, index:", pill.index)
                            }
                        }
                    }

                    Text {
                        id: label
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(320 - closeButton.width - 64, implicitWidth)
                        text: pill.appData ? ((pill.appData.title && pill.appData.title.length > 0) ? pill.appData.title : pill.appData.appClass) : ""
                        color: isFocused ? "#FFFFFF" : "#D8D8CC"
                        font.pixelSize: 18
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }
                }
            }
        }

        // Empty-state hint — only shows while nothing's open yet.
        Text {
            visible: !root.nav || root.nav.openApps.length === 0
            text: "No apps open on this workspace yet"
            color: "#6E6E64"
            font.pixelSize: 17
            anchors.verticalCenter: parent.verticalCenter
        }
    }
}
