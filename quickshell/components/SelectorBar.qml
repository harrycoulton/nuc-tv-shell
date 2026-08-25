// SelectorBar.qml — the workspace selector.
//
// Skinned to design/SKIN-CONTEXT.md. What changed from the old bar is entirely
// appearance; the navigation contract is untouched — Left/Right switches
// workspace, Down enters the grid, clicking a workspace jumps to it, and all of
// that still goes through `nav` exactly as before.
//
// The shape of it:
//   - A floating glass PILL inside the surface, not a full-width strip.
//   - Icons sit BARE in the pill. No bubble, no vessel, no border. Per-icon
//     glass spheres were tried on 2026-08-15 and removed the same day on the
//     user's call: the selection cue is the mercury droplet flowing underneath,
//     and a bubble around every icon fights it for attention. Only the
//     SELECTED icon has a body, and that body is the droplet itself.
//   - The pill retracts (276 -> 240 authored) and blurs harder when focus drops
//     into the grid, and lifts 16px as it does.
//
// ---- The one thing not to "simplify" ----
// The pill's height animates. The SURFACE's height does not. shell.qml derives
// its exclusiveZone from the surface height, and an exclusive zone that changes
// resizes every tiled window by a frame — that is the same bug class that
// produced the Kodi black screen on 2026-08-14. So the surface is sized once
// for the tallest state and the pill moves inside it.

import QtQuick
import QtQuick.Effects
import "root:/"

