// LaunchRipple.qml — the app-launch ripple animation.
//
// Pure liquid glass ripple expanding outward when launching an app,
// without any full-screen blocking overlay or text banner.

import QtQuick
import "root:/"

Item {
    id: ripple

    property string appName: ""
    property real originX: width / 2
    property real originY: height / 2

    // Pure transparent ground — lets the underlying shell remain visible
    Item {
        x: ripple.originX - width / 2
        y: ripple.originY - height / 2
        width: Theme.sf(900)
        height: Theme.sf(900)

        // Multiple staggered organic ripple rings
        Repeater {
            model: 3

            delegate: Blob {
                anchors.centerIn: parent
                width: parent.width
                height: parent.height
                shapeIndex: (index * 4) % 12
                fillColor: "transparent"
                strokeColor: index === 0
                    ? Qt.rgba(0.925, 0.906, 0.863, 0.75)
                    : (index === 1 ? Qt.rgba(0.831, 0.773, 0.663, 0.55)
                                   : Qt.rgba(0.741, 0.718, 0.420, 0.35))
                strokeWidth: Theme.sf(index === 0 ? 3.5 : 2.5)

                transformOrigin: Item.Center

                SequentialAnimation on scale {
                    running: ripple.visible
                    loops: Animation.Infinite
                    PauseAnimation { duration: index * Theme.rippleStagger }
                    NumberAnimation {
                        from: 0.30; to: 2.6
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
                        from: 0.85; to: 0.0
                        duration: Theme.durRipple
                        easing.type: Easing.Bezier
                        easing.bezierCurve: [0.16, 1.0, 0.30, 1.0, 1.0, 1.0]
                    }
                }
            }
        }
    }
}
