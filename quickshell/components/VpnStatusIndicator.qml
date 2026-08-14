// VpnStatusIndicator.qml — Live NordVPN & Kill Switch status indicator for the top bar
// Sized and styled for TV / 10-foot viewing with real-time updates from /tmp/vpn-status.json

import QtQuick
import Quickshell
import Quickshell.Io

Rectangle {
    id: indicator

    required property var nav

    property bool vpnConnected: false
    property string vpnStatus: "Checking..."
    property string vpnCountry: "United Kingdom"
    property string vpnCity: "London"
    property string vpnProtocol: "NORDLYNX"
    property bool vpnKillswitch: true
    property int vpnLatency: 0

    FileView {
        id: vpnStatusFile
        path: "/tmp/vpn-status.json"
        onLoaded: {
            try {
                const data = JSON.parse(text())
                indicator.vpnConnected = !!data.connected
                indicator.vpnStatus = data.status || (data.connected ? "Connected" : "Disconnected")
                indicator.vpnCountry = data.country || "United Kingdom"
                indicator.vpnCity = data.city || ""
                indicator.vpnProtocol = data.protocol || "NORDLYNX"
                indicator.vpnKillswitch = !!data.killswitch
                indicator.vpnLatency = data.latency_ms || 0
            } catch (e) {
                // Keep previous state on partial write
            }
        }
    }

    Timer {
        interval: 2000
        running: true
        repeat: true
        onTriggered: vpnStatusFile.reload()
    }

    Component.onCompleted: vpnStatusFile.reload()

    height: Math.round(parent.height * 0.42)
    width: contentRow.implicitWidth + Math.round(height * 0.6)
    radius: height / 2

    // Dune / Liquid Glass palette
    color: vpnConnected ? "#1A241B" : "#2B1616"
    border.width: 2
    border.color: vpnConnected ? (vpnKillswitch ? "#4ADE80" : "#BDB76B") : "#EF4444"

    Behavior on color { ColorAnimation { duration: 250 } }
    Behavior on border.color { ColorAnimation { duration: 250 } }

    // Subtle glow backing
    Rectangle {
        anchors.fill: parent
        anchors.margins: 2
        radius: parent.radius - 2
        color: "transparent"
        border.width: 1.5
        border.color: indicator.vpnConnected ? "#4ADE80" : "#EF4444"
        opacity: indicator.vpnConnected ? 0.25 : 0.4
    }

    Row {
        id: contentRow
        anchors.centerIn: parent
        spacing: Math.round(indicator.height * 0.2)

        // Status indicator dot
        Rectangle {
            id: statusDot
            anchors.verticalCenter: parent.verticalCenter
            width: Math.round(indicator.height * 0.26)
            height: width
            radius: width / 2
            color: indicator.vpnConnected ? "#4ADE80" : "#EF4444"

            SequentialAnimation on opacity {
                running: !indicator.vpnConnected
                loops: Animation.Infinite
                NumberAnimation { from: 1.0; to: 0.3; duration: 600; easing.type: Easing.InOutQuad }
                NumberAnimation { from: 0.3; to: 1.0; duration: 600; easing.type: Easing.InOutQuad }
            }
        }

        // VPN icon
        Image {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.round(indicator.height * 0.45)
            height: width
            source: indicator.vpnConnected ? "../icons/nordvpn.svg" : "../icons/vpn-disconnect.svg"
            sourceSize.width: width * 2
            sourceSize.height: height * 2
            smooth: true
            opacity: 0.9
        }

        // Status text details
        Column {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2

            Row {
                spacing: 6
                Text {
                    text: indicator.vpnConnected 
                          ? (indicator.vpnCity ? ("VPN: " + indicator.vpnCity) : "VPN CONNECTED")
                          : "VPN DISCONNECTED"
                    color: indicator.vpnConnected ? "#F5F5F0" : "#FFAAAA"
                    font.pixelSize: Math.round(indicator.height * 0.30)
                    font.bold: true
                }

                Text {
                    visible: indicator.vpnKillswitch
                    text: "🛡️"
                    font.pixelSize: Math.round(indicator.height * 0.24)
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            Text {
                text: {
                    if (indicator.vpnConnected) {
                        let info = indicator.vpnProtocol
                        if (indicator.vpnLatency > 0) info += " • " + indicator.vpnLatency + "ms"
                        if (indicator.vpnKillswitch) info += " • Kill Switch ON"
                        return info
                    } else {
                        return indicator.vpnKillswitch ? "Traffic Blocked (Kill Switch)" : "Protected Mode Disabled"
                    }
                }
                color: indicator.vpnConnected ? "#94A3B8" : "#FCA5A5"
                font.pixelSize: Math.round(indicator.height * 0.22)
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            // Jump to Util workspace for VPN management
            nav.switchWorkspace(3)
            nav.returnToBar()
        }
    }
}
