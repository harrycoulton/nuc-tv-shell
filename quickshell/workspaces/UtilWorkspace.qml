// UtilWorkspace.qml — System Utilities & Status (Volume, Audio Output, VPN)
// Sized for 4K TV / couch viewing with large D-Pad and Touchpad friendly controls.

import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root

    property int focusedIndex: 0 // 0: Volume, 1: VPN Reconnect, 2: VPN Disconnect

    // VPN state parsed from /tmp/vpn-status.json
    property bool vpnConnected: false
    property string vpnStatus: "Checking..."
    property string vpnLocation: "United Kingdom"
    property string vpnProtocol: "NORDLYNX"
    property bool vpnKillswitch: true
    property int vpnLatency: 0

    // Volume state
    property int volumePercent: 70
    property bool isMuted: false

    FileView {
        id: vpnStatusFile
        path: "/tmp/vpn-status.json"
        onLoaded: {
            try {
                const data = JSON.parse(text())
                root.vpnConnected = !!data.connected
                root.vpnStatus = data.status || (data.connected ? "Connected" : "Disconnected")
                root.vpnLocation = (data.city && data.country) ? (data.city + ", " + data.country) : (data.country || "United Kingdom")
                root.vpnProtocol = data.protocol || "NORDLYNX"
                root.vpnKillswitch = !!data.killswitch
                root.vpnLatency = data.latency_ms || 0
            } catch (e) {
                // Keep default/previous
            }
        }
    }

    Timer {
        interval: 3000
        running: true
        repeat: true
        onTriggered: {
            vpnStatusFile.reload()
            queryVolume()
        }
    }

    Component.onCompleted: {
        vpnStatusFile.reload()
        queryVolume()
    }

    function queryVolume() {
        volumeQueryProcess.running = true
    }

    function changeVolume(delta) {
        root.volumePercent = Math.max(0, Math.min(100, root.volumePercent + delta))
        volumeSetProcess.command = ["wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", (root.volumePercent / 100).toFixed(2)]
        volumeSetProcess.running = true
    }

    function toggleMute() {
        volumeMuteProcess.running = true
    }

    Process {
        id: volumeQueryProcess
        command: ["sh", "-c", "wpctl get-volume @DEFAULT_AUDIO_SINK@ | awk '{print int($2*100)}'"]
        stdout: SplitParser {
            onRead: data => {
                const val = parseInt(data.trim(), 10)
                if (!isNaN(val)) root.volumePercent = val
            }
        }
    }

    Process {
        id: volumeSetProcess
    }

    Process {
        id: volumeMuteProcess
        command: ["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "toggle"]
        onExited: () => queryVolume()
    }

    Process {
        id: vpnActionProcess
        onExited: () => {
            vpnStatusFile.reload()
        }
    }

    function reconnectUK() {
        root.vpnStatus = "Connecting to UK..."
        vpnActionProcess.command = ["sh", "-c", "nordvpn set killswitch on && nordvpn connect uk"]
        vpnActionProcess.running = true
    }

    function disconnectVPN() {
        root.vpnStatus = "Disconnecting..."
        vpnActionProcess.command = ["sh", "-c", "nordvpn disconnect"]
        vpnActionProcess.running = true
    }

    // Centered Utility Cards Container
    Row {
        anchors.centerIn: parent
        spacing: 64

        // -------------------------------------------------------------
        // CARD 1: Master Audio Volume
        // -------------------------------------------------------------
        Rectangle {
            width: 580
            height: 640
            radius: 36
            color: "#161614"
            border.width: root.focusedIndex === 0 ? 3 : 1
            border.color: root.focusedIndex === 0 ? "#BDB76B" : "#2E2E2A"
            scale: root.focusedIndex === 0 ? 1.02 : 1.0

            Behavior on scale { NumberAnimation { duration: 140 } }
            Behavior on border.color { ColorAnimation { duration: 140 } }

            Column {
                anchors.centerIn: parent
                spacing: 32
                width: parent.width - 80

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "MASTER AUDIO"
                    font.pixelSize: 24
                    font.bold: true
                    font.letterSpacing: 3
                    color: "#A0A090"
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.volumePercent + "%"
                    font.pixelSize: 84
                    font.bold: true
                    color: "#F5F5F0"
                }

                // Volume Bar
                Rectangle {
                    width: parent.width
                    height: 24
                    radius: 12
                    color: "#242420"

                    Rectangle {
                        height: parent.height
                        width: parent.width * (root.volumePercent / 100.0)
                        radius: 12
                        color: "#4ADE80"
                    }
                }

                // Volume +/- and Mute buttons
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 24

                    Rectangle {
                        width: 130
                        height: 72
                        radius: 20
                        color: "#262622"
                        border.width: 1
                        border.color: "#3A3A34"

                        Text {
                            anchors.centerIn: parent
                            text: "- 5%"
                            font.pixelSize: 26
                            font.bold: true
                            color: "#F5F5F0"
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.changeVolume(-5)
                        }
                    }

                    Rectangle {
                        width: 130
                        height: 72
                        radius: 20
                        color: "#262622"
                        border.width: 1
                        border.color: "#3A3A34"

                        Text {
                            anchors.centerIn: parent
                            text: "+ 5%"
                            font.pixelSize: 26
                            font.bold: true
                            color: "#F5F5F0"
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.changeVolume(5)
                        }
                    }

                    Rectangle {
                        width: 130
                        height: 72
                        radius: 20
                        color: "#262622"
                        border.width: 1
                        border.color: "#3A3A34"

                        Text {
                            anchors.centerIn: parent
                            text: "Mute"
                            font.pixelSize: 24
                            font.bold: true
                            color: "#E8A04C"
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.toggleMute()
                        }
                    }
                }
            }
        }

        // -------------------------------------------------------------
        // CARD 2: NordVPN Live Monitor & Controls
        // -------------------------------------------------------------
        Rectangle {
            width: 720
            height: 640
            radius: 36
            color: "#161614"
            border.width: root.focusedIndex >= 1 ? 3 : 1
            border.color: root.focusedIndex >= 1 ? "#BDB76B" : "#2E2E2A"
            scale: root.focusedIndex >= 1 ? 1.02 : 1.0

            Behavior on scale { NumberAnimation { duration: 140 } }
            Behavior on border.color { ColorAnimation { duration: 140 } }

            Column {
                anchors.centerIn: parent
                spacing: 28
                width: parent.width - 80

                // Header & Status Dot
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 16

                    Rectangle {
                        width: 20
                        height: 20
                        radius: 10
                        anchors.verticalCenter: parent.verticalCenter
                        color: root.vpnConnected ? "#4ADE80" : "#EF4444"
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "NORDVPN STATUS"
                        font.pixelSize: 24
                        font.bold: true
                        font.letterSpacing: 3
                        color: "#A0A090"
                    }
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.vpnStatus.toUpperCase()
                    font.pixelSize: 44
                    font.bold: true
                    color: root.vpnConnected ? "#4ADE80" : "#F5F5F0"
                }

                // Info Rows
                Column {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 12
                    width: parent.width

                    Row {
                        spacing: 12
                        Text { text: "Location:"; font.pixelSize: 22; color: "#808078"; width: 140 }
                        Text { text: root.vpnLocation; font.pixelSize: 22; font.bold: true; color: "#F5F5F0" }
                    }
                    Row {
                        spacing: 12
                        Text { text: "Protocol:"; font.pixelSize: 22; color: "#808078"; width: 140 }
                        Text { text: root.vpnProtocol; font.pixelSize: 22; font.bold: true; color: "#F5F5F0" }
                    }
                    Row {
                        spacing: 12
                        Text { text: "Killswitch:"; font.pixelSize: 22; color: "#808078"; width: 140 }
                        Text { text: root.vpnKillswitch ? "ENABLED (Locked)" : "Disabled"; font.pixelSize: 22; font.bold: true; color: root.vpnKillswitch ? "#4ADE80" : "#E8A04C" }
                    }
                    Row {
                        spacing: 12
                        Text { text: "Ping Latency:"; font.pixelSize: 22; color: "#808078"; width: 140 }
                        Text { text: (root.vpnLatency > 0 ? (root.vpnLatency + " ms") : "Measuring..."); font.pixelSize: 22; font.bold: true; color: "#F5F5F0" }
                    }
                }

                // Action Buttons
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 24

                    Rectangle {
                        width: 260
                        height: 72
                        radius: 20
                        color: root.focusedIndex === 1 ? "#2A2A20" : "#242420"
                        border.width: root.focusedIndex === 1 ? 2 : 1
                        border.color: root.focusedIndex === 1 ? "#BDB76B" : "#3A3A34"

                        Text {
                            anchors.centerIn: parent
                            text: "Connect UK"
                            font.pixelSize: 24
                            font.bold: true
                            color: "#4ADE80"
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.reconnectUK()
                        }
                    }

                    Rectangle {
                        width: 260
                        height: 72
                        radius: 20
                        color: root.focusedIndex === 2 ? "#2A2A20" : "#242420"
                        border.width: root.focusedIndex === 2 ? 2 : 1
                        border.color: root.focusedIndex === 2 ? "#BDB76B" : "#3A3A34"

                        Text {
                            anchors.centerIn: parent
                            text: "Direct / Disconnect"
                            font.pixelSize: 24
                            font.bold: true
                            color: "#E8A04C"
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.disconnectVPN()
                        }
                    }
                }
            }
        }
    }
}
