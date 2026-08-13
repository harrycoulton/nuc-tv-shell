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
            model: root.nav ? root.nav.openApps : []

            delegate: Rectangle {
                id: pill
                readonly property bool isFocused: root.nav
                    && root.nav.state === "app_running"
                    && root.nav.focusedAppAddress === modelData.address

                width: Math.min(320, label.implicitWidth + 56)
                height: 60
                radius: 30
                color: isFocused ? "#2A2A20" : "#1A1A17"
                border.width: isFocused ? 2.5 : 1.5
                border.color: isFocused ? "#BDB76B" : "#383832"

                Behavior on color { ColorAnimation { duration: 140 } }
                Behavior on border.color { ColorAnimation { duration: 140 } }

                Text {
                    id: label
                    anchors.centerIn: parent
                    width: pill.width - 56
                    text: (modelData.title && modelData.title.length > 0) ? modelData.title : modelData.appClass
                    color: isFocused ? "#FFFFFF" : "#D8D8CC"
                    font.pixelSize: 18
                    font.weight: Font.DemiBold
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.nav.focusApp(modelData.address)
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
