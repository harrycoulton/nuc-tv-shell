// TerminalWorkspace.qml — liquid glass droplet reveal & dissolve materialization for terminal panes.
//
// In-place liquid droplet expansion across the 3 terminal panes on Workspace 5:
//   - Pane 0: Main left terminal
//   - Pane 1: Top-right terminal (ASCII Blinking Eye)
//   - Pane 2: Bottom-right terminal (System / CLI)
//
// Pure in-place expansion matching the Tile and Bubble materialization model (NO sliding):
// As real width/height expands outward from a droplet seed (12% -> 100%), the refractive
// SDF rim and chromatic fringes sweep across each pane region.

import QtQuick
import QtQuick.Effects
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

            // In-place liquid droplet expansion: expanding real geometry sweeps the glass rim
            readonly property real revealedW: Math.max(4, Math.round(width * (0.12 + 0.88 * Math.pow(reveal.progress, 0.75))))
            readonly property real revealedH: Math.max(4, Math.round(height * (0.12 + 0.88 * Math.pow(reveal.progress, 0.75))))

            // Expanding liquid glass droplet container (in-place, centered)
            Item {
                id: dropletBody
                anchors.centerIn: parent
                width: paneItem.revealedW
                height: paneItem.revealedH
                // Sweeps across the pane during transition and clears to transparent once fully open (progress -> 1.0)
                visible: reveal.progress < 0.999
                opacity: Math.min(1.0, reveal.progress * 3.0)

                // Thick liquid glass material sweep
                LiquidGlass {
                    anchors.fill: parent
                    source: root.backdropSource
                    globalX: paneItem.x + (paneItem.width - width) / 2
                    globalY: paneItem.y + (paneItem.height - height) / 2
                    rootWidth: root.width
                    rootHeight: root.height

                    glassPreset: "surface"
                    cornerRadius: Theme.sf(20)
                    roundingPower: 2.2

                    // Elevated milky lift while expanding, settling to crisp resting glass
                    adaptiveBoost: 0.20 + 0.20 * (1.0 - reveal.progress)
                    fresnelStrength: 1.85
                    specularStrength: 1.55
                    glassOpacity: Math.min(1.0, (1.0 - Math.pow(reveal.progress, 3.5)) * 1.5)
                    tintColor: Qt.rgba(0.741, 0.718, 0.420, 0.20 * (1.0 - reveal.progress))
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
