// shell.qml — Quickshell entry point & layer-shell surface (T-009/T-010/T-011/T-012)
//
// Single root layer-shell surface. SelectorBar and ContentGrid are embedded
// regions within it, NOT separate PanelWindows — a deliberate deviation from
// T-011's literal "PanelWindow" wording. Reasoning: multiple independent
// layer-shell surfaces each wanting their own keyboard grab risks the exact
// kind of conflict that bit us in T-009 (WlrKeyboardFocus.Exclusive locking
// out everything else on screen) — one surface, one grab, is much easier to
// reason about and debug. Functionally identical from the user's perspective
// (bar always on top, grid below y:70).
//
// Keyboard focus model: WlrLayershell.keyboardFocus toggles between
// Exclusive (SELECTOR/GRID states — Quickshell owns all keyboard input) and
// None (APP_RUNNING state — released so Hyprland/whatever's tiled there,
// e.g. workspace 5/6's terminal, receives keys instead). This is the actual
// mechanism behind T-010's "release keyboard grab" requirement.

import QtQuick
import Quickshell
import Quickshell.Wayland
import "components"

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
    WlrLayershell.keyboardFocus: nav.state === "app_running" ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive
    WlrLayershell.namespace: "nuc-tv-shell"

    NavigationController {
        id: nav
    }

    Item {
        id: keyCatcher
        anchors.fill: parent
        focus: true

        Keys.onPressed: (event) => nav.handleKey(event.key)
    }

    SelectorBar {
        id: selectorBar
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        nav: nav
    }

    ContentGrid {
        anchors.top: selectorBar.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        nav: nav
    }

    // Small corner debug readout — temporary, remove once T-024+ visual
    // polish makes state obvious by look alone (e.g. glass focus glow).
    Text {
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 12
        text: "state:" + nav.state + " ws:" + nav.activeWorkspace + " tile:" + nav.focusedTile
        color: "#A0A090"
        font.pixelSize: 14
        opacity: 0.6
    }

    // Re-focus the key catcher whenever we regain exclusive keyboard focus
    // (leaving app_running) — driven off our own state machine directly
    // rather than guessing at PanelWindow's window-level focus semantics.
    Connections {
        target: nav
        function onStateChanged() {
            if (nav.state !== "app_running") keyCatcher.forceActiveFocus()
        }
    }

    Component.onCompleted: {
        console.log("nuc-tv-shell: quickshell layer-shell surface up")
        keyCatcher.forceActiveFocus()
    }
}
