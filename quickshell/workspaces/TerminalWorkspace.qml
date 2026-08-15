// TerminalWorkspace.qml — liquid glass droplet reveal & dissolve materialization for terminal panes.
//
// In-place liquid droplet expansion across the 3 terminal panes on Workspace 5:
//   - Pane 0: Main left terminal
//   - Pane 1: Top-right terminal (ASCII Blinking Eye)
//   - Pane 2: Bottom-right terminal (System / CLI)
//
// Pure in-place expansion matching the Tile and Bubble materialization model (NO sliding):
// As real width/height expands outward from a droplet seed (12% -> 100%), the glowing
// liquid rim and milky lift sweep across each pane region at 60fps with zero GPU lag.

import QtQuick
import "root:/"
import "../components"

Item {
    id: root

    property var nav: null
    property var backdropSource: null

    readonly property real gapOut: Theme.sf(20)
    readonly property real gapIn: Theme.sf(24)
    readonly property real topOffset: Theme.sf(Theme.barDimmedBottom) + gapOut
    readonly property real areaWidth: width - 2 * gapOut
    readonly property real areaHeight: height - topOffset - gapOut
    readonly property real paneW: (areaWidth - gapIn) / 2
    readonly property real paneHHalf: (areaHeight - gapIn) / 2

    readonly property var paneDefs: [
        { id: 0, x: gapOut, y: topOffset, w: paneW, h: areaHeight },
        { id: 1, x: gapOut + paneW + gapIn, y: topOffset, w: paneW, h: paneHHalf },
        { id: 2, x: gapOut + paneW + gapIn, y: topOffset + paneHHalf + gapIn, w: paneW, h: paneHHalf }
    ]

    Repeater {
        model: root.paneDefs

        delegate: Item {
            id: paneItem

            x: modelData.x
            y: modelData.y
            width: modelData.w
            height: modelData.h

            readonly property int paneIndex: index

            GlassReveal {
                id: reveal
                revealed: root.nav ? root.nav.pageRevealed : true
                index: paneItem.paneIndex
                stagger: Theme.revealStagger
                inDuration: Theme.revealIn
                outStagger: Theme.revealOutStagger
                outDuration: Theme.revealOut
            }

            // In-place liquid droplet expansion: expanding real geometry
            readonly property real revealedW: Math.max(4, Math.round(width * (0.12 + 0.88 * Math.pow(reveal.progress, 0.75))))
            readonly property real revealedH: Math.max(4, Math.round(height * (0.12 + 0.88 * Math.pow(reveal.progress, 0.75))))

            // Expanding liquid glass droplet container (in-place, centered)
            Item {
                id: dropletBody
                anchors.centerIn: parent
                width: paneItem.revealedW
                height: paneItem.revealedH
                visible: reveal.progress < 0.999
                opacity: Math.min(1.0, reveal.progress * 3.0)

                // Liquid glass milky lift fill during sweep
                Rectangle {
                    anchors.fill: parent
                    radius: Theme.sf(20)
                    gradient: Gradient {
                        orientation: Gradient.Vertical
                        GradientStop { position: 0.0; color: Qt.rgba(0.831, 0.773, 0.663, 0.25 * (1.0 - reveal.progress)) }
                        GradientStop { position: 0.55; color: Qt.rgba(0.741, 0.718, 0.420, 0.14 * (1.0 - reveal.progress)) }
                        GradientStop { position: 1.0; color: Qt.rgba(0.027, 0.035, 0.031, 0.45 * (1.0 - reveal.progress)) }
                    }
                }

                // Glowing perimeter liquid rim during expansion
                Rectangle {
                    anchors.fill: parent
                    radius: Theme.sf(20)
                    color: "transparent"
                    border.width: 2.0
                    border.color: Qt.rgba(0.88, 0.84, 0.48, (1.0 - reveal.progress) * 0.90)
                    opacity: 1.0 - reveal.progress
                }
            }
        }
    }
}
