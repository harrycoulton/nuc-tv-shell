// NavKeyCatcher.qml — the shell's keyboard entry point.
//
// Extracted from shell.qml's barWindow in T-053. It lives in its own file
// because TWO surfaces now need it: the bar owns the keyboard everywhere
// except the PC workspace, where the DOCK owns it instead.
//
// Why the dock has to own it there: while a layer surface holds
// `WlrKeyboardFocus.Exclusive`, Hyprland routes POINTER input to that surface
// too, and no other layer surface receives mouse events at all. With the bar
// holding the grab in selector state, the PC dock was mouse-dead in exactly
// the situation it exists for — press Home, see the dock, click a pill,
// nothing happens. Verified on hardware three ways: dead in selector, live in
// app_running, live in selector once the grab was released by hand.
// `misc:layers_hog_keyboard_focus = false` does not change it; the capture is
// intrinsic to exclusive keyboard interactivity on Hyprland 0.56.2.
//
// Both instances stay focused and both call the same `nav.handleKeyEvent`, so
// which one actually receives a key is decided by Wayland — whichever surface
// currently declares Exclusive. Nothing here branches on that.
//
// ⚠ The RII-KEY-DETECTED line is load-bearing. It is the ONLY proof that the
// physical remote reaches the shell — `nav key` IPC bypasses the Wayland grab
// entirely and passes even when the remote does nothing. Do not remove it, and
// do not let a second copy of this handler exist that lacks it.
import QtQuick

Item {
    id: root
    required property var nav

    // True while THIS surface is the one declaring WlrKeyboardFocus.Exclusive.
    // The grab moves between the bar and the dock as the PC workspace is
    // entered and left, and nothing else re-asserts QML focus on that
    // transition — `requestBarFocus()` fires from returnToBar() and friends,
    // never from a workspace change. Without this, walking off the PC
    // workspace handed the grab back to the bar at the Wayland level while the
    // bar's catcher sat there without activeFocus, and every key was dropped.
    property bool holdsGrab: false
    onHoldsGrabChanged: if (holdsGrab) root.forceActiveFocus()

    anchors.fill: parent
    focus: true

    Keys.onPressed: (event) => {
        console.log("[RII-KEY-DETECTED] key:" + event.key + " scanCode:" + event.nativeScanCode + " vk:" + event.nativeVirtualKey + " text:" + JSON.stringify(event.text) + " mod:" + event.modifiers)
        root.nav.handleKeyEvent(event)
    }

    Connections {
        target: root.nav
        function onStateChanged() {
            if (root.nav.state !== "app_running") root.forceActiveFocus()
        }
        function onRequestBarFocus() {
            root.forceActiveFocus()
        }
    }

    Component.onCompleted: root.forceActiveFocus()
}
