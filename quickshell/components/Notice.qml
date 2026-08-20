// Notice.qml — a transient glass toast: materialises on the same GlassReveal
// curve as everything else in the shell (see GLASS.md — real geometry driving
// the sweep, not a shader phase or a scale transform), holds briefly, then
// dematerialises the same way.
//
// Built for T-051 (VPN exception notices) but generic — anything that needs a
// one-line "something changed" notice can call show(text).
//
// ---- Why this lives in BarWindow, not ContentGrid ----
// BarWindow is the one window that stays mapped in every nav state, including
// app_running (see shell.qml's own architecture comment). GridWindow unmaps
// there. The VPN exception notices need to be seen WHILE GeForce NOW or Mubi
// is actually running — that is the one moment ContentGrid's VpnStatusIndicator
// is not on screen at all — so this has to be a bar-window citizen.
//
// ---- Why no MultiEffect mask, unlike Tile.qml's blob ----
// Tile wears an irregular blob shape and needs an external mask texture for
// that. This is a plain rounded pill — LiquidGlass's own cornerRadius /
// roundingPower already produces a clean rounded-rect clip with no extra
// layer, so there is nothing here to mask.

import QtQuick
import "root:/"

Item {
    id: notice

    // Shared blurred backdrop + this element's position in ITS coordinate
    // space — same contract as every other LiquidGlass consumer (Tile,
    // SelectorBar's pill).
    property var backdropSource: null
    property real rootWidth: 1920
    property real rootHeight: 1080

    property string message: ""
    property bool shown: false
    property int holdMs: 3200

    // Sized up TWICE on 2026-08-18 — first pass (60px/18px) read as too
    // small from the couch, and the second pass (84px/26px) still wasn't
    // enough ("BIGGER", verbatim). Pill, font and hold-clear-of-the-edge
    // corner radius all scale together.
    readonly property real fullWidth: Math.min(rootWidth * 0.78, Theme.sf(980))
    readonly property real fullHeight: Theme.sf(120)

    width: fullWidth
    height: fullHeight

    GlassReveal {
        id: reveal
        revealed: notice.shown
        inDuration: 340
        outDuration: 200
    }

    // The pill's REAL width sweeps out from a small seed as it materialises —
    // this sweep across the LiquidGlass rim is the effect. See GlassReveal.qml.
    readonly property real pillWidth:
        Math.max(Theme.sf(36), Math.round(notice.fullWidth * (0.18 + 0.82 * reveal.progress)))

    opacity: Math.min(1.0, reveal.progress * 3.0)
    visible: opacity > 0.01

    Item {
        id: pill
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        width: notice.pillWidth
        height: notice.fullHeight

        LiquidGlass {
            anchors.fill: parent
            visible: notice.backdropSource !== null
            source: notice.backdropSource
            // notice.x/y is this Item's position in BarWindow's own coordinate
            // space, which is exactly what barGlass.output was rendered from
            // (see shell.qml: barGlassPlate is sized off barWindow, not the
            // full screen) — so pill.x/y compose straight onto it, no mapToItem.
            globalX: notice.x + pill.x
            globalY: notice.y + pill.y
            rootWidth: notice.rootWidth
            rootHeight: notice.rootHeight
            glassPreset: "bubble"
            cornerRadius: height / 2
            roundingPower: 2.4
            glassOpacity: Math.min(1.0, reveal.progress * 1.4)
            // Same elevated-then-settling lift Tile uses while expanding.
            adaptiveBoost: 0.20 + 0.16 * (1.0 - reveal.progress)
        }

        // Fallback if the backdrop isn't ready yet (e.g. very first frame).
        Rectangle {
            anchors.fill: parent
            visible: notice.backdropSource === null
            radius: height / 2
            color: Qt.rgba(0.831, 0.773, 0.663, 0.18)
        }

        Text {
            anchors.centerIn: parent
            text: notice.message
            color: Theme.bone
            font.family: Theme.fontPopups
            font.pixelSize: Theme.sf(26)
            opacity: reveal.lateProgress
            elide: Text.ElideRight
            width: Math.max(0, pill.width - Theme.sf(40))
            horizontalAlignment: Text.AlignHCenter
        }
    }

    Timer {
        id: hideTimer
        interval: notice.holdMs
        onTriggered: notice.shown = false
    }

    function show(text) {
        notice.message = text
        notice.shown = true
        hideTimer.restart()
    }
}
