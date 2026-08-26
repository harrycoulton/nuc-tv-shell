// PowerMenu.qml — the power key's menu: Sleep / Reboot / Power off, Escape
// to close.
//
// Built for T-084. The Rii's power key used to go straight to logind, which
// suspended the box on a single press with no confirmation and no way back
// except pressing it again. It now opens this instead. The suspend is stopped
// by a systemd inhibitor, NOT by editing logind.conf — see
// `system/power-key-inhibit.sh` for why that distinction matters here.
//
// ---- Why this is not a LiquidGlass ----
// This surface is on screen in `app_running` — that is most of what it is FOR,
// since the whole point is a power menu over Kodi or a game. GLASS.md's rule
// for exactly that case: **a surface that stays mapped in `app_running` goes in
// hyprglass.lua, and must not reach for LiquidGlass.** `LiquidGlass` samples
// the shell's own copy of the WALLPAPER, never what the compositor drew, so
// over a running app it reads as a dark slab — the fault T-060 fixed on the
// notice toast and the volume OSD, and T-072 on the PC dock. The plate below is
// therefore a plain translucent gradient and `nuc-tv-shell-power` is registered
// in `hyprland/config/hyprglass.lua`.
//
// ⚠ Do not "fix" a flat-looking menu by putting LiquidGlass back.
//
// ---- Why there is no dimming scrim behind the card ----
// The obvious design — darken the whole screen behind the menu — fights
// hyprglass's `mask_threshold`, which is an ALPHA CUTOFF over the whole
// surface. A scrim dark enough to see (alpha ~0.45) puts every pixel of a
// fullscreen surface above the cutoff, so the compositor would glass the entire
// screen: a full-screen blur pass on an Iris Plus 640, which GLASS.md names as
// the single most expensive lever in the shell, and which is exactly the "it
// would frost the whole screen" failure the grid and wallpaper are explicitly
// excluded to avoid. Dropping the scrim below the cutoff instead would make it
// invisible, and setting the cutoff above the scrim would slice the card's own
// soft top edge off — the bug GLASS.md records against the selector pill at
// mask_threshold 0.12. So: no scrim. The card is the glass.
//
// ---- Keys ----
// This component paints; it does not listen. Keys arrive the way every other
// key in this shell does — the ONE surface holding the grab (`taskbarWindow`,
// hard rule 4) catches them in NavKeyCatcher and routes to
// `nav.handleKeyEvent`, which hands them to the power menu while it is open.
// Nothing here takes a grab of its own, and this surface's keyboardFocus stays
// None. Two surfaces trading the grab silently drops every key (T-053).

import QtQuick
import "root:/"

