// ContentGrid.qml — the workspace content area, skinned to design/SKIN-CONTEXT.md.
//
// Backdrop: the wallpaper, full bleed, under a flat scrim. The handoff doc's
// layered version (near-black upper third, image plate across the lower 62%, a
// horizon line, a breathing green bloom and a drifting haze band) was built and
// then removed on 2026-08-14 — on the real TV it read as a black half with a
// green smear through it. See the Backdrop section for the full note.
//
// ---- Layout ----
// Tiles are laid out ARITHMETICALLY here rather than by a Grid element, because
// the mercury has to know where each tile's centre is in order to fly to it.
// Both the tiles and the mercury read from the same tileX/tileY functions, so
// they cannot disagree.
//
// The tile size is now the mockup's authored 700x520 (scaled), replacing the
// old "derive the size from available space, then cap it at the 2x2 layout"
// logic. That cap existed so workspaces with fewer tiles didn't inflate them —
// a single Steam tile had become absurdly large. Fixed sizing gets the same
// result more directly: fewer tiles simply leave more space around themselves.
//
// ---- What this surface does NOT draw ----
// The workspace title and tile-count header are gone (`workspaceHeader: false`)
// and tiles have no labels. That is the doc's call, not an oversight.

import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import "root:/"
import "../workspaces"

