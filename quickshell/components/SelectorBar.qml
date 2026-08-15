// SelectorBar.qml — the workspace selector.
//
// Skinned to design/SKIN-CONTEXT.md. What changed from the old bar is entirely
// appearance; the navigation contract is untouched — Left/Right switches
// workspace, Down enters the grid, clicking a workspace jumps to it, and all of
// that still goes through `nav` exactly as before.
//
// The shape of it:
//   - A floating glass PILL inside the surface, not a full-width strip.
//   - Icons sit BARE in the pill. No bubble, no vessel, no border. The old
//     circular bubbles are gone deliberately — the mockup's selection cue is
//     the mercury body flowing underneath, and a bubble around every icon
//     fights it for attention.
//   - The pill retracts (276 -> 200 authored) and blurs harder when focus drops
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
    readonly property real pillWidth: count * cell + Math.max(0, count - 1) * gap + padX * 2
    readonly property real pillHeight: Theme.sf(focused ? Theme.barHeightFocused : Theme.barHeightDimmed)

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

        // ---- Mercury, under the icons ----
        //
        // Sits below the icon row in z-order on purpose: the selected icon
        // inverts to near-black and reads AS a hole punched in the mercury
        // body, which is the whole effect.
        Mercury {
            id: barMercury
            anchors.fill: parent
            running: true

            readonly property real bodyScale: bar.focused ? 1.0 : 0.74

            targetX: bar.padX + bar.activeIndex * (bar.cell + bar.gap) + bar.cell / 2
            targetY: pill.height / 2
            targetW: Theme.sf(214) * bodyScale
            targetH: Theme.sf(200) * bodyScale
            targetAlpha: bar.focused ? 1.0 : 0.5
        }

        // ---- Icons ----
        //
        // Each icon materialises individually off nav.pageRevealed, on the same
        // shared Theme.reveal* timings as the content page, so the row re-forms
        // in lockstep with the tiles below rather than snapping while the page
        // is still mid-transition.
        //
        // Note this is the ONE way to get glass onto the icons. hyprglass works
        // per Wayland surface and all seven icons live inside a single surface
        // (nuc-tv-shell-bar), so the compositor sees one pill, not seven icons.
        // Giving each icon its own layer surface would technically expose them
        // to hyprglass, but that means seven more layer-shell surfaces on a
        // shell that has had repeated trouble with surface lifecycle — not worth
        // it for a material effect a shader does here for nothing.
        Row {
            id: iconRow
            anchors.centerIn: parent
            spacing: bar.gap

            Repeater {
                model: nav.workspaces

                delegate: Item {
                    id: cellItem
                    readonly property bool selected: modelData.id === nav.activeWorkspace

                    // The Repeater's index, captured under a name of its own.
                    // Referring to bare `index` from inside GlassReveal below
                    // resolves to GlassReveal's OWN index property instead of
                    // this delegate's, which is a binding loop.
                    readonly property int cellIndex: index

                    width: bar.cell
                    height: pill.height

                    // ---- Materialise, per icon ----
                    // Staggered outward from the icon being selected, so the
                    // row re-forms around wherever the user just landed rather
                    // than always left-to-right.
                    GlassReveal {
                        id: reveal
                        revealed: nav.pageRevealed
                        index: Math.abs(cellItem.cellIndex - bar.activeIndex)
                        stagger: Theme.revealStagger
                        inDuration: Theme.revealIn
                        outStagger: Theme.revealOutStagger
                        outDuration: Theme.revealOut
                    }

                    readonly property real iconSize:
                        Theme.sf(bar.focused ? (selected ? Theme.barIconSelected : Theme.barIcon)
                                             : Theme.barIconDimmed)

                    // The bubble is the glass sphere. Sized off the icon so a
                    // bigger icon gets a bigger sphere, with room for a rim.
                    readonly property real bubbleFull: Math.min(width, height) * 0.92

                    // Animated for real, not via `scale`. `scale` is a transform,
                    // so the shader's fullSize never changes and the bezel is
                    // never recomputed — the rim would zoom instead of sweeping.
                    // See docs/GLASS.md.
                    //
                    // ---- Deliberately SHALLOW ----
                    // The bar is persistent chrome, and the mercury body sits
                    // directly behind these bubbles. An earlier version took
                    // the bubbles to zero on every page change, which uncovered
                    // the mercury for the length of the transition: the bar
                    // flashed bone-white mid-switch and then resolved back to
                    // glass. The bubbles must never fully clear their own
                    // mercury — hence 0.88 and 0.62 floors rather than 0.
                    readonly property real bubbleSize:
                        Math.max(1, bubbleFull * (cellItem.selected
                                                 ? (0.92 + 0.08 * reveal.progress)
                                                 : (0.80 + 0.20 * reveal.progress)))

                    // The icon is a white-on-transparent alpha mask, never a
                    // coloured sprite — the handoff doc is explicit about that.
                    // So it is loaded invisibly and MultiEffect tints it.
                    Image {
                        id: iconMask
                        anchors.centerIn: parent
                        width: cellItem.iconSize
                        height: cellItem.iconSize
                        source: Qt.resolvedUrl("../" + Theme.iconFor(modelData.key))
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

                    // ---- The bubble ----
                    //
                    // It refracts the WALLPAPER, sampled from the invisible
                    // frame-locked plate shell.qml renders on this surface.
                    //
                    // An earlier version gave every cell its own blur chain
                    // over its own icon, because the wallpaper was believed to
                    // be unreachable from here. That was wrong on both counts:
                    // the plate works (nav.globalTime frame-locks it), and the
                    // per-cell chains were 7 captures plus 14 shader passes
                    // plus 14 render targets, all live every frame, on a
                    // 2-core box. That was the icon stutter.
                    //
                    // Position is computed analytically from the pill and row
                    // offsets rather than mapToItem(), so it stays correct
                    // while the pill animates.
                    LiquidGlass {
                        anchors.centerIn: parent
                        width: cellItem.bubbleSize
                        height: cellItem.bubbleSize

                        source: bar.backdropSource
                        globalX: pill.x + iconRow.x + cellItem.x
                                 + (cellItem.width - width) / 2
                        globalY: pill.y + iconRow.y + cellItem.y
                                 + (cellItem.height - height) / 2
                        rootWidth: bar.width
                        rootHeight: bar.height

                        glassPreset: "bubble"
                        cornerRadius: width / 2
                        roundingPower: 2.0

                        // ---- Selected is the CLEAREST glass, not the thickest ----
                        //
                        // This was backwards: the selected bubble was the most
                        // opaque, so it covered its own mercury body hardest and
                        // the selection became the hardest thing on the bar to
                        // pick out. The mercury IS the selection indicator, so
                        // the selected bubble has to be the one you can see
                        // through — clear glass over the liquid, with the others
                        // frosted over dark background.
                        //
                        // Floors above zero regardless: going to zero during a
                        // page change uncovers the mercury completely and the
                        // bar flashes white.
                        glassOpacity: cellItem.selected
                            ? (0.20 + 0.18 * reveal.progress)
                            : (0.70 + 0.30 * reveal.progress)

                        // Warmer and stronger on the selected one so the rim
                        // still reads as a glass edge around the mercury rather
                        // than the bubble simply vanishing.
                        tintColor: cellItem.selected
                            ? Qt.rgba(0.831, 0.773, 0.663, 0.10)
                            : Qt.rgba(0.741, 0.718, 0.420, 0.20)
                    }

                    // The crisp glyph on top of its own sphere. hyprglass does
                    // the same for real windows — it renders the glass alone and
                    // Hyprland draws the window's surface over it, so the
                    // content is never itself refracted into mush. Here that
                    // keeps the icon legible from the couch, which is a hard
                    // requirement, while the refracted copy underneath supplies
                    // the halo and the sense of thickness.
                    MultiEffect {
                        anchors.centerIn: parent
                        width: iconMask.width
                        height: iconMask.height
                        source: iconMask
                        colorization: 1.0

                        // Floored, not faded to nothing. These are the only
                        // labels the bar has; blanking every icon on every
                        // workspace change leaves the user with an empty pill
                        // and no idea what they are scrolling through.
                        opacity: 0.55 + 0.45 * reveal.lateProgress

                        // Selected inverts to near-black so it punches through
                        // the mercury body underneath it.
                        colorizationColor: cellItem.selected
                            ? Theme.ink
                            : (bar.focused ? Qt.rgba(0.831, 0.773, 0.663, 0.82)
                                           : Qt.rgba(0.831, 0.773, 0.663, 0.45))

                        // The invert lands 140ms LATE when an icon becomes
                        // selected, so the mercury arrives underneath it before
                        // it flips. Inverting on time makes the icon look like
                        // it changed on its own and the mercury look like it is
                        // chasing it. Deselecting has no delay — the icon has
                        // to release the moment the body leaves, or two icons
                        // read as selected at once mid-flight.
                        Behavior on colorizationColor {
                            SequentialAnimation {
                                PauseAnimation {
                                    duration: cellItem.selected ? Theme.delayIconInvert : 0
                                }
                                ColorAnimation {
                                    duration: Theme.durIcon
                                    easing.type: Easing.InOutQuad
                                }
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
