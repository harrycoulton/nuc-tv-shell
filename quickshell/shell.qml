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

        property string lastKey: "(none yet)"

        Keys.onPressed: (event) => {
            const label = event.text.length > 0 ? ("'" + event.text + "'") : ("keycode " + event.key)
            lastKey = label
            console.log("KEY:", event.key, event.text.length > 0 ? ("'" + event.text + "'") : "")
        }

        // TEMPORARY debug indicator — a plain #0A0A0A fill is visually
        // indistinguishable from "off" or "crashed" when actually looking at
        // the TV. Remove once T-011+ builds the real SelectorBar/ContentGrid
        // UI, which will make surface-is-up obvious on its own.
        Column {
            anchors.centerIn: parent
            spacing: 12

            Text {
                text: "nuc-tv-shell — quickshell surface active (T-009)"
                color: "#D4C98A" // khaki light, from CLAUDE.md's palette
                font.pixelSize: 28
                anchors.horizontalCenter: parent.horizontalCenter
            }
            Text {
                text: "last key: " + keyCatcher.lastKey
                color: "#A0A090" // white dim, from CLAUDE.md's palette
                font.pixelSize: 20
                anchors.horizontalCenter: parent.horizontalCenter
            }
        }
    }

    Component.onCompleted: {
        console.log("nuc-tv-shell: quickshell layer-shell surface up")
        keyCatcher.forceActiveFocus()
    }
}
