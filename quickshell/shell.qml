// shell.qml — Quickshell entry point & layer-shell surface (T-009)
//
// "Hello world" for the stack: a fullscreen dark layer-shell surface that
// captures keyboard input and logs key events. Proves Hyprland + Quickshell
// + layer-shell + keyboard grab all work together before any real UI exists.
//
// API confirmed against the installed Quickshell build (noctalia-qs fork,
// tracks upstream Quickshell v0.3.0 docs — quickshell.org/docs/v0.3.0/):
// - PanelWindow is Quickshell core (`import Quickshell`), not Wayland-specific
// - WlrLayershell (layer, keyboardFocus) attaches to PanelWindow as an
//   attached property (`WlrLayershell.layer: ...`), not inheritance —
//   `import Quickshell.Wayland` for WlrLayer / WlrKeyboardFocus enums
// - anchors {top,bottom,left,right: true} fills the screen
// - focusable: true is PanelWindow's own simple keyboard-accept flag;
//   WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive is the stronger
//   Wayland-level grab the ticket's acceptance criteria actually need
//   (arrow keys etc. must reach us, not fall through to whatever's tiled
//   underneath)

import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: root

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    color: "#0A0A0A"
    focusable: true

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    WlrLayershell.namespace: "nuc-tv-shell"

    // T-009 only needs to prove key events reach us — real navigation
    // (SELECTOR/GRID/APP state machine) is T-010.
    Item {
        id: keyCatcher
        anchors.fill: parent
        focus: true

        Keys.onPressed: (event) => {
            console.log("KEY:", event.key, event.text.length > 0 ? ("'" + event.text + "'") : "")
        }
    }

    Component.onCompleted: {
        console.log("nuc-tv-shell: quickshell layer-shell surface up")
        keyCatcher.forceActiveFocus()
    }
}
