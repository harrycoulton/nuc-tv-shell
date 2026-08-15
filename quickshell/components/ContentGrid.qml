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
    property int displayedWorkspace: nav ? nav.activeWorkspace : 1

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
    Backdrop {
        anchors.fill: parent
        source: contentGrid.wallpaperSource
        nav: contentGrid.navRef
    }

    // Halftone over the whole frame.
    Halftone {
        anchors.fill: parent
        variant: "frame"
    }

    // ---- Workspace page transition: the glass dissolve ----
    //
    // Hyprland's own `workspaces` animation leaf CANNOT do this, and it is worth
    // being precise about why, because it looks like it should. Workspace
    // animations move WINDOWS. The tiles are not windows — they are drawn inside
    // one layer surface (nuc-tv-shell-grid) which belongs to the MONITOR, not to
    // any workspace, and which never moves. Going from Media to Audio moves no
    // window at all on this shell, so the compositor has nothing to animate.
    // Same reason hyprglass cannot touch this: both pages are inside one
    // surface, and hyprglass works per surface.
    //
    // So the glass has to be drawn here, and shaders/glass_dissolve.frag is it —
    // the real thing from CLAUDE.md's "Glass Dissolve" section (lens warp,
    // ripple, chromatic split) rather than a fade dressed up as one.
    //
    // The page content swaps at phase 0.5, which is where the shader's
    // distortion peaks and its alpha reaches zero. That is what makes this an
    // out-THEN-in rather than a crossfade: the outgoing page is genuinely gone
    // before the incoming one exists.
    property real dissolvePhase: 0.0
    property bool transitioning: false
    property real dissolveDirection: 1.0

    SequentialAnimation {
        id: pageDissolve

        ScriptAction { script: contentGrid.transitioning = true }

        // Out. Faster than the return: leaving should feel decisive.
        NumberAnimation {
            target: contentGrid
            property: "dissolvePhase"
            from: 0.0
            to: 0.5
            duration: 190
            easing.type: Easing.InQuad
        }

        // The swap, at peak warp and zero alpha.
        ScriptAction {
            script: contentGrid.displayedWorkspace = contentGrid.nav.activeWorkspace
        }

        // In. Longer, and eased out, so the new page settles rather than snaps.
        NumberAnimation {
            target: contentGrid
            property: "dissolvePhase"
            from: 0.5
            to: 1.0
            duration: 330
            easing.type: Easing.OutQuart
        }

        ScriptAction {
            script: {
                contentGrid.transitioning = false
                contentGrid.dissolvePhase = 0.0
            }
        }
    }

    Connections {
        target: contentGrid.nav
        function onActiveWorkspaceChanged() {
            // Which way along the bar, so the warp leans with the movement.
            contentGrid.dissolveDirection =
                contentGrid.nav.activeWorkspace >= contentGrid.displayedWorkspace ? 1.0 : -1.0
            pageDissolve.restart()
        }
    }

    // ---- Tiles ----
    Item {
        id: tileLayer
        anchors.fill: parent
        visible: !nav.isPCWorkspace && contentGrid.tileCount > 0

        // Mercury travels between tile centres in 2D, including diagonal jumps.
        // Behind the tiles, so a focused tile's transparent glass lets it read
        // as the tile's own fill.
        Mercury {
            id: gridMercury
            anchors.fill: parent

            // No point integrating springs for a body nobody can see.
            running: tileLayer.visible

            readonly property int i: Math.min(Math.max(nav.focusedTile, 0),
                                              Math.max(0, contentGrid.tileCount - 1))

            targetX: contentGrid.tileX(i) + contentGrid.tileW / 2
            targetY: contentGrid.tileY(i) + contentGrid.tileH / 2
                     + (nav.state === "grid" ? Theme.sf(Theme.gridSelectedLift) : 0)
            targetW: contentGrid.tileH * Theme.gridBlobFraction * 1.02
            targetH: contentGrid.tileH * Theme.gridBlobFraction * 1.02

            // Only present while focus is actually in the grid. It fades rather
            // than teleporting, so returning to the grid resumes from where the
            // body was left.
            targetAlpha: nav.state === "grid" ? 1.0 : 0.0
        }

        Repeater {
            model: contentGrid.tiles

            delegate: Tile {
                x: contentGrid.tileX(index)
                y: contentGrid.tileY(index)
                width: contentGrid.tileW
                height: contentGrid.tileH

                label: modelData.label
                icon: modelData.icon || modelData.id
                // Offset so adjacent tiles never wear the same blob.
                shapeIndex: index * 5 + nav.activeWorkspace * 2
                focused: nav.state === "grid" && index === nav.focusedTile

                onClicked: {
                    nav.state = "grid"
                    nav.focusedTile = index
                    nav.launchFocusedTile()
                }
            }
        }
    }

    // ---- The dissolve pass ----
    //
    // Only alive during a transition, and that gating is not a micro-optimisation
    // — a live ShaderEffectSource means an extra full-screen render target
    // rebuilt EVERY FRAME, forever, on an Iris Plus 640. The ambient background
    // animations already cost this shell ~30% of a core once for exactly that
    // kind of always-on full-surface work (checkpoint 19). `live` follows
    // `transitioning`, so the cost exists for ~520ms per workspace change and is
    // zero the rest of the time.
    //
    // hideSource swaps the real tile layer out for the shaded copy for the
    // duration, so the two are never on screen together.
    ShaderEffectSource {
        id: tileSource
        anchors.fill: parent
        sourceItem: tileLayer
        live: contentGrid.transitioning
        hideSource: contentGrid.transitioning
        visible: false
        recursive: false
    }

    ShaderEffect {
        anchors.fill: parent
        visible: contentGrid.transitioning
        blending: true

        property variant source: tileSource
        property real phase: contentGrid.dissolvePhase
        property real direction: contentGrid.dissolveDirection
        property real aspect: height > 0 ? width / height : 1.0

        fragmentShader: Qt.resolvedUrl("../shaders/glass_dissolve.frag.qsb")
    }

    // ---- Bottom-right status block ----
    // Clock, date and VPN, positioned on the bottom right for couch legibility.
    Column {
        id: statusBlock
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
                // Refreshed with the clock rather than evaluated once, so a
                // DST change or a timezone edit doesn't leave a stale label.
                statusBlock.currentZone = Qt.formatDateTime(now, "t")
            }
        }

        Row {
            anchors.right: parent.right
            spacing: Theme.sf(24)

            Text {
                text: statusBlock.currentTime
                color: Theme.bone
                font.family: Theme.fontPrimary
                font.weight: Font.Light
                font.pixelSize: Theme.s(Theme.fsClock)
            }

            Text {
                anchors.bottom: parent.bottom
                anchors.bottomMargin: Theme.sf(34)
                text: statusBlock.currentZone
                color: Qt.rgba(0.831, 0.773, 0.663, 0.55)
                font.family: Theme.fontMono
                font.pixelSize: Theme.s(Theme.fsMeta)
                font.letterSpacing: Theme.sf(6)
            }
        }

        Text {
            anchors.right: parent.right
            text: statusBlock.currentDate
            color: Qt.rgba(0.831, 0.773, 0.663, 0.65)
            font.family: Theme.fontMono
            font.pixelSize: Theme.s(Theme.fsMeta)
            font.letterSpacing: Theme.sf(8)
        }

        VpnStatusIndicator {
            anchors.right: parent.right
            nav: contentGrid.navRef
        }
    }

    // Util Workspace — the settings menu (rewritten 2026-08-15).
    //
    // Owns its own arrow-key handling via nav's `utilKey` signal, because it is
    // a two-column menu rather than a tile grid.
    UtilWorkspace {
        id: utilWorkspace
        anchors.fill: parent
        nav: contentGrid.navRef
        visible: nav.isUtilWorkspace
    }

    // PC Workspace: replaced with Rofi launcher
    PCWorkspace {
        id: pcWorkspace
        anchors.fill: parent
        visible: false
    }
}
