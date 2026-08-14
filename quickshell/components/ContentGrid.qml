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

    // `nav` resolves to shell.qml's NavigationController by unqualified lookup
    // up the enclosing scope — that is how this file has always reached it.
    // Captured under a second name so children that have their OWN `nav`
    // property can be handed it without the assignment `nav: nav` resolving to
    // the child's own property and forming a binding loop.
    readonly property var navRef: nav

    readonly property var workspaceConfig: nav.currentWorkspaceConfig()
    readonly property var tiles: (workspaceConfig && workspaceConfig.type === "grid") ? workspaceConfig.tiles : []
    readonly property int tileCount: tiles ? tiles.length : 0

    readonly property int cols: Math.max(1, nav.gridColumns)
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
    // The skin gives it a specific job now. It is the "dune horizon plate" the
    // handoff doc leaves as a placeholder and asks for a render to be dropped
    // into — so it fills the lower 62% rather than the whole surface.
    readonly property string wallpaperSource: (nav.config && nav.config.wallpaper) ? nav.config.wallpaper : ""

    // ---- Backdrop ----
    //
    // One photograph, full bleed, and a flat scrim over it. That is all.
    //
    // This used to be a composed scene: a near-black plate over the top 38% of
    // the screen, the wallpaper confined to the lower 62% with a horizon line
    // across the join, a green radial bloom breathing above that line, and a
    // drifting haze band over the upper third. Ported faithfully from the
    // mockup, and on the actual TV it read as a black half with a green smear
    // through the middle rather than as a horizon — the user's words were "it
    // looks kind of weird". Removed on request (2026-08-14): use the picture we
    // already have and stop overlaying things on it.
    //
    // The animations went with it, which is also why the launcher no longer
    // costs ~30% of a core while it is on screen: the bloom and haze were
    // repainting the full surface every frame.
    //
    // If the layered look is ever wanted back, it is in git — the commit that
    // removed it is the one to revert, not a rewrite.
    Rectangle {
        anchors.fill: parent
        color: Theme.bg
    }

    Image {
        id: wallpaper
        anchors.fill: parent
        source: contentGrid.wallpaperSource
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: true
        // Only paint once decoded, so a slow or missing file shows the flat
        // background rather than a white flash.
        visible: status === Image.Ready
        // Decode at the real drawn size — a 4K photo scaled down by Qt without
        // this hint costs a lot of memory on a 16GB box.
        sourceSize.width: contentGrid.width
        sourceSize.height: contentGrid.height
    }

    // Flat, even scrim. Deliberately NOT a gradient: a gradient is what made the
    // old backdrop look like two stitched-together halves. This only exists so
    // bone-coloured tiles and labels stay legible over an arbitrary photograph,
    // so it is as light as it can be and still do that.
    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0.016, 0.020, 0.016, 0.55)
    }

    // Halftone over the whole frame.
    Halftone {
        anchors.fill: parent
        variant: "frame"
    }

    // ---- Tiles ----
    Item {
        id: tileLayer
        anchors.fill: parent
        visible: nav.activeWorkspace !== 6 && contentGrid.tileCount > 0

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

    // Util Workspace (Volume & VPN Live Monitor).
    // Not skinned in this pass — the handoff doc leaves the Util widget design
    // explicitly unresolved ("three placeholder rects only ... a later ticket").
    UtilWorkspace {
        id: utilWorkspace
        anchors.fill: parent
        visible: nav.activeWorkspace === 3
    }

    // PC Workspace: replaced with Rofi launcher
    PCWorkspace {
        id: pcWorkspace
        anchors.fill: parent
        visible: false
    }
}