Item {
    id: bar

    required property var nav

    // The blurred wallpaper plate this surface renders invisibly (see
    // shell.qml). The selector bubbles refract it; without it they have nothing
    // behind them and render as dark opaque discs.
    property var backdropSource: null

    // Focused = the bar owns the selection. Dimmed = focus has moved on and the
    // bar has shrunk out of the way — into the grid, or down into a terminal
    // workspace's panes.
    //
    // "app_running" is in here for the terminal workspaces, where the bar stays
    // on screen rather than retracting: working in a terminal should give you
    // the small pill, and stepping back up to the bar should grow it. Everywhere
    // else app_running hides the bar entirely, so this changes nothing there.
    readonly property bool focused: nav.state === "selector"

    readonly property int count: nav.workspaces ? nav.workspaces.length : 6

    // Position of the active workspace within the bar, derived here rather than
    // added to NavigationController — this is a layout concern and the skin is
    // not supposed to grow the navigation API.
    readonly property int activeIndex: {
        const ws = nav.workspaces
        if (!ws) return 0
        for (let i = 0; i < ws.length; i++)
            if (ws[i].id === nav.activeWorkspace) return i
        return 0
    }

    readonly property real cell: Theme.sf(Theme.barCell)
    readonly property real gap: Theme.sf(Theme.barGap)
    readonly property real padX: Theme.sf(Theme.barPadX)

    // Derived from the real workspace count rather than a hardcoded 6, so the
    // pill stays correctly proportioned if ws7 (the temporary dev scratch) is
    // ever removed as TICKETS.md intends.
    // Through Theme, because ContentGrid needs the same numbers: the selection
    // droplet flows out of a bar bubble and down into a tile, and it is drawn
    // in the OTHER surface. One formula, both callers.
    readonly property real pillWidth: Theme.barPillWidth(count)
    readonly property real pillHeight: Theme.barPillHeight(focused)

    anchors.fill: parent

    // Clicks on the surface background (outside the pill) return focus to the
    // bar — unchanged behaviour, it just has a lot more empty surface now.
    MouseArea {
        anchors.fill: parent
        onClicked: nav.returnToBar()
    }

    // ---- The pill ----
    Item {
        id: pill

        width: bar.pillWidth
        height: bar.pillHeight
        x: Math.round((bar.width - width) / 2)

        readonly property bool shouldDissolve:
            (nav.state === "app_running" || nav.launching) && !nav.isTerminalWorkspace

        y: shouldDissolve
            ? -bar.pillHeight - Theme.sf(30)
            : Theme.sf(Theme.barTop) + (bar.focused ? 0 : Theme.sf(Theme.barDimLiftY))

        opacity: shouldDissolve ? 0.0 : 1.0
        scale: shouldDissolve ? 0.94 : 1.0

        Behavior on opacity {
            NumberAnimation {
                duration: 350
                easing.type: Easing.InOutQuad
            }
        }
        Behavior on scale {
            NumberAnimation {
                duration: 350
                easing.type: Easing.Bezier
                easing.bezierCurve: [0.22, 1.0, 0.28, 1.0, 1.0, 1.0]
            }
        }
        Behavior on height {
            NumberAnimation {
                duration: Theme.durBar
                easing.type: Easing.Bezier
                easing.bezierCurve: [0.22, 1.0, 0.28, 1.0, 1.0, 1.0]
            }
        }
        Behavior on y {
            NumberAnimation {
                duration: Theme.durBar
                easing.type: Easing.Bezier
                easing.bezierCurve: [0.22, 1.0, 0.28, 1.0, 1.0, 1.0]
            }
        }

        // Glass body.
        //
        // The mockup gets this from `backdrop-filter: blur(42-68px)`. There is
        // no QML equivalent on a layer-shell surface: backdrop blur means
        // sampling what the COMPOSITOR has already drawn behind this surface,
        // and a Wayland client cannot read that. This is exactly the seam the
        // handoff doc describes — "do not rebuild the glass in QML, that is
        // hyprglass at the compositor". Until hyprglass is installed (blocked:
        // hyprpm needs sudo) the pill is a translucent gradient that reads
        // correctly against the near-black backdrop but genuinely does not
        // refract anything behind it.
        //
        // The blur/saturate values still drive the fill and border opacity, so
        // the focused/dimmed difference is visible without the real blur.
        Rectangle {
            id: pillBody
            anchors.fill: parent
            radius: height / 2

            gradient: Gradient {
                GradientStop {
                    position: 0.0
                    color: Qt.rgba(0.831, 0.773, 0.663, bar.focused ? 0.075 : 0.035)
                }
                GradientStop {
                    position: 1.0
                    color: Qt.rgba(0.027, 0.035, 0.031, bar.focused ? 0.46 : 0.62)
                }
            }

            border.width: 1
            border.color: Qt.rgba(0.831, 0.773, 0.663, bar.focused ? 0.17 : 0.07)

            Behavior on border.color { ColorAnimation { duration: 500 } }
        }

        // Hairline along the top edge, carrying the only amber/violet in the
        // bar. Per the palette rule these appear ONLY as edge refraction at
        // ~26% strength — never as a fill.
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: parent.height / 2 * 0.30
            height: 1
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.00; color: "transparent" }
                GradientStop { position: 0.22; color: Qt.rgba(0.910, 0.627, 0.298, 0.30 * Theme.refraction * 3) }
                GradientStop { position: 0.50; color: Qt.rgba(0.831, 0.773, 0.663, 0.40) }
                GradientStop { position: 0.78; color: Qt.rgba(0.608, 0.447, 0.812, 0.30 * Theme.refraction * 3) }
                GradientStop { position: 1.00; color: "transparent" }
            }
            opacity: bar.focused ? 1.0 : 0.4
            Behavior on opacity { NumberAnimation { duration: 500 } }
        }

        // ---- Mercury liquid selection, flowing between bubbles ----
        //
        // A fluid droplet sized to the circular bubble sphere, smoothly
        // flowing between icons as focus moves.
        Mercury {
            id: barMercury
            anchors.fill: parent
            running: true

            readonly property real bodyScale: bar.focused ? 1.0 : 0.82

            // Liquid glass, refracting the bar's own invisible backdrop plate
            // (see shell.qml). This item fills the PILL, not the surface, so
            // it has to say where the pill is or the droplet would refract the
            // wrong part of the wallpaper.
            source: bar.backdropSource
            globalX: pill.x
            globalY: pill.y
            rootWidth: bar.width
            rootHeight: bar.height

            // Pill-local, but derived from the same screen-space formula the
            // grid uses, so the two droplets are in exactly the same place at
            // the moment they hand over.
            targetX: Theme.barBubbleCenterX(bar.width, bar.count, bar.activeIndex) - pill.x
            targetY: pill.height / 2
            targetW: Theme.barBubbleBodySize(bar.focused) * bodyScale
            targetH: Theme.barBubbleBodySize(bar.focused) * bodyScale

            // ---- The handoff ----
            //
            // Gone entirely once focus is in the grid, because the grid's own
            // mercury has taken this body over: it starts parked on this exact
            // bubble, at this size, and flies down to the tile. The two
            // cross-fade at the same rate from the same place, so what the eye
            // gets is one droplet leaving the bar — not one vanishing and
            // another appearing.
            //
            // The bubble does not lose its "you are here" marker when this
            // goes: the khaki rim and the glow backing stay.
            //
            // app_running keeps the dimmed body, which is the terminal
            // workspaces — there is no grid there to hand anything to.
            targetAlpha: bar.focused ? 0.90
                       : (nav.state === "grid" ? 0.0 : 0.45)
            tint: Qt.rgba(0.741, 0.718, 0.420, bar.focused ? 0.16 : 0.10)
        }

        // ---- Icons & Glass Bubbles ----
        //
        // Each icon sits inside a circular liquid glass sphere that sweeps outward
        // from a liquid seed (15% -> 100%) on workspace load and switch.
        // Active bubble: brighter glass, khaki/green glow rim, warm illuminated glyph.
        // Inactive bubbles: dark translucent glass spheres, dimmed warm glyphs.
        Row {
            id: iconRow
            anchors.centerIn: parent
            spacing: bar.gap

            Repeater {
                model: nav.workspaces

                delegate: Item {
                    id: cellItem
                    readonly property bool selected: modelData.id === nav.activeWorkspace
                    readonly property int cellIndex: index

                    width: bar.cell
                    height: pill.height

                    readonly property real iconSize:
                        Theme.sf(bar.focused ? (selected ? Theme.barIconSelected : Theme.barIcon)
                                             : Theme.barIconDimmed)

                    // The bubble is the circular glass sphere — generous, large size
                    readonly property real bubbleFull: Math.min(bar.cell, pill.height) * 0.90

                    // Persistent across workspace switches: smoothly breathes between 92% and 100% on selection
                    property real bubbleSize: cellItem.selected ? bubbleFull : (bubbleFull * 0.92)

                    Behavior on bubbleSize {
                        NumberAnimation {
                            duration: Theme.durTile
                            easing.type: Easing.Bezier
                            easing.bezierCurve: [0.22, 1.0, 0.28, 1.0, 1.0, 1.0]
                        }
                    }

                    // ---- Only the selected icon wears a bubble ----
                    //
                    // Every icon used to sit in its own glass sphere. The
                    // user's call, 2026-08-15: bare bright icons, and a bubble
                    // only on the one you are on — which is also what the
                    // original skin spec said.
                    //
                    // There is no LiquidGlass here any more, and that is not an
                    // omission. The selected bubble's BODY is the mercury
                    // droplet, which is itself liquid glass now (mercury.frag)
                    // and flows between the icons — so selecting the next
                    // workspace is a droplet travelling and merging into place
                    // rather than one sphere lighting up while another goes
                    // out. It also takes seven live ShaderEffects out of the
                    // bar, which the Iris 640 will not miss.
                    //
                    // There is no focus RING either (removed same day, user's
                    // call): a hard khaki circle around the selected icon is a
                    // second, competing selection marker sitting on top of the
                    // droplet, and the droplet is the marker.
                    //
                    // What remains is a soft khaki/green pool. It is not a
                    // bubble and not an outline — it has no edge — and it does
                    // two jobs the droplet cannot: it holds the icon during the
                    // ~250ms the droplet is in flight toward it, and it is what
                    // still says "you are on this workspace" once focus drops
                    // into the grid and the droplet has flown down there.
                    Rectangle {
                        anchors.centerIn: parent
                        width: cellItem.bubbleSize
                        height: cellItem.bubbleSize
                        radius: width / 2
                        gradient: Gradient {
                            orientation: Gradient.Vertical
                            GradientStop { position: 0.0; color: Qt.rgba(0.741, 0.718, 0.420, bar.focused ? 0.16 : 0.14) }
                            GradientStop { position: 1.0; color: Qt.rgba(0.290, 0.871, 0.502, bar.focused ? 0.10 : 0.08) }
                        }
                        opacity: cellItem.selected ? 1.0 : 0.0
                        Behavior on opacity { NumberAnimation { duration: Theme.durIcon } }
                    }

                    // Hidden icon source for tinting
                    Image {
                        id: iconMask
                        anchors.centerIn: parent
                        width: cellItem.iconSize
                        height: cellItem.iconSize
                        // The workspace object, not its key (T-080) — the icon
                        // is a field on it now. onStatusChanged catches a path
                        // that names a file which is not there and swaps in the
                        // placeholder, so a typo in config.json is visible as a
                        // wrong icon rather than as a gap in the bar.
                        source: Qt.resolvedUrl("../" + (Theme.iconFor(modelData) || Theme.fallbackIcon))
                        onStatusChanged: {
                            if (status === Image.Error) {
                                console.warn("SelectorBar: no icon at", source,
                                             "for workspace", modelData.key,
                                             "- falling back")
                                source = Qt.resolvedUrl("../" + Theme.fallbackIcon)
                            }
                        }
                        sourceSize.width: cellItem.iconSize * 2
                        sourceSize.height: cellItem.iconSize * 2
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                        visible: false

                        Behavior on width {
                            NumberAnimation {
                                duration: Theme.durTile
                                easing.type: Easing.Bezier
                                easing.bezierCurve: [0.22, 1.0, 0.28, 1.0, 1.0, 1.0]
                            }
                        }
                        Behavior on height {
                            NumberAnimation {
                                duration: Theme.durTile
                                easing.type: Easing.Bezier
                                easing.bezierCurve: [0.22, 1.0, 0.28, 1.0, 1.0, 1.0]
                            }
                        }
                    }

                    // Crisp icon glyph floating inside the glass sphere
                    MultiEffect {
                        anchors.centerIn: parent
                        width: iconMask.width
                        height: iconMask.height
                        source: iconMask
                        colorization: 1.0

                        // Bright, 2026-08-15 (user's call). With the bubbles
                        // gone from the unselected icons the glyph IS the
                        // element, so it carries the whole bar's legibility
                        // from the couch — it cannot be a 72%-opacity hint of
                        // an icon any more.
                        opacity: cellItem.selected ? 1.0 : (bar.focused ? 0.98 : 0.90)

                        colorizationColor: cellItem.selected
                            ? Qt.rgba(1.0, 0.99, 0.96, 1.0)
                            : (bar.focused ? Theme.bone
                                           : Qt.rgba(0.90, 0.87, 0.80, 1.0))

                        Behavior on colorizationColor {
                            ColorAnimation {
                                duration: Theme.durIcon
                                easing.type: Easing.InOutQuad
                            }
                        }
                        Behavior on opacity {
                            NumberAnimation {
                                duration: Theme.durIcon
                            }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            nav.switchWorkspace(modelData.id)
                            nav.returnToBar()
                        }
                    }
                }
            }
        }

        // ---- Why the icons have glass again (2026-08-15) ----
        //
        // A glass dissolve was run over this row once before and removed the
        // same day: every glyph turned into a rainbow smear. The diagnosis at
        // the time was "the effect needs area", which was only half right.
        //
        // The actual fault was that our port computed the refraction offset as
        // a raw scalar, where hyprglass computes it in PIXELS and then divides
        // by the element size. That makes a small element refract enormously —
        // every pixel of a 90px icon fell inside the bezel, so there was no
        // clear body left and only the chromatic fringing survived. Fixed in
        // liquid_glass.frag; a bubble and a page now refract proportionally.
        //
        // The size finding still stands as a constraint, which is why the
        // "bubble" preset thins the bezel and switches chromatic aberration OFF
        // entirely rather than reusing the page settings at a smaller size.
        //
        // The crisp glyph is drawn OVER its own sphere rather than being left
        // to the refraction, so it stays legible from the couch.
    }
}
