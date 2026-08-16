// SignalBars.qml — Wi-Fi strength as four ascending bars.
//
// Replaces the bare "97%" the network list used to print in the value column.
// A percentage is a number you have to read and then convert into a judgement;
// from a sofa, across a 1440p panel, the only question is "is this one strong
// enough" and a shape answers that without being read.
//
// Deliberately NOT a new visual idiom: bars are the one signal metaphor
// everybody already owns, and the fill colours come from the shell's palette
// so it still belongs to the skin.

import QtQuick
import "root:/"

Item {
    id: bars

    // 0..100. Anything outside is clamped rather than rejected — nmcli has
    // been seen to report an empty signal field for a hidden network.
    property int strength: 0

    property color activeColor: Theme.khakiLight
    property color idleColor: Qt.rgba(0.831, 0.773, 0.663, 0.18)

    implicitWidth: Theme.sf(52)
    implicitHeight: Theme.sf(38)

    readonly property int clamped: Math.max(0, Math.min(100, strength))

    Repeater {
        model: 4

        delegate: Rectangle {
            required property int index

            // Positioned arithmetically rather than in a Row, because the bars
            // are bottom-aligned at four different heights and a positioner
            // would only manage one axis anyway.
            readonly property real barW: bars.width * 0.17
            readonly property real gap: (bars.width - 4 * barW) / 3

            width: barW
            height: bars.height * (0.32 + 0.2267 * index)
            x: index * (barW + gap)
            y: bars.height - height
            radius: width / 2.4

            // A bar lights once the strength clears its quarter. 35% therefore
            // shows one bar, which is the honest reading — the old text said
            // "35%" and looked identical to "95%" at a glance.
            color: bars.clamped >= (index + 1) * 20 ? bars.activeColor : bars.idleColor

            Behavior on color { ColorAnimation { duration: Theme.durIcon } }
        }
    }
}
