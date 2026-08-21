// VolumePopup.qml — transient vertical volume OSD, left-aligned on screen.
//
// ---- Design ----
// A tall, narrow glass pill materialises at the left edge whenever the default
// audio sink's volume or mute state changes, holds briefly, then dematerialises.
// The fill is a vertical bar whose height represents the current volume (0–100%).
// Mute renders the fill amber and collapses it to a sliver.
// Everything uses the same GlassReveal sweep and the same glass as the VPN
// notice pill — real geometry driving the rim travel, not a scale transform.
// That glass is hyprglass's, at the compositor (T-060), not a QML LiquidGlass.
//
// ---- Trigger contract ----
// The parent places this item in the volumePopupWindow and calls show() whenever
// it wants the OSD to appear.  All Pipewire reads live here.
//
// ---- Why separate from Notice.qml ----
// Notice is a horizontal pill sized by text.  This is a vertical pill with a
// fill bar.  Sharing the component would make both worse — genuinely different
// shapes with different animation targets.

import QtQuick
import Quickshell.Services.Pipewire
import "root:/"

Item {
    id: root

    // ---- Geometry contract (set by volumePopupWindow) ----
    // No backdrop property: the glass is hyprglass's, at the compositor, and
    // needs nothing from this side (T-060; see the plate below).
    property real rootWidth:  1920
    property real rootHeight: 1080

    // ---- Timing ----
    property int holdMs: 2200

    // ---- Internal state ----
    property bool shown: false

    // ---- Live audio read ----
    readonly property var  sink:       Pipewire.defaultAudioSink
    readonly property real volumeFrac: (sink && sink.audio) ? Math.max(0, Math.min(1, sink.audio.volume)) : 0
    readonly property int  volumePct:  Math.round(volumeFrac * 100)
    readonly property bool muted:      (sink && sink.audio) ? sink.audio.muted : false

    // Guard against showing on startup before a key is pressed.
    property real _prevVol:  -1
    property bool _prevMute: false
    property bool _ready:    false

    // Keep the default sink object tracked so its properties stay live.
    PwObjectTracker {
        objects: [Pipewire.defaultAudioSink].filter(Boolean)
    }

    Timer {
        id: readyTimer
        interval: 800
        running: true
        onTriggered: {
            root._prevVol  = root.volumeFrac
            root._prevMute = root.muted
            root._ready    = true
        }
    }

    onVolumeFracChanged: {
        if (!_ready) return
        if (Math.abs(volumeFrac - _prevVol) < 0.005) return
        _prevVol = volumeFrac
        show()
    }

    onMutedChanged: {
        if (!_ready) return
        if (muted === _prevMute) return
        _prevMute = muted
        show()
    }

    // ---- Pill geometry (authored at 4K, scaled via sf()) ----
    readonly property real pillW:     Theme.sf(150)
    readonly property real pillHFull: Theme.sf(520)

    // Height sweeps out from a seed as the pill materialises.
    readonly property real pillH:
        Math.max(Theme.sf(60), Math.round(pillHFull * (0.15 + 0.85 * reveal.progress)))

    // Left margin + vertically centred on screen.
    x: Theme.sf(52)
    y: rootHeight / 2 - pillHFull / 2
    width:  pillW
    height: pillHFull

    // ---- Reveal animation ----
    GlassReveal {
        id: reveal
        revealed: root.shown
        inDuration: 300
        outDuration: 220
    }

    opacity: Math.min(1.0, reveal.progress * 3.0)
    visible: opacity > 0.01

    // ---- Pill shell ----
    Item {
        id: pill
        x: 0
        y: (root.pillHFull - root.pillH) / 2   // keep bottom edge stable during grow
        width:  root.pillW
        height: root.pillH

        // ---- T-060: the glass is hyprglass's, at the compositor ----
        //
        // This was a QML `LiquidGlass` and it was wrong in the one situation
        // the OSD exists for. `LiquidGlass` samples the shell's own copy of
        // the WALLPAPER, never what is on screen, and this surface is
        // permanently mapped BY DESIGN so the volume bar appears over a media
        // player — so it spent its whole life refracting a wallpaper that was
        // not there and reading as a dark slab over the video. Same fault and
        // same fix as the PC dock (T-072) and the notice toast.
        //
        // `nuc-tv-shell-volume` is registered in `hyprland/config/hyprglass.lua`
        // now. This plate only has to stay TRANSLUCENT and keep its alpha
        // above the 0.02 mask threshold, or hyprglass leaves the pixels alone
        // and there is no glass at all.
        //
        // ⚠ Do not "fix" a flat-looking OSD by putting LiquidGlass back.
        Rectangle {
            anchors.fill: parent
            radius: width / 2

            // SelectorBar's `pillBody` gradient, focused values — the bar, the
            // dock, the notice and this now wear the same material.
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(0.831, 0.773, 0.663, 0.075) }
                GradientStop { position: 1.0; color: Qt.rgba(0.027, 0.035, 0.031, 0.46) }
            }
            border.width: 1
            border.color: Qt.rgba(0.831, 0.773, 0.663, 0.17)
        }

        // Percentage / mute label inside top dome of the pill.
        Text {
            id: labelText
            anchors.top:              parent.top
            anchors.topMargin:        Theme.sf(34)
            anchors.horizontalCenter: parent.horizontalCenter
            text:  root.muted ? "M" : root.volumePct + ""
            color: root.muted ? Theme.amber : Theme.bone
            font.family:        Theme.fontPopups
            font.pixelSize:     Theme.sf(Theme.fsMetaSmall)
            font.weight:        Font.Bold
            font.letterSpacing: Theme.sf(1)
            opacity: reveal.lateProgress
            horizontalAlignment: Text.AlignHCenter

            Behavior on color { ColorAnimation { duration: 180 } }
        }

        // ---- Volume track + fill ----
        Item {
            id: trackArea
            anchors.top:              labelText.bottom
            anchors.topMargin:        Theme.sf(20)
            anchors.bottom:           parent.bottom
            anchors.bottomMargin:     Theme.sf(34)
            anchors.horizontalCenter: parent.horizontalCenter
            width:  Theme.sf(24)
            opacity: reveal.lateProgress

            // Empty track.
            Rectangle {
                anchors.fill: parent
                radius: width / 2
                color: Qt.rgba(0.831, 0.773, 0.663, 0.14)
            }

            // Filled portion — grows from the bottom upward.
            Rectangle {
                id: fillBar
                anchors.bottom: parent.bottom
                anchors.horizontalCenter: parent.horizontalCenter
                width:  parent.width
                height: root.muted
                    ? Math.max(Theme.sf(6), parent.height * 0.04)
                    : parent.height * root.volumeFrac
                radius: width / 2
                color: root.muted ? Theme.amber : Theme.bone

                Behavior on height { NumberAnimation { duration: 120; easing.type: Easing.OutQuad } }
                Behavior on color  { ColorAnimation  { duration: 180 } }
            }
        }
    }

    // ---- Auto-hide ----
    Timer {
        id: hideTimer
        interval: root.holdMs
        onTriggered: root.shown = false
    }

    function show() {
        root.shown = true
        hideTimer.restart()
    }
}
