// Notice.qml — a transient glass toast: materialises on the same GlassReveal
// curve as everything else in the shell (see GLASS.md — real geometry driving
// the sweep, not a shader phase or a scale transform), holds briefly, then
// dematerialises the same way.
//
// Built for T-051 (VPN exception notices) but generic — anything that needs a
// "something changed" notice can call show(text). Bluetooth is the second
// caller (T-057); there is one instance of this and everything routes to it.
//
// ---- Top right, and big (2026-08-20) ----
// It sat centred under the bar and the user called it too small for the third
// time. The size was a real defect, not taste: the pill had been grown twice
// (60 -> 84 -> 120) while the TEXT went 18 -> 26, and Theme declares
// `fsMinOnScreen: 32` as the smallest thing that should ever be put on this
// screen. The toast was below the shell's own floor. It now uses fsHeadline
// and WRAPS rather than eliding, so a longer device name stays readable
// instead of being cut.
//
// It is right-aligned to the same `Theme.sf(140)` margin as the clock/VPN
// block in ContentGrid, so the two read as one right-hand column. It sits in
// the top-right CORNER and draws OVER the selector bar rather than below it —
// the user's call, 2026-08-20. That is free: noticeWindow is already on
// `WlrLayer.Overlay`, above every other surface this shell owns, so the only
// thing needed was to stop reserving a gap for the bar. Overlapping the bar
// pill by a few px on a wide message is expected, not a bug.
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
// that. This is a plain rounded pill, so a Rectangle's own radius is the whole
// clip and there is nothing here to mask.
//
// ---- Where the glass comes from (T-060, 2026-08-21) ----
// hyprglass, at the compositor — NOT a QML LiquidGlass, which is what this
// used to wear and which refracted the wallpaper rather than the app it was
// sitting over. See the plate inside `pill` for the full reasoning.

import QtQuick
import "root:/"

Item {
    id: notice

    // The screen this toast is sizing itself against. There is no backdrop
    // property any more — the glass is hyprglass's, at the compositor, and
    // needs nothing from this side (T-060; see the plate below).
    property real rootWidth: 1920
    property real rootHeight: 1080

    property string message: ""
    property bool shown: false
    property int holdMs: 3200

    // ONE dial for how big the whole toast is. Every dimension below —
    // width, padding, font, the one-line floor, the corner radius — is
    // multiplied by it, so the thing scales as a unit and cannot drift into
    // the state it was found in (a pill grown twice while its text stayed put).
    //
    // Landed at 0.65 on 2026-08-20: full size was legible but dominated the
    // screen, and the toast now sits over the bar rather than below it, where
    // anything larger reads as a takeover rather than as a notice.
    readonly property real sizeScale: 0.65

    // Padding is a property rather than a literal because `fullHeight` is
    // derived from the text's own wrapped height and has to add the same
    // number back.
    readonly property real padH: Theme.sf(72) * sizeScale
    readonly property real padV: Theme.sf(44) * sizeScale

    // A corner block, not a banner across the screen. Narrow enough to sit in
    // the right-hand column; wide enough that two or three words per line is
    // the worst case rather than one.
    readonly property real fullWidth:
        Math.min(rootWidth * 0.42, Theme.sf(1260) * sizeScale)

    // Grows with the message. The floor keeps a short notice reading as a
    // deliberate pill rather than as text in a box.
    readonly property real fullHeight:
        Math.max(Theme.sf(150) * sizeScale, label.implicitHeight + 2 * padV)

    // Shared by the glass and its no-backdrop fallback so the two cannot
    // disagree about the shape.
    readonly property real maxCorner: Theme.sf(76) * sizeScale

    width: fullWidth
    height: fullHeight

    GlassReveal {
        id: reveal
        revealed: notice.shown
        inDuration: 340
        outDuration: 200
    }

    // The pill's REAL width sweeps out from a small seed as it materialises —
    // this sweep across the glass rim is the effect, and it still works now
    // that the rim is hyprglass's: the plugin's shader has no time uniform, so
    // the animation has always been the GEOMETRY moving under a static
    // material (GLASS.md). See GlassReveal.qml.
    readonly property real pillWidth:
        Math.max(Theme.sf(36) * sizeScale,
                 Math.round(notice.fullWidth * (0.18 + 0.82 * reveal.progress)))

    opacity: Math.min(1.0, reveal.progress * 3.0)
    visible: opacity > 0.01

    Item {
        id: pill
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        width: notice.pillWidth
        height: notice.fullHeight

        // ---- T-060: the glass here is hyprglass's, at the compositor ----
        //
        // This was a QML `LiquidGlass` fed by its own quarter-scale wallpaper
        // copy, and it was wrong in exactly the moment this toast exists for.
        // `LiquidGlass` samples the shell's OWN copy of the wallpaper — a
        // Wayland client cannot read what the compositor drew behind it — so
        // over a running app it refracted a wallpaper that was not on screen
        // and read as a dark slab. Every other LiquidGlass caller gets away
        // with that because they all unmap in `app_running`. This one is a
        // bar-window citizen precisely so it is VISIBLE in `app_running`
        // (T-051), which made it one of the only two surfaces in the shell
        // that were always wrong. Same fault, same fix as the PC dock (T-072).
        //
        // `nuc-tv-shell-notice` is registered in `hyprland/config/hyprglass.lua`
        // now, so the compositor refracts what is really behind this surface.
        // All this plate has to do is stay TRANSLUCENT and keep its alpha
        // above the 0.02 mask threshold — below that hyprglass leaves the
        // pixels alone and there is no glass at all.
        //
        // ⚠ Do not "fix" a flat-looking notice by putting LiquidGlass back.
        Rectangle {
            anchors.fill: parent
            // height/2 is a pill while the notice is one line. Once it wraps,
            // half of a tall box is a lozenge with nothing straight in it — so
            // the radius stops growing and it becomes a rounded card.
            radius: Math.min(height / 2, notice.maxCorner)

            // The selector bar's `pillBody` gradient in its focused values —
            // the same material the bar and the dock wear, so the three read
            // as one family rather than three separate treatments.
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(0.831, 0.773, 0.663, 0.075) }
                GradientStop { position: 1.0; color: Qt.rgba(0.027, 0.035, 0.031, 0.46) }
            }
            border.width: 1
            border.color: Qt.rgba(0.831, 0.773, 0.663, 0.17)
        }

    }

    // OUTSIDE the pill, and positioned on the notice's FINAL geometry rather
    // than the animating one. Bound to `pill.width` it would re-wrap on every
    // frame of the materialise, so a two-line message visibly reflows as it
    // arrives — the same trap UtilWorkspace's category labels document at
    // length. `lateProgress` is what keeps it invisible until the pill it
    // belongs in has nearly finished sweeping out.
    Text {
        id: label
        x: notice.padH
        y: notice.padV
        width: Math.max(0, notice.fullWidth - 2 * notice.padH)
        text: notice.message
        color: Theme.bone
        font.family: Theme.fontPopups
        font.pixelSize: Theme.sf(Theme.fsHeadline) * notice.sizeScale
        opacity: reveal.lateProgress
        // Wrap, never elide. A cut-off device name is worse than a second line
        // — the whole point of the notice is which device it is talking about.
        wrapMode: Text.WordWrap
        horizontalAlignment: Text.AlignHCenter
        lineHeight: 0.95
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
