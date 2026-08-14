// shell.qml — Quickshell entry point (T-009/T-010/T-011/T-012/T-024)
//
// Architecture:
//   - BarWindow: 300px top-anchored bar, always mapped.
//     Holds exclusive keyboard focus whenever Quickshell is active
//     (both "selector" and "grid" states), avoiding layer-shell focus
//     loss or race conditions. Releases focus only in "app_running".
//   - GridWindow: mapped only when active workspace has content (Media/DJ/Gaming/PC).
//     Unmapped in "app_running" or on workspace 5 (Terminal).

import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "components"

Scope {
    id: root

    NavigationController {
        id: nav
    }

    GlobalShortcut {
        name: "focusbar"
        description: "Refocus SelectorBar"
        onPressed: {
            console.log("[GlobalShortcut] focusbar triggered!")
            nav.returnToBar()
        }
    }

    // Counterpart to focusbar: hands the exclusive keyboard grab back to
    // Hyprland without killing the shell. See NavigationController's
    // releaseKeyboard() for why this exists.
    GlobalShortcut {
        name: "release"
        description: "Release Quickshell's exclusive keyboard grab"
        onPressed: {
            console.log("[GlobalShortcut] release triggered!")
            nav.releaseKeyboard()
        }
    }

    // ---- Bar: always mapped, all workspaces ----
    PanelWindow {
        id: barWindow

        anchors {
            top: true
            left: true
            right: true
        }
        implicitWidth: screen ? screen.width : 3840
        // Single knob for the whole bar — SelectorBar derives bubble size,
        // icon size and spacing from this, so changing it here rescales the
        // whole bar in proportion.
        //
        // CLAUDE.md specs "~60-80px on 1080p" (= 120-160px at 4K), but 160 was
        // rendered on the actual TV and rejected: the spec figure predates the
        // content tiles, and at 160 the bubbles read undersized next to them.
        // 300 is the deliberate on-hardware choice, not an oversight.
        implicitHeight: 300
        color: "#121210"

        WlrLayershell.layer: WlrLayer.Top
        // Exclusive in selector/grid so bare arrow keys reach the shell without
        // a modifier (CLAUDE.md's core input rule). Released in app_running so
        // the app gets its keys — and released on demand via the "release"
        // global shortcut, so a stuck grab no longer means killing the shell.
        WlrLayershell.keyboardFocus: (nav.state === "app_running" || nav.keyboardReleased)
            ? WlrKeyboardFocus.None
            : WlrKeyboardFocus.Exclusive
        WlrLayershell.namespace: "nuc-tv-shell-bar"

        SelectorBar {
            anchors.fill: parent
            nav: nav
        }

        Item {
            id: barKeyCatcher
            anchors.fill: parent
            focus: true
            Keys.onPressed: (event) => {
                console.log("[RII-KEY-DETECTED] key:" + event.key + " scanCode:" + event.nativeScanCode + " vk:" + event.nativeVirtualKey + " text:" + JSON.stringify(event.text) + " mod:" + event.modifiers)
                nav.handleKeyEvent(event)
            }
        }


        Connections {
            target: nav
            function onStateChanged() {
                if (nav.state !== "app_running") barKeyCatcher.forceActiveFocus()
            }
            function onRequestBarFocus() {
                barKeyCatcher.forceActiveFocus()
            }
        }

        Component.onCompleted: barKeyCatcher.forceActiveFocus()

        // Small debug readout — temporary
        Text {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.rightMargin: 24
            text: "state:" + nav.state + " ws:" + nav.activeWorkspace + " tile:" + nav.focusedTile
            color: "#A0A090"
            font.pixelSize: 18
            opacity: 0.6
        }
    }

    // ---- Grid: only mapped for grid-type workspaces (Media/DJ/Gaming/PC) ----
    PanelWindow {
        id: gridWindow

        visible: nav.isGridWorkspace && nav.state !== "app_running"

        anchors {
            top: true
            left: true
            right: true
            bottom: true
        }

        implicitWidth: screen ? screen.width : 3840
        implicitHeight: screen ? screen.height : 2160

        color: "transparent"




        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        WlrLayershell.namespace: "nuc-tv-shell-grid"

        ContentGrid {
            width: gridWindow.width
            height: gridWindow.height
        }


    }

    // ---- Taskbar: workspace 6 only, switches between open ws6 apps ----
    // Overlay layer (above Top, where bar/grid live) so it always paints on
    // top of gridWindow's opaque background regardless of surface z-order,
    // and stays visible even while an app is fullscreen on top of it.
    // Mouse-only — never takes keyboard focus, so it can't interfere with
    // barWindow's exclusive grab in selector/grid states.
    PanelWindow {
        id: taskbarWindow

        visible: nav.activeWorkspace === 6 && nav.openApps.length > 0

        anchors {
            bottom: true
            left: true
            right: true
        }
        implicitHeight: 88

        color: "transparent"

        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        WlrLayershell.namespace: "nuc-tv-shell-taskbar"
        WlrLayershell.exclusiveZone: 0

        PCTaskbar {
            anchors.fill: parent
            nav: nav
        }
    }

    Component.onCompleted: {
        console.log("nuc-tv-shell: quickshell up (bar + grid surfaces), gridWindow:", gridWindow.width, "x", gridWindow.height)
    }

}
