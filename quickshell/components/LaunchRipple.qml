// LaunchRipple.qml — the app-launch overlay.
//
// Replaces the flat "Opening..." card. Per the mockup: two blob rings scaling
// 0.35 -> 2.4 over 1.4s with a 280ms stagger, over a soft glass blob carrying
// the app's name.
//
// This still does the same JOB as the thing it replaces, which is the part that
// matters: it covers the grid from the moment Enter is pressed until the app's
// window actually maps. Without it the user pressed Enter and got bare Hyprland
// desktop for as long as the app took to start — 15-20s for Chromium. So the
// rings are an animation the user asked to keep, but the opaque ground beneath
// them is load-bearing and must not be made transparent.

import QtQuick
import "root:/"

Item {
    id: ripple

    property string appName: ""

    // Opaque ground. See above — this is not decoration.
    Rectangle {
        anchors.fill: parent
        color: Theme.bg
    }

    // Halftone keeps the flat ground from reading as a dead framebuffer during
    // a long Chromium start.
    Halftone {
        anchors.fill: parent
        variant: "frame"
    }

    Item {
        anchors.centerIn: parent
        width: Theme.sf(900)
        height: Theme.sf(900)

        // Two rings, staggered. Each is a blob outline rather than a circle —
        // same shape language as everything else.
        Repeater {
            model: 2

            delegate: Blob {
                anchors.centerIn: parent
                width: parent.width
                height: parent.height
                shapeIndex: index === 0 ? 0 : 7
                fillColor: "transparent"
                strokeColor: index === 0
                    ? Qt.rgba(0.831, 0.773, 0.663, 0.70)
                    : Qt.rgba(0.741, 0.718, 0.420, 0.50)
                strokeWidth: Theme.sf(index === 0 ? 4 : 3)

                transformOrigin: Item.Center

                SequentialAnimation on scale {
                    running: ripple.visible
                    loops: Animation.Infinite
                    PauseAnimation { duration: index * Theme.rippleStagger }
                    NumberAnimation {
                        from: Theme.rippleFrom; to: Theme.rippleTo
                        duration: Theme.durRipple
                        easing.type: Easing.Bezier
                        easing.bezierCurve: [0.16, 1.0, 0.30, 1.0, 1.0, 1.0]
                    }
                }

                SequentialAnimation on opacity {
                    running: ripple.visible
                    loops: Animation.Infinite
                    PauseAnimation { duration: index * Theme.rippleStagger }
                    NumberAnimation {
                        from: 0.9; to: 0.0
                        duration: Theme.durRipple
                        easing.type: Easing.Bezier
                        easing.bezierCurve: [0.16, 1.0, 0.30, 1.0, 1.0, 1.0]
                    }
                }
            }
        }
    }

    // Glass body under the label.
    Blob {
        anchors.centerIn: parent
        width: Theme.sf(900)
        height: Theme.sf(520)
        shapeIndex: 4
        fillColor: Qt.rgba(0.831, 0.773, 0.663, 0.10)
        strokeColor: Qt.rgba(0.831, 0.773, 0.663, 0.40)
        strokeWidth: 1
    }

    Text {
        anchors.centerIn: parent
        text: "LAUNCHING " + ripple.appName.toUpperCase()
        color: Theme.bone
        font.family: Theme.fontMono
        font.pixelSize: Theme.s(38)
        font.letterSpacing: Theme.sf(11)
    }
}