Item {
    id: menu

    required property var nav

    readonly property bool open: nav ? nav.powerMenuOpen : false
    readonly property int index: nav ? nav.powerMenuIndex : 0

    // Authored at 4K and passed through Theme.sf(), like everything else.
    readonly property real bubbleSize: Theme.sf(420)
    readonly property real optionGap:  Theme.sf(180)
    readonly property real padH:       Theme.sf(130)
    readonly property real padV:       Theme.sf(110)

    // ---- What the menu offers ----
    //
    // Sleep first, so the option Enter lands on when the card opens is the one
    // the box comes back from. Power off is the furthest from it — two
    // deliberate presses of Right — because it is the only one with no way
    // back. The ACTIONS are not here: they live in
    // NavigationController.powerMenuActivate(), which switches on the index,
    // because Sleep needs an extra step (it closes the card first) that is a
    // navigation concern rather than a painting one.
    readonly property var options: [
        { icon: "sleep-glyph.svg",  label: "Sleep"     },
        { icon: "reboot-glyph.svg", label: "Reboot"    },
        { icon: "power-glyph.svg",  label: "Power off" }
    ]

    // `NavigationController.powerMenuCount` must equal this, and says so at its
    // own definition. Left/Right clamp against that number, so an option added
    // here and not there would paint but never be reachable.
    readonly property int  optionCount:  menu.options.length
    readonly property real optionStride: bubbleSize + optionGap

    readonly property real cardWidth:
        optionCount * bubbleSize + (optionCount - 1) * optionGap + 2 * padH
    readonly property real cardHeight: bubbleSize + Theme.sf(250) + 2 * padV

    // ---- Centre on the SCREEN, not on this surface ----
    //
    // shell.qml asks for `exclusionMode: ExclusionMode.Ignore` so this surface
    // covers the whole output. That is a layer-surface CREATION property, and
    // CLAUDE.md's rule is that a config reload does not re-apply those — after
    // a hot reload `hyprctl layers` reported this surface at `0 173 1920 907`,
    // i.e. pushed down by the selector bar's 173px exclusive zone, and a card
    // centred in it sat 86px low. It will be full-height on the next cold
    // start, so hardcoding a correction would then be wrong in the other
    // direction.
    //
    // So derive it: the shortfall against the real output height IS the
    // exclusion, whatever it currently happens to be. Zero when the surface is
    // full-height, self-correcting when it is not, and it needs no restart to
    // look right today.
    readonly property real centreY:
        menu.height / 2 - (Theme.screenHeight - menu.height) / 2

    anchors.fill: parent

    GlassReveal {
        id: reveal
        revealed: menu.open
        inDuration: 300
        outDuration: 180
    }

    opacity: Math.min(1.0, reveal.progress * 3.0)
    // Never unmap a layer surface to hide it (CLAUDE.md) — the SURFACE stays
    // mapped and click-through in shell.qml; this is only the painting inside
    // it going away, so nothing here churns the compositor at the moment an
    // app is trying to hold fullscreen.
    visible: opacity > 0.01

    Item {
        id: card
        anchors.horizontalCenter: parent.horizontalCenter
        y: menu.centreY - height / 2
        // The card's real width sweeps out from a seed as it materialises.
        // hyprglass's shader has no time uniform, so the animation is the
        // GEOMETRY moving under a static material (GLASS.md) — the rim
        // sweeping across what is behind it IS the effect.
        width: Math.max(Theme.sf(120),
                        Math.round(menu.cardWidth * (0.22 + 0.78 * reveal.progress)))
        height: menu.cardHeight

        Rectangle {
            anchors.fill: parent
            radius: Theme.sf(96)

            // The selector bar's `pillBody` gradient in its focused values, so
            // this reads as the same material as the bar, the dock and the
            // toast rather than as a fourth treatment.
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(0.831, 0.773, 0.663, 0.075) }
                GradientStop { position: 1.0; color: Qt.rgba(0.027, 0.035, 0.031, 0.46) }
            }
            border.width: 1
            border.color: Qt.rgba(0.831, 0.773, 0.663, 0.17)
        }
    }

    // ---- The selection, as an even fill that slides ----
    //
    // This is the util page's marker, which is the user's favourite thing in
    // the shell visually (2026-08-25), brought over here: `catSelection` and
    // `rowSelection` in UtilWorkspace.qml are a single khaki capsule that
    // TRAVELS to the slot you moved to, rather than one card lighting up while
    // another goes out. Same colour, same alpha, same OutQuint slide.
    //
    // It also settles what the options wear. Each one used to sit in its own
    // bordered glass sphere with a hard khaki ring on the focused one, and
    // both of those have been removed from this shell twice already on the
    // user's call — the per-icon spheres came off the selector bar on
    // 2026-08-15 ("a bubble around every icon fights it for attention"), and
    // the util cards' 3px focus rim came off for being "a SECOND selection
    // marker drawn on top of the first" once the fill carried the body. The
    // fill says where you are; nothing else needs to.
    //
    // Declared between the card and the options so it paints over the card's
    // glass and under the glyphs, with no z juggling.
    Rectangle {
        id: selection

        // The util fill is a capsule because its slot is a wide row. Here the
        // slot is a square icon cell, so radius/2 makes it the circle that
        // shape asks for — the geometry differs, the material does not.
        width: menu.bubbleSize
        height: menu.bubbleSize
        radius: width / 2

        x: optionRow.x + menu.index * menu.optionStride
        y: optionRow.y

        // UtilWorkspace's catSelection, exactly: khaki at 0.38. It is a flat
        // fill and not a gradient on purpose — an even body is what makes it
        // read as one object moving rather than three that light up.
        color: Qt.rgba(0.741, 0.718, 0.420, 0.38)

        opacity: reveal.lateProgress
        Behavior on x { NumberAnimation { duration: 220; easing.type: Easing.OutQuint } }
    }

    // Laid out on the card's FINAL geometry, not the animating one — bound to
    // `card.width` the options would slide inward on every frame of the sweep.
    // `lateProgress` keeps them out of sight until the card has nearly finished
    // forming, which is the same trick Notice.qml uses for its label.
    Row {
        id: optionRow
        anchors.horizontalCenter: parent.horizontalCenter
        y: menu.centreY - height / 2
        spacing: menu.optionGap
        opacity: reveal.lateProgress

        Repeater {
            model: menu.options

            Column {
                id: opt
                required property var modelData
                required property int index

                spacing: Theme.sf(70)

                readonly property bool focused: menu.index === opt.index

                Item {
                    id: bubble
                    width: menu.bubbleSize
                    height: menu.bubbleSize

                    // White, per the user's call — not the bone the rest of the
                    // shell's glyphs use, and not the red/blue plated tile icons
                    // in icons/power.svg and icons/reboot.svg, which carry their
                    // own background and a baked-in text label.
                    //
                    // The unfocused glyph is dimmed to 0.72, which is
                    // UtilWorkspace's own value for an unfocused row icon. It
                    // does not go lower: with the spheres gone the glyph IS the
                    // element and has to carry from the couch on its own.
                    Image {
                        anchors.centerIn: parent
                        // 0.50 of the cell, which is the selector bar's own
                        // selected glyph-to-bubble ratio. At 0.44 — the value
                        // from when this sat in a soft translucent sphere — the
                        // glyph floats in the middle of the solid fill instead
                        // of being held by it.
                        width: Math.round(bubble.width * 0.50)
                        height: width
                        source: Qt.resolvedUrl("../icons/" + opt.modelData.icon)
                        sourceSize.width: width * 2
                        sourceSize.height: height * 2
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                        opacity: opt.focused ? 1.0 : 0.72
                        Behavior on opacity { NumberAnimation { duration: Theme.durIcon } }
                    }
                }

                // ---- Type: the util page's, not the popup convention ----
                //
                // This card used to set type the way Notice and VolumePopup do
                // — uppercase, letterSpacing 6, `fontPopups` — because it is
                // technically a popup. The user's call, 2026-08-25: it is a
                // MENU, the util page's menus are the reference, and it should
                // read like one. So this is UtilWorkspace's row label
                // character for character: `fontUtil`, sf(50), no tracking at
                // all, Title Case, and a weight that goes bold on the row you
                // are on.
                //
                // `fontUtil` and not `fontPopups` on purpose. The util page's
                // font picker can retarget either role at runtime
                // (nav.setFont), and this card should follow the page it is
                // imitating rather than drift away from it the first time
                // those two are set to different families. They are both
                // "Caer" today, so this changes nothing on screen now — it is
                // about which of the two it tracks later.
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: opt.modelData.label
                    color: opt.focused ? "#F5F5F0" : Theme.boneDim
                    font.family: Theme.fontUtil
                    font.pixelSize: Theme.sf(Theme.fsMeta)
                    font.letterSpacing: 0
                    // Caer ships one weight, so Bold here is synthesised — the
                    // same synthesised bold UtilWorkspace already puts on the
                    // row you are on.
                    font.weight: opt.focused ? Font.Bold : Font.Medium
                    Behavior on color { ColorAnimation { duration: Theme.durIcon } }
                }
            }
        }
    }

    // The way out, spelled out. This menu can appear over a fullscreen app
    // where there is no other visible affordance at all, so the escape route
    // has to be on screen rather than remembered.
    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        y: menu.centreY + menu.cardHeight / 2 - menu.padV * 0.55
        // The double-tap is otherwise completely invisible — nothing on screen
        // would ever tell you the key can sleep the box without going through
        // the menu at all. One dim line at the couch's reading size is the
        // cheapest way to say it.
        text: "Esc to close   ·   Double-tap power to sleep"
        color: Theme.boneDim
        font.family: Theme.fontUtil
        font.pixelSize: Theme.sf(Theme.fsMetaSmall)
        font.letterSpacing: 0
        opacity: reveal.lateProgress
    }
}
