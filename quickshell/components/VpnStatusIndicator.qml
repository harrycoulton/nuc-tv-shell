// VpnStatusIndicator.qml — live NordVPN / kill-switch state, in full.
//
// The DATA side moved to NavigationController on 2026-08-16 (T-024). There are
// two VPN readouts now — this one and the dot on the selector bar's pill — and
// each keeping its own FileView meant polling the same file twice a second for
// the same answer. `nav` polls once; both read it. See nav's vpn* properties for
// the partial-write rule.
//
// This is the FULL readout: bars, city, protocol, latency, and the kill-switch
// wording when it is down. The bar's dot is the at-a-glance version and exists
// because this block is not drawn on the terminal workspaces or over a running
// app, which is most of the time the TV is actually on.
//
// Visually this was a green pill with an emoji shield, sitting at the right end
// of the selector bar. The skin moves it into the bottom-left status block on
// the grid backdrop and reduces it to what the mockup shows: a row of signal
// bars and one line of mono meta text. Per the palette rule, green appears here
// ONLY as live/connected status — it is one of the two places in the whole skin
// allowed to use it.

import QtQuick
import Quickshell
import "root:/"

Item {
    id: indicator

    required property var nav

    readonly property bool vpnConnected: nav ? nav.vpnConnected : false
    readonly property string vpnCountry: nav ? nav.vpnCountry : "United Kingdom"
    readonly property string vpnCity: nav ? nav.vpnCity : ""
    readonly property string vpnProtocol: nav ? nav.vpnProtocol : "NORDLYNX"
    readonly property bool vpnKillswitch: nav ? nav.vpnKillswitch : true
    readonly property int vpnLatency: nav ? nav.vpnLatency : 0

    implicitWidth: row.implicitWidth
    implicitHeight: row.implicitHeight

    Row {
        id: row
        anchors.right: parent.right
        spacing: Theme.sf(24)

        // ---- Latency as a four-bar signal meter ----
        //
        // How many bars are LIT is decided ONCE, here, rather than inside each
        // delegate: the old version recomputed the identical expression four
        // times over, once per bar, and any future change to the bands had four
        // places to stay in step.
        //
        // ---- The bands ----
        //
        // Calibrated 2026-08-16 against what this link actually does: 30
        // consecutive pings through the UK NordLynx tunnel measured 30.7-40.9ms,
        // so "healthy" here is the low 30s and the bands are placed around
        // that. They are deliberately generous at the top — a VPN that is
        // behaving should read as full strength, not as three bars out of four,
        // or the meter cries wolf every time the TV is switched on.
        //
        // ⚠ Note the `ms <= 0` case is NOT four bars. It used to be, and that
        // was the meter asserting a perfect connection out of no data at all.
        // Unknown latency now reads as two bars in the dimmed colour — enough
        // to say "connected", not enough to claim a measurement we do not have.
        readonly property int bars: {
            if (!indicator.vpnConnected) return 0
            const ms = indicator.vpnLatency
            if (ms <= 0) return 2          // connected, latency unknown
            if (ms <= 60) return 4
            if (ms <= 110) return 3
            if (ms <= 180) return 2
            return 1
        }
        readonly property bool latencyKnown:
            indicator.vpnConnected && indicator.vpnLatency > 0

        Row {
            id: meter
            anchors.verticalCenter: parent.verticalCenter
            spacing: Theme.sf(8)

            // The tallest bar. Fixed so the bars can be bottom-aligned by
            // position rather than by anchor: a Row positions its children and
            // anchoring inside a positioner is unsupported, so `anchors.bottom`
            // — which is what this used to do — is not something to rely on.
            readonly property real maxBarHeight: Theme.sf(50)
            height: maxBarHeight

            Repeater {
                model: 4

                delegate: Rectangle {
                    required property int index

                    width: Theme.sf(14)
                    height: Theme.sf(20 + index * 10)
                    // Bottom-aligned by arithmetic, so the meter reads as a
                    // rising staircase instead of a falling one.
                    y: meter.maxBarHeight - height
                    radius: Theme.sf(3)

                    readonly property bool lit: index < row.bars

                    // ---- Colour follows QUALITY, not position ----
                    //
                    // This used to green the topmost LIT bar, whichever it was.
                    // On a bad link that lights exactly one bar, so the meter
                    // rendered a single GREEN bar to say "this connection is
                    // terrible" — verified on hardware 2026-08-16 at 350ms.
                    // Green is the palette's live/good signal and it cannot be
                    // the colour of a warning.
                    //
                    // Now: full strength tips green, the middle is bone, and a
                    // single bar is amber. Amber rather than red — red is not
                    // in this palette, which is the same call the text below
                    // makes when the VPN is down.
                    color: !lit
                        ? Qt.rgba(0.831, 0.773, 0.663, 0.20)
                        : (!row.latencyKnown
                            // Lit but bone: connected, and making no claim
                            // about quality we have not measured.
                            ? Qt.rgba(0.831, 0.773, 0.663, 0.45)
                            : (row.bars <= 1
                                ? Theme.amber
                                : (row.bars >= 4 && index === row.bars - 1
                                    ? Theme.green
                                    : Qt.rgba(0.831, 0.773, 0.663, 0.65))))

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
            // Amber, not red, when down: red is not in this palette.
            color: indicator.vpnConnected
                ? Qt.rgba(0.831, 0.773, 0.663, 0.65)
                : Theme.amber
            font.family: Theme.fontVpn
            font.pixelSize: Theme.s(Theme.fsMeta)
            font.letterSpacing: Theme.sf(6)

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
        // Jump to the Util workspace for VPN management.
        //
        // This was `switchWorkspace(3)` — a literal, written when Util WAS
        // workspace 3. The 2026-08-15 reorder made 3 the Gaming workspace and
        // nothing failed loudly: clicking the VPN readout just quietly opened
        // the wrong page. Resolve the id from the stable key instead, and do
        // nothing if there is no util workspace rather than guessing.
        onClicked: {
            // By ROLE, not by key (T-080): this means "wherever the settings
            // page lives", so renaming the util workspace cannot break it. It
            // was already burnt once by a literal switchWorkspace(3).
            if (indicator.nav.switchToRole("settings") > 0) indicator.nav.returnToBar()
        }
    }
}
