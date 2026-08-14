// VpnStatusIndicator.qml — live NordVPN / kill-switch state.
//
// The DATA side is unchanged plumbing: it still polls /tmp/vpn-status.json every
// 2s (written by vpn/nord-monitor.sh) and still keeps the previous state if it
// catches a partial write. Only the presentation is skinned.
//
// Visually this was a green pill with an emoji shield, sitting at the right end
// of the selector bar. The skin moves it into the bottom-left status block on
// the grid backdrop and reduces it to what the mockup shows: a row of signal
// bars and one line of mono meta text. Per the palette rule, green appears here
// ONLY as live/connected status — it is one of the two places in the whole skin
// allowed to use it.

import QtQuick
import Quickshell
import Quickshell.Io
import "root:/"

Item {
    id: indicator

    required property var nav

    property bool vpnConnected: false
    property string vpnStatus: "Checking..."
    property string vpnCountry: "United Kingdom"
    property string vpnCity: "London"
    property string vpnProtocol: "NORDLYNX"
    property bool vpnKillswitch: true
    property int vpnLatency: 0

    implicitWidth: row.implicitWidth
    implicitHeight: row.implicitHeight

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

    Row {
        id: row
        spacing: Theme.sf(24)

        // Latency as a four-bar signal meter. The mockup draws four bars with
        // only the tallest lit; here the number LIT tracks real latency, so the
        // meter carries information instead of being decoration.
        Row {
            anchors.verticalCenter: parent.verticalCenter
            spacing: Theme.sf(6)

            Repeater {
                model: 4
                delegate: Rectangle {
                    anchors.bottom: parent.bottom
                    width: Theme.sf(7)
                    height: Theme.sf(10 + index * 6)

                    // 0 bars when down; otherwise fewer bars the worse the
                    // latency. nord-monitor.sh rotates off a node above 150ms,
                    // so that is the bottom of the useful range.
                    readonly property int bars: {
                        if (!indicator.vpnConnected) return 0
                        const ms = indicator.vpnLatency
                        if (ms <= 0) return 4
                        if (ms < 60) return 4
                        if (ms < 110) return 3
                        if (ms < 150) return 2
                        return 1
                    }

                    color: index < bars
                        ? (index === bars - 1 ? Theme.green : Qt.rgba(0.925, 0.906, 0.863, 0.45))
                        : Qt.rgba(0.925, 0.906, 0.863, 0.14)

                    Behavior on color { ColorAnimation { duration: 250 } }
                }
            }
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: {
                if (!indicator.vpnConnected)
                    return indicator.vpnKillswitch
                        ? "VPN DOWN · TRAFFIC BLOCKED"
                        : "VPN DOWN · UNPROTECTED"

                let s = "VPN " + (indicator.vpnCity ? indicator.vpnCity.toUpperCase()
                                                    : indicator.vpnCountry.toUpperCase())
                s += " · " + indicator.vpnProtocol.toUpperCase()
                if (indicator.vpnLatency > 0) s += " · " + indicator.vpnLatency + "MS"
                return s
            }
            // Amber, not red, when down: red is not in this palette at all, and
            // amber is already the kill-switch accent in the mockup's overlay.
            color: indicator.vpnConnected
                ? Qt.rgba(0.925, 0.906, 0.863, 0.30)
                : Theme.amber
            font.family: Theme.fontMono
            font.pixelSize: Theme.s(Theme.fsMetaSmall)
            font.letterSpacing: Theme.sf(5)

            // Only pulses when something is actually wrong.
            SequentialAnimation on opacity {
                running: !indicator.vpnConnected
                loops: Animation.Infinite
                NumberAnimation { from: 1.0; to: 0.35; duration: 700; easing.type: Easing.InOutQuad }
                NumberAnimation { from: 0.35; to: 1.0; duration: 700; easing.type: Easing.InOutQuad }
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        // Unchanged: jump to the Util workspace for VPN management.
        onClicked: {
            indicator.nav.switchWorkspace(3)
            indicator.nav.returnToBar()
        }
    }
}
