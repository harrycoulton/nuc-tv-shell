// TerminalWorkspace.qml — liquid glass reveal & materialization overlay for terminal panes.
//
// Staggered liquid glass sweep across the 3 terminal panes on Workspace 5:
//   - Pane 0: Main left terminal
//   - Pane 1: Top-right terminal (ASCII Blinking Eye)
//   - Pane 2: Bottom-right terminal (System / CLI)
//
// Sweeps the thick-glass refractive rim and milky lift across each pane during
// workspace enter/exit, matching the tile and bubble materialization model.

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
                stagger: Theme.revealStagger * 1.5
                inDuration: Theme.revealIn
                outStagger: Theme.revealOutStagger
                outDuration: Theme.revealOut
            }

            // Directional reveal drift along direction of travel
            readonly property real revealDriftX:
                (1.0 - reveal.progress) * Theme.sf(36) * (root.nav && root.nav.dissolveDirection >= 0 ? -1.0 : 1.0)

            transform: Translate {
                x: paneItem.revealDriftX
            }

            // Liquid droplet expansion: expanding real geometry sweeps the glass rim
            readonly property real curW: Math.max(4, Math.round(width * (0.15 + 0.85 * Math.pow(reveal.progress, 0.75))))
            readonly property real curH: Math.max(4, Math.round(height * (0.15 + 0.85 * Math.pow(reveal.progress, 0.75))))

            // Glass reveal wave container
            Item {
                anchors.centerIn: parent
                width: paneItem.curW
                height: paneItem.curH
                // Sweeps across the pane and clears to transparent at rest (progress -> 1.0)
                visible: reveal.progress < 0.999

                // Thick liquid glass material sweep
                LiquidGlass {
                    anchors.fill: parent
                    source: root.backdropSource
                    globalX: paneItem.x + paneItem.revealDriftX + (paneItem.width - width) / 2
                    globalY: paneItem.y + (paneItem.height - height) / 2
                    rootWidth: root.width
                    rootHeight: root.height

                    glassPreset: "surface"
                    cornerRadius: Theme.sf(16)
                    roundingPower: 2.2

                    // Milky lift and strong rim during sweep, settling to clear
                    adaptiveBoost: 0.24 + 0.20 * (1.0 - reveal.progress)
                    fresnelStrength: 1.80
                    specularStrength: 1.50
                    glassOpacity: Math.min(1.0, (1.0 - Math.pow(reveal.progress, 3.0)) * 1.6)
                    tintColor: Qt.rgba(0.741, 0.718, 0.420, 0.18 * (1.0 - reveal.progress))
                }

                // Prismatic / golden glowing perimeter rim during sweep
                Rectangle {
                    anchors.fill: parent
                    radius: Theme.sf(16)
                    color: "transparent"
                    border.width: 2.0
                    border.color: Qt.rgba(0.88, 0.84, 0.48, (1.0 - reveal.progress) * 0.85)
                    opacity: 1.0 - reveal.progress
                }
            }
        }
    }
}
