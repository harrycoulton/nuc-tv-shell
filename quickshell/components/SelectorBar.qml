// SelectorBar.qml — T-011: basic workspace selector bar.
// Embedded region within shell.qml's single root surface (see shell.qml's
// header comment for why this isn't its own PanelWindow, deviating from the
// ticket text). No glass material or animation yet (T-024).

import QtQuick

Rectangle {
    id: bar

    required property var nav

    height: 70
    color: "#1A1A18"

    Row {
        anchors.centerIn: parent
        spacing: 64

        Repeater {
            // nav.workspaces is config.json's list, already in id order (1-6)
            model: nav.workspaces
            delegate: Column {
                spacing: 4
                readonly property bool active: modelData.id === nav.activeWorkspace

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: modelData.label
                    color: active ? "#BDB76B" : "#F5F5F0"
                    font.pixelSize: 20
                    font.bold: active
                }
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 40
                    height: 3
                    radius: 1.5
                    color: "#BDB76B"
                    visible: active
                }
            }
        }
    }
}