Item {
    id: contentGrid

    property var nav: null
    readonly property var navRef: nav

    // ---- What page is DRAWN, versus what page is selected ----
    //
    // These are deliberately not the same thing. nav.activeWorkspace changes the
    // instant a key is pressed; displayedWorkspace lags behind it for the length
    // of the exit animation, so the outgoing page can actually be seen leaving
    // instead of being replaced on the same frame. Everything that draws reads
    // displayedWorkspace — read nav.activeWorkspace here and the old page's
    // tiles get swapped for the new ones mid-exit, which is exactly the pop that
    // the animation exists to remove.
    // Owned by nav now — the bar needs the same value for its exclusive zone,
    // and two copies advanced by two different signals is exactly how the panes
    // ended up re-tiling half a transition early.
    readonly property int displayedWorkspace: nav ? nav.displayedWorkspace : 1

    function configForWorkspace(id) {
        const list = nav ? nav.workspaces : []
        for (let i = 0; i < list.length; i++) {
            if (list[i].id === id) return list[i]
        }
        return null
    }

    readonly property var workspaceConfig: configForWorkspace(displayedWorkspace)
    readonly property var tiles: (workspaceConfig && workspaceConfig.type === "grid") ? workspaceConfig.tiles : []
    readonly property int tileCount: tiles ? tiles.length : 0

    // Terminal-ness of the page being DRAWN, not the one selected. Everything
    // that draws has to read this rather than nav.isTerminalWorkspace, for the
    // same reason as displayedWorkspace above: nav flips the instant a key is
    // pressed, so the outgoing page would lose its backdrop and its pane
    // droplets on the first frame of its own exit animation — which is exactly
    // the pop the transition exists to remove.
    readonly property bool displayedIsTerminal:
        !!(workspaceConfig && workspaceConfig.type === "terminal-layout")
    readonly property bool displayedIsUtil:
        !!(workspaceConfig && workspaceConfig.key === "util")

    // Columns come from the DISPLAYED page's tile count, not nav.gridColumns
    // (which tracks the selected one). Otherwise a 4-tile page on its way out
    // would re-flow into the incoming page's 2-column layout while still
    // visible, and the tiles would jump sideways as they faded.
    readonly property int cols: Math.max(1, nav ? nav.columnsForCount(tileCount) : 1)
    readonly property int rows: Math.max(1, Math.ceil(tileCount / cols))

    readonly property real tileW: Theme.sf(Theme.gridTileWidth)
    readonly property real tileH: Theme.sf(Theme.gridTileHeight)
    readonly property real gap: Theme.sf(Theme.gridGap)

    readonly property real gridW: cols * tileW + Math.max(0, cols - 1) * gap
    readonly property real gridLeft: (width - gridW) / 2

    // The mockup measures gridTop from the top of the SCREEN, and this surface
    // now IS full-screen: the bar stopped reserving space on grid workspaces
    // when it became a floating pill, so nothing pushes this surface down any
    // more. The authored value therefore applies directly.
    //
    // This previously subtracted the bar's height, and that was correct at the
    // time — the bar reserved 280px and the compositor placed this surface
    // below it. If the bar is ever made to reserve space on grid workspaces
    // again, this has to go back, or the top row of tiles slides up under the
    // pill.
    readonly property real gridTop: Theme.sf(Theme.gridTop)

    function tileX(i) { return gridLeft + (i % cols) * (tileW + gap) }
    function tileY(i) { return gridTop + Math.floor(i / cols) * (tileH + gap) }

    // Wallpaper path comes from config.json's "wallpaper" key. Drawn here, NOT
    // by a wallpaper daemon: this backdrop is opaque (it has to be — it is what
    // hides the desktop and any background app), so a hyprpaper/swww wallpaper
    // would never be visible behind it.
    //
    // Drawn full bleed. The handoff doc's "dune horizon plate" treatment (image
    // confined to the lower 62% under a black upper third) was built and removed
    // — see Backdrop.qml.
    readonly property string wallpaperSource: (nav.config && nav.config.wallpaper) ? nav.config.wallpaper : ""

    // ---- Backdrop ----
    // Shared with the bar's strip on the terminal workspaces — see Backdrop.qml
    // for what it draws and why it is as plain as it is.
    // ---- The backdrop, and the holes punched in it ----
    //
    // On the grid workspaces this is simply the page's wallpaper.
    //
    // On the TERMINAL workspaces it does a second job: it is the cover the pane
    // reveal uncovers. The panes are real Hyprland windows on a lower layer, so
    // nothing here can animate them — but this surface sits above them, so
    // painting the wallpaper across the screen hides them completely, and
    // punching an expanding droplet-shaped hole per pane uncovers them one at
    // a time. TerminalWorkspace supplies the mask; this inverts it.
    //
    // It works because the cover is pixel-identical to what is behind: both
    // this and shell.qml's background-layer wallpaper compose for the full
    // output at offset 0. That was NOT true until gridWindow stopped being
    // pushed down by the bar's exclusive zone — before that this copy composed
    // for a 179px-shorter screen, and switching into a terminal workspace
    // flashed a misaligned, differently-scaled duplicate of the background
    // across the top of the real one. That flash was the "top bar distortion".
    //
    // ---- ...and the same trick for APP windows (T-025) ----
    //
    // An app window is a Hyprland window on a lower layer exactly like a
    // terminal pane, so it gets exactly the same treatment: the backdrop stays
    // painted over it and a droplet-shaped hole opens where the window is. The
    // only difference is where the droplet is BORN — a pane materialises in
    // place, an app grows out of the tile that was pressed.
    //
    // The two masks are mutually exclusive by construction: nav refuses to
    // start a window reveal on a terminal workspace, and a page transition
    // cannot be in flight while an app is mapping.
    Item {
        id: backdropHost
        anchors.fill: parent
        visible: !contentGrid.displayedIsTerminal
                 || contentGrid.transitioning
                 || contentGrid.revealingWindow

        // Only masked while a terminal page is actually transitioning, or an
        // app window is revealing. The layer is a full-screen offscreen buffer,
        // so it is not something to leave switched on at rest.
        layer.enabled: (contentGrid.displayedIsTerminal && contentGrid.transitioning)
                       || contentGrid.revealingWindow
        layer.effect: MultiEffect {
            maskEnabled: true
            maskInverted: true
            maskSource: contentGrid.revealingWindow ? appReveal.holeMask
                                                    : terminalWorkspace.holeMask
        }

        Backdrop {
            id: bgBackdrop
            anchors.fill: parent
            source: contentGrid.wallpaperSource
            nav: contentGrid.navRef
        }
    }

    // ---- The shared blurred backdrop every glass element samples ----
    //
    // One blur for the whole shell, not one per element. hyprglass never
    // samples the raw desktop either — refracting a SHARP image is a warped
    // mirror, refracting a blurred one is frost. See docs/GLASS.md.
    //
    // `active` is gated on real visibility, and that is not a micro-optimisation:
    // a live ShaderEffectSource rebuilds its render target every frame for as
    // long as it exists, whether or not anything samples it. This shell has
    // already paid ~30% of a core once for leaving full-surface work running at
    // rest.
    GlassBackdrop {
        id: glassBackdrop
        anchors.fill: parent
        sourceItem: bgBackdrop
        active: contentGrid.visible && (contentGrid.nav ? contentGrid.nav.state !== "app_running" : true)

        // Half-res rather than quarter. At quarter-res on a 4K panel the frost
        // gradient inside a 110px icon bubble is only ~14 texels across and
        // visibly steps; half-res doubles that, and the small elements are
        // exactly where it shows.
        //
        // MEASURED 2026-08-15, don't re-derive it: quickshell sits at 21.7% of
        // one core at downscale 4 and 21.8% at downscale 2. The blur is not the
        // bottleneck — the animated background is. So the extra resolution is
        // free and there is no reason to run this coarse.
        downscale: 2
        blurRadius: 11
        // ~15fps. The tiles refracting it still animate at full rate.
        refreshInterval: 66
    }

    readonly property alias backdropSource: glassBackdrop.output

    // Halftone over the whole frame — but not over the hole. It is drawn on top
    // of the backdrop rather than inside it, so during a window reveal it would
    // lay the shell's dot pattern across the app showing through.
    Halftone {
        anchors.fill: parent
        variant: "frame"
        visible: !contentGrid.revealingWindow
    }

    // ---- Workspace page transition ----
    //
    // Hyprland's own `workspaces` animation leaf CANNOT do this, and it is worth
    // being precise about why, because it looks like it should. Workspace
    // animations move WINDOWS. The tiles are not windows — they are drawn inside
    // one layer surface (nuc-tv-shell-grid) which belongs to the MONITOR, not to
    // any workspace, and which never moves. Going from Media to Audio moves no
    // window at all on this shell, so the compositor has nothing to animate.
    // Same reason hyprglass cannot touch it: both pages are inside one surface,
    // and hyprglass works per surface.
    //
    // ---- Per element, not per screen (changed 2026-08-15) ----
    //
    // This was one fullscreen glass_dissolve.frag pass over the entire grid. The
    // whole screen warped and un-warped as a single sheet, so nothing
    // individually moved: it read as a shimmer, a stutter, not as an animation.
    //
    // Every tile now materialises on its own, staggered, by animating its own
    // rectangle while the glass material is painted on it — which is what makes
    // the refracting rim sweep across the content behind it. That is the actual
    // mechanism in the reference clip; the material itself has no notion of
    // time. See docs/GLASS.md and GlassReveal.qml.
    readonly property bool transitioning: nav ? nav.transitioning : false
    readonly property bool pageRevealed: nav ? nav.pageRevealed : true
    readonly property real dissolveDirection: nav ? nav.dissolveDirection : 1.0

    // ---- The app-window reveal (T-025) ----
    readonly property bool revealingWindow: nav ? nav.revealingWindow : false

    // Rects to uncover. nav hands over what `hyprctl clients` reported, or asks
    // for the whole screen when the geometry never arrived — it holds no screen
    // dimensions of its own, so the fullscreen case is resolved here.
    readonly property var windowRevealRects: {
        if (!nav) return []
        if (nav.windowRevealFullscreen) return [{ x: 0, y: 0, w: width, h: height }]
        // PHYSICAL -> LOGICAL, same as the terminal panes. This path was masked
        // until now because a fullscreen launch takes the branch above, which
        // was already in logical units — so only NON-fullscreen windows ever
        // showed the offset. See NavigationController.toLogicalRects (T-052).
        return nav.toLogicalRects(nav.appWindowRects)
    }

    // Hyprland does not round a fullscreen window, so neither may the hole. Any
    // mismatch between the hole's end state and the window's real geometry
    // leaves a sliver of backdrop over the corners at rest, and fullscreen is
    // the common case here — Kodi and every Chromium kiosk.
    readonly property int windowRevealRounding: {
        const r = windowRevealRects
        // Both sides logical now; this used to compare a PHYSICAL rect width
        // against a LOGICAL one, so any window wider than 1505 physical px read
        // as fullscreen and lost its rounding.
        if (r.length === 1 && r[0].w >= width - 1 && r[0].h >= height - 1) return 0
        return Theme.hyprRounding * (nav ? nav.physToLogical : 1)
    }

    // The droplet is born at the tile that was pressed — the same point the
    // mercury selection was sitting on, lift included, so the app grows out of
    // exactly the thing the user was looking at when they hit Enter. A window
    // that arrives from outside the shell has no seed tile and grows from its
    // own centre instead.
    readonly property real windowRevealSeedX: {
        const t = nav ? nav.revealSeedTile : -1
        if (t < 0 || t >= tileCount) return -1
        return tileX(t) + tileW / 2
    }
    readonly property real windowRevealSeedY: {
        const t = nav ? nav.revealSeedTile : -1
        if (t < 0 || t >= tileCount) return -1
        return tileY(t) + tileH / 2 + Theme.sf(Theme.gridSelectedLift)
    }

    // ---- Workspace Content Container ----
    Item {
        id: contentContainer
        anchors.fill: parent

        // Gone while an app window is revealing. What is on screen then is the
        // backdrop with a hole in it and the app behind — tiles drawn over that
        // would be a page the user has already left, sitting on top of the app
        // they just opened.
        visible: !contentGrid.revealingWindow

        // ---- Tiles ----
        Item {
            id: tileLayer
            anchors.fill: parent
            visible: !nav.isPCWorkspace && !nav.isUtilWorkspace && contentGrid.tileCount > 0

            // Mercury travels between tile centres in 2D, including diagonal jumps.
            // Behind the tiles, so a focused tile's transparent glass lets it read
            // as the tile's own fill.
            Mercury {
                id: gridMercury
                anchors.fill: parent

                // No point integrating springs for a body nobody can see.
                running: tileLayer.visible

                // The body is liquid GLASS, refracting the same shared
                // backdrop the tiles do. This item fills the whole surface, so
                // it needs no offset — srcRect defaults to the full texture.
                source: contentGrid.backdropSource
                tint: Qt.rgba(0.741, 0.718, 0.420, 0.16)

                readonly property int i: Math.min(Math.max(nav.focusedTile, 0),
                                                  Math.max(0, contentGrid.tileCount - 1))

                // ---- The droplet comes from the bar ----
                //
                // While focus is up in the selector this body is PARKED on the
                // active bar bubble, at the bubble's size, invisible. Pressing
                // Down makes it visible and re-targets it at the tile, so it
                // flies the whole way down as one liquid body instead of
                // fading in on top of a tile.
                //
                // It works because this surface spans the entire output — the
                // bar is a different Wayland surface and a Qt item cannot cross
                // that boundary, but it can start underneath it. The bar's own
                // mercury fades out at the same rate from the same point, so
                // the handover is invisible.
                //
                // Up from the top row runs it in reverse: the droplet flies
                // back up to the bubble and fades as it arrives.
                readonly property bool inGrid: nav.state === "grid"
                readonly property int barIndex: {
                    const ws = nav.workspaces
                    if (!ws) return 0
                    for (let k = 0; k < ws.length; k++)
                        if (ws[k].id === nav.activeWorkspace) return k
                    return 0
                }
                readonly property int barCount: nav.workspaces ? nav.workspaces.length : 6

                targetX: inGrid
                    ? contentGrid.tileX(i) + contentGrid.tileW / 2
                    : Theme.barBubbleCenterX(contentGrid.width, barCount, barIndex)
                targetY: inGrid
                    ? contentGrid.tileY(i) + contentGrid.tileH / 2
                      + Theme.sf(Theme.gridSelectedLift)
                    : Theme.barBubbleCenterY(true)
                targetW: inGrid ? contentGrid.tileH * Theme.gridBlobFraction * 1.02
                                : Theme.barBubbleBodySize(true)
                targetH: inGrid ? contentGrid.tileH * Theme.gridBlobFraction * 1.02
                                : Theme.barBubbleBodySize(true)

                targetAlpha: inGrid ? 1.0 : 0.0
            }

            Repeater {
                model: contentGrid.tiles

                delegate: Tile {
                    id: tileDelegate
                    x: contentGrid.tileX(index)
                    y: contentGrid.tileY(index)
                    width: contentGrid.tileW
                    height: contentGrid.tileH

                    label: modelData.label
                    icon: modelData.icon || modelData.id
                    // Offset so adjacent tiles never wear the same blob.
                    shapeIndex: index * 5 + nav.activeWorkspace * 2
                    focused: nav.state === "grid" && index === nav.focusedTile

                    // Materialise in reading order, and leave in the direction
                    // of travel: moving right, the leftmost tile goes first, so
                    // the page peels away the way the eye is already moving.
                    revealed: contentGrid.pageRevealed
                    revealIndex: contentGrid.dissolveDirection >= 0
                                 ? index
                                 : Math.max(0, contentGrid.tileCount - 1 - index)
                    dissolveDirection: contentGrid.dissolveDirection

                    backdropSource: contentGrid.backdropSource
                    globalX: x + (width - blobSize) / 2
                    globalY: y + (height - blobSize) / 2 + lift
                    rootWidth: contentGrid.width
                    rootHeight: contentGrid.height

                    onClicked: {
                        nav.state = "grid"
                        nav.focusedTile = index
                        nav.launchFocusedTile()
                    }
                }
            }
        }

        // Util Workspace — the settings menu (rewritten 2026-08-15).
        //
        // `backdropSource: backdropSource` used to be written here and it is a
        // self-binding: the right-hand side resolves to the property being
        // assigned, so it bound to itself and stayed null. Every LiquidGlass in
        // the util menu is gated on that being non-null, so the entire settings
        // page rendered as flat rectangles with no glass in it at all. Qualify
        // it — `contentGrid.` — the way the terminal one already did.
        UtilWorkspace {
            id: utilWorkspace
            anchors.fill: parent
            nav: contentGrid.navRef
            backdropSource: contentGrid.backdropSource
            visible: contentGrid.displayedIsUtil
        }

        // Terminal Workspace — supplies the droplet mask that uncovers the
        // panes, and the liquid rim that rides its edge. See backdropHost.
        TerminalWorkspace {
            id: terminalWorkspace
            anchors.fill: parent
            nav: contentGrid.navRef
            backdropSource: contentGrid.backdropSource
            workspaceId: contentGrid.displayedWorkspace
            revealed: contentGrid.pageRevealed
            visible: contentGrid.displayedIsTerminal
        }
    }

    // ---- The app-window droplet ----
    //
    // Outside contentContainer on purpose: that container is hidden for the
    // whole of this animation (see its `visible`), and the rim has to be drawn
    // over the masked backdrop rather than with the page content.
    //
    // Same component the terminal panes use. The seed is the only difference.
    // No `visible` gate, deliberately. The mask layer is invisible by its own
    // construction and the rim's alpha is sin(pi*progress) — zero at both ends
    // of the run — so this draws nothing at rest without being switched off.
    // Hiding the parent would also put the mask's layer render in question,
    // which is not something to leave to chance for a mask.
    WindowReveal {
        id: appReveal
        anchors.fill: parent
        rects: contentGrid.windowRevealRects
        revealed: contentGrid.nav ? contentGrid.nav.windowRevealed : false
        rounding: contentGrid.windowRevealRounding
        seedX: contentGrid.windowRevealSeedX
        seedY: contentGrid.windowRevealSeedY
        // Timings come from Theme via WindowReveal's defaults. To watch this
        // frame by frame, set `inDuration` here rather than editing Theme —
        // grim takes ~250ms and the real reveal is 280ms, so it cannot be
        // sampled at its shipping speed. Keep the matching allowance in
        // NavigationController.startWindowReveal in step if you do.
    }

    // The fullscreen dissolve pass that used to live here is GONE. It rendered
    // contentContainer into a ShaderEffectSource and ran glass_dissolve.frag
    // over the lot. Do not bring it back to "add a transition" — a single pass
    // over the whole surface is precisely why the old one read as a stutter,
    // and it also made per-element timing impossible. Each element animates
    // itself now.

    // ---- Bottom-right status block ----
    // Clock, date and VPN, positioned on the bottom right for couch legibility.
    Column {
        id: statusBlock
        // Displayed page, not the selected one — off nav.isTerminalWorkspace
        // the clock vanished on the first frame of the transition INTO a
        // terminal workspace, while the page it belongs to was still leaving.
        //
        // Also gone through a window reveal: it sits outside contentContainer,
        // so without this the clock would be left floating over the app coming
        // through the hole.
        visible: !contentGrid.displayedIsTerminal && !contentGrid.revealingWindow
        anchors.right: parent.right
        anchors.rightMargin: Theme.sf(140)
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Theme.sf(100)
        spacing: Theme.sf(16)

        property string currentTime: "00:00"
        property string currentDate: ""
        property string currentZone: ""

        Timer {
            interval: 1000
            running: true
            repeat: true
            triggeredOnStart: true
            onTriggered: {
                const now = new Date()
                statusBlock.currentTime = Qt.formatTime(now, "hh:mm")
                statusBlock.currentDate = Qt.formatDate(now, "ddd d MMM").toUpperCase()
                statusBlock.currentZone = Qt.formatDateTime(now, "t")
            }
        }

        Row {
            anchors.right: parent.right
            spacing: Theme.sf(24)

            Text {
                text: statusBlock.currentTime
                color: Theme.bone
                font.family: Theme.fontClock
                font.weight: Font.Light
                font.pixelSize: Theme.s(Theme.fsClock)
            }

            Text {
                anchors.bottom: parent.bottom
                anchors.bottomMargin: Theme.sf(34)
                text: statusBlock.currentZone
                color: Qt.rgba(0.831, 0.773, 0.663, 0.55)
                font.family: Theme.fontClock
                font.pixelSize: Theme.s(Theme.fsMeta)
                font.letterSpacing: Theme.sf(6)
            }
        }

        Text {
            anchors.right: parent.right
            text: statusBlock.currentDate
            color: Qt.rgba(0.831, 0.773, 0.663, 0.65)
            font.family: Theme.fontClock
            font.pixelSize: Theme.s(Theme.fsMeta)
            font.letterSpacing: Theme.sf(8)
        }

        VpnStatusIndicator {
            anchors.right: parent.right
            nav: contentGrid.navRef
        }
    }

    // PC Workspace: replaced with Rofi launcher
    PCWorkspace {
        id: pcWorkspace
        anchors.fill: parent
        visible: false
    }
}
