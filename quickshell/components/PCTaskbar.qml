// PCTaskbar.qml — Interactive Floating App Dock & Manager for Workspace 6 (PC / Apps).
//
// Provides full interactive control:
// - "+ LAUNCH APP" button to summon Rofi
// - Click pill to Focus / Switch to window
// - "━" button to Minimize a window (parks it on the shelf, workspace 99)
// - "✕" button to Close that exact instance (SIGTERM to its PID)
// - Minimized tray at the right end: dim italic pills, click to bring back.
//   Minimize without this is a one-way trip — nothing else in the shell ever
//   looks at the shelf workspace.
// Dune/Liquid-Glass styling: #D4C5A9 warm desert cream on real glass. The
// glass is hyprglass's, at the compositor — see dockPill below. Until T-072
// (2026-08-21) this line was only half true: the palette was right and the
// plate was an opaque Rectangle.

import QtQuick
import "root:/"

Item {
    id: root
    required property var nav

    anchors.fill: parent

    // How much surface the dock needs, so the PanelWindow can size itself from
    // this rather than a constant that goes stale whenever the dock is rescaled.
    implicitHeight: dockH + Theme.s(40) * 2

    // ---- Where the dock is actually PAINTED (T-068) ----
    //
    // The surface is the full width of the screen; the dock is a plate floating
    // in the middle of it. shell.qml sizes the input region from these so the
    // click target is the plate and not the whole strip. Exported rather than
    // reached into from outside, because `dockPill.width` is animated and the
    // region has to follow it.
    //
    // These are already in taskbarWindow's coordinate space: this Item fills
    // the window and dockPill is anchored directly inside it.
    readonly property real plateX: dockPill.x
    readonly property real plateY: dockPill.y
    readonly property real plateWidth: dockPill.width
    readonly property real plateHeight: dockPill.height

    // Every size here is authored at 4K and passed through Theme.s(), the same
    // as the rest of the skin, so the dock keeps its proportions at 1080p/1440p/
    // 4K instead of shrinking into a desktop-sized strip on the TV. It was built
    // with raw pixel values and read far too small from the couch.
    readonly property int dockH:   Theme.s(200)
    readonly property int rowH:    Theme.s(150)
    readonly property int btnH:    Theme.s(96)
    readonly property int gap:     Theme.s(34)
    readonly property int fsLabel: Theme.s(46)
    readonly property int fsGlyph: Theme.s(38)

    // Floating Glass Dock Bar
    Rectangle {
        id: dockPill
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Theme.s(40)
        height: root.dockH
        width: Math.min(parent.width - Theme.s(120), contentRow.implicitWidth + Theme.s(80))
        radius: height / 2

        // ---- T-072: the dock is made of glass now ----
        //
        // The user: "the app dock isn't liquid glass like everything else."
        // Correct, and the cause was not a missing effect — it was this fill.
        // It was `Qt.rgba(0.043, 0.051, 0.043, 0.94)`, i.e. 94% opaque.
        //
        // `nuc-tv-shell-taskbar` has been registered with hyprglass since
        // 2026-08-15 (hyprglass.lua, mask_threshold 0.02) exactly as
        // `nuc-tv-shell-bar` is, so the compositor WAS refracting behind this
        // surface the whole time. The dock then painted a near-opaque slab on
        // top of it and threw all of it away. One surface in the shell looked
        // flat, and it was the only one with an opaque plate.
        //
        // So the fix is to get out of the way: the same translucent gradient
        // the selector bar's `pillBody` uses, in its focused values, since the
        // dock is only ever on screen when the PC workspace is. Keep the
        // bottom stop's alpha well above the 0.02 mask threshold or hyprglass
        // stops treating the pill as glass at all.
        //
        // ⚠ Do NOT "fix" this by adding a QML `LiquidGlass` here. That was
        // built first and reverted: LiquidGlass samples the shell's own copy
        // of the WALLPAPER, so over a running app — which is most of what the
        // PC workspace is for — it refracts a wallpaper that is not on screen
        // and reads as a dark slab again. hyprglass refracts what is actually
        // behind the surface, and it costs this shell nothing on an Iris 640.
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(0.831, 0.773, 0.663, 0.075) }
            GradientStop { position: 1.0; color: Qt.rgba(0.027, 0.035, 0.031, 0.46) }
        }
        border.width: 1
        border.color: Qt.rgba(0.831, 0.773, 0.663, 0.17)

        Behavior on width { NumberAnimation { duration: 180; easing.type: Easing.OutQuad } }

        Row {
            id: contentRow
            anchors.centerIn: parent
            spacing: root.gap

            // "+ APPS" / Launcher Button
            Rectangle {
                id: launchButton
                height: root.rowH
                width: launchRow.implicitWidth + Theme.s(60)
                radius: height / 2
                anchors.verticalCenter: parent.verticalCenter

                // ---- T-060: get out of the launcher's way ----
                //
                // This button is what opens rofi, and it used to stay at full
                // strength underneath it — the launcher and the thing that
                // opened it competing for the eye at the same time. It steps
                // back while the launcher is up and returns when it closes.
                //
                // `rofiMaybeUp` is driven by the compositor's own
                // openlayer/closelayer events, so this follows all three ways
                // into rofi, including `Super + D`, which never touches the
                // shell's own launch path.
                opacity: (root.nav && root.nav.rofiMaybeUp) ? 0.32 : 1.0
                Behavior on opacity { NumberAnimation { duration: Theme.durIcon; easing.type: Easing.OutQuad } }

                color: launchMouse.containsMouse ? Theme.khaki : Qt.rgba(0.831, 0.773, 0.663, 0.12)
                border.width: 1.5
                border.color: launchMouse.containsMouse ? Theme.khakiLight : Qt.rgba(0.831, 0.773, 0.663, 0.30)

                Behavior on color { ColorAnimation { duration: 120 } }
                Behavior on border.color { ColorAnimation { duration: 120 } }

                Row {
                    id: launchRow
                    anchors.centerIn: parent
                    spacing: Theme.s(16)

                    Text {
                        text: "+"
                        color: launchMouse.containsMouse ? Theme.ink : Theme.khaki
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.s(50)
                        font.bold: true
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                        text: "LAUNCH APP"
                        color: launchMouse.containsMouse ? Theme.ink : Theme.bone
                        font.family: Theme.fontPrimary
                        font.pixelSize: root.fsLabel
                        font.weight: Font.Bold
                        font.letterSpacing: 2
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                MouseArea {
                    id: launchMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        console.log("Dock: + LAUNCH APP clicked")
                        root.nav.launchAppLauncher()
                    }
                }
            }

            // Divider
            Rectangle {
                width: 1
                height: Theme.s(75)
                anchors.verticalCenter: parent.verticalCenter
                color: Qt.rgba(0.831, 0.773, 0.663, 0.20)
                visible: root.nav && root.nav.openApps.length > 0
            }

            // Open App Window Pills
            Repeater {
                model: root.nav ? root.nav.openApps.length : 0

                delegate: Rectangle {
                    id: pill
                    required property int index
                    readonly property var appData: (root.nav && index >= 0 && index < root.nav.openApps.length)
                        ? root.nav.openApps[index] : null

                    readonly property bool isFocused: appData && (appData.isFocused || root.nav.focusedAppAddress === appData.address)

                    visible: !!appData
                    height: root.rowH
                    width: appData ? Math.min(Theme.s(790), pillRow.implicitWidth + Theme.s(58)) : 0
                    radius: height / 2

                    color: isFocused
                        ? Theme.bone
                        : (pillMouse.containsMouse ? Qt.rgba(0.831, 0.773, 0.663, 0.18) : Qt.rgba(0.831, 0.773, 0.663, 0.08))

                    border.width: 1.5
                    border.color: isFocused
                        ? Theme.khakiLight
                        : (pillMouse.containsMouse ? Qt.rgba(0.831, 0.773, 0.663, 0.40) : Qt.rgba(0.831, 0.773, 0.663, 0.18))

                    Behavior on color { ColorAnimation { duration: 140 } }
                    Behavior on border.color { ColorAnimation { duration: 140 } }

                    // Main Pill Focus Click Area
                    MouseArea {
                        id: pillMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (pill.appData) {
                                console.log("Dock: app pill clicked -> focus", pill.appData.address)
                                root.nav.focusApp(pill.appData.address)
                            }
                        }
                    }

                    Row {
                        id: pillRow
                        anchors.centerIn: parent
                        spacing: Theme.s(20)

                        // Active Indicator Dot
                        Rectangle {
                            width: Theme.s(17)
                            height: Theme.s(17)
                            radius: height / 2
                            anchors.verticalCenter: parent.verticalCenter
                            color: pill.isFocused ? Theme.ink : Theme.green
                            visible: pill.isFocused
                        }

                        // App Title
                        Text {
                            id: label
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.min(Theme.s(420), implicitWidth)
                            text: pill.appData ? (pill.appData.title || pill.appData.appClass || "App") : ""
                            color: pill.isFocused ? Theme.ink : Theme.bone
                            font.family: Theme.fontPrimary
                            font.pixelSize: root.fsLabel
                            font.weight: pill.isFocused ? Font.Bold : Font.Medium
                            elide: Text.ElideRight
                        }

                        // Minimize / Float Button (━)
                        Rectangle {
                            id: minBtn
                            width: root.btnH
                            height: root.btnH
                            radius: height / 2
                            anchors.verticalCenter: parent.verticalCenter
                            color: minMouse.containsMouse
                                ? (pill.isFocused ? Qt.rgba(0.04, 0.05, 0.04, 0.35) : Qt.rgba(0.831, 0.773, 0.663, 0.30))
                                : (pill.isFocused ? Qt.rgba(0.04, 0.05, 0.04, 0.15) : Qt.rgba(0.831, 0.773, 0.663, 0.12))

                            Behavior on color { ColorAnimation { duration: 100 } }

                            Text {
                                anchors.centerIn: parent
                                text: "━"
                                color: pill.isFocused ? Theme.ink : Theme.bone
                                font.pixelSize: Theme.s(24)
                                font.bold: true
                            }

                            MouseArea {
                                id: minMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: (mouse) => {
                                    mouse.accepted = true
                                    if (pill.appData) {
                                        console.log("Dock: minimize/toggle clicked for", pill.appData.address)
                                        root.nav.minimizeApp(pill.appData.address)
                                    }
                                }
                            }
                        }

                        // Close Button (✕)
                        Rectangle {
                            id: closeBtn
                            width: root.btnH
                            height: root.btnH
                            radius: height / 2
                            anchors.verticalCenter: parent.verticalCenter
                            color: closeMouse.containsMouse
                                ? "#B91C1C"
                                : (pill.isFocused ? Qt.rgba(0.04, 0.05, 0.04, 0.15) : Qt.rgba(0.831, 0.773, 0.663, 0.12))

                            Behavior on color { ColorAnimation { duration: 100 } }

                            Text {
                                anchors.centerIn: parent
                                text: "✕"
                                color: closeMouse.containsMouse ? "#FFFFFF" : (pill.isFocused ? Theme.ink : Theme.bone)
                                font.pixelSize: root.fsGlyph
                                font.bold: true
                            }

                            MouseArea {
                                id: closeMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: (mouse) => {
                                    mouse.accepted = true
                                    if (pill.appData) {
                                        console.log("Dock: close clicked for", pill.appData.address)
                                        root.nav.closeApp(pill.appData.address)
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Divider before the minimized tray
            Rectangle {
                width: 1
                height: Theme.s(75)
                anchors.verticalCenter: parent.verticalCenter
                color: Qt.rgba(0.831, 0.773, 0.663, 0.20)
                visible: root.nav && root.nav.minimizedApps.length > 0
            }

            // Minimized Window Tray
            // Parked windows live on the special:minimized workspace and appear on
            // no other surface in the shell — this tray is the only way back, so
            // it is not optional chrome.
            Repeater {
                model: root.nav ? root.nav.minimizedApps.length : 0

                delegate: Rectangle {
                    id: minPill
                    required property int index
                    readonly property var appData: (root.nav && index >= 0 && index < root.nav.minimizedApps.length)
                        ? root.nav.minimizedApps[index] : null

                    visible: !!appData
                    height: root.rowH
                    width: appData ? Math.min(Theme.s(670), minPillRow.implicitWidth + Theme.s(58)) : 0
                    radius: height / 2

                    // Deliberately flatter and dimmer than a live pill — a parked
                    // window should not read as "running on this screen".
                    color: minPillMouse.containsMouse
                        ? Qt.rgba(0.831, 0.773, 0.663, 0.16)
                        : "transparent"
                    border.width: 1.5
                    border.color: minPillMouse.containsMouse
                        ? Qt.rgba(0.831, 0.773, 0.663, 0.40)
                        : Qt.rgba(0.831, 0.773, 0.663, 0.22)

                    Behavior on color { ColorAnimation { duration: 140 } }
                    Behavior on border.color { ColorAnimation { duration: 140 } }

                    MouseArea {
                        id: minPillMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (minPill.appData) {
                                console.log("Dock: restoring minimized window", minPill.appData.address)
                                root.nav.restoreApp(minPill.appData.address)
                            }
                        }
                    }

                    Row {
                        id: minPillRow
                        anchors.centerIn: parent
                        spacing: Theme.s(20)

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "▲"
                            color: Theme.bone
                            opacity: 0.7
                            font.pixelSize: Theme.s(26)
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.min(Theme.s(420), implicitWidth)
                            text: minPill.appData ? (minPill.appData.title || minPill.appData.appClass || "App") : ""
                            color: Theme.bone
                            opacity: 0.7
                            font.family: Theme.fontPrimary
                            font.pixelSize: root.fsLabel
                            font.weight: Font.Medium
                            font.italic: true
                            elide: Text.ElideRight
                        }

                        Rectangle {
                            width: root.btnH
                            height: root.btnH
                            radius: height / 2
                            anchors.verticalCenter: parent.verticalCenter
                            color: minCloseMouse.containsMouse ? "#B91C1C" : Qt.rgba(0.831, 0.773, 0.663, 0.12)

                            Behavior on color { ColorAnimation { duration: 100 } }

                            Text {
                                anchors.centerIn: parent
                                text: "✕"
                                color: minCloseMouse.containsMouse ? "#FFFFFF" : Theme.bone
                                font.pixelSize: root.fsGlyph
                                font.bold: true
                            }

                            MouseArea {
                                id: minCloseMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: (mouse) => {
                                    mouse.accepted = true
                                    if (minPill.appData) {
                                        console.log("Dock: close clicked for minimized", minPill.appData.address)
                                        root.nav.closeApp(minPill.appData.address)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
