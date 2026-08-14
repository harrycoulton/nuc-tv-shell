import QtQuick
import "../workspaces"

Item {
    id: contentGrid

    // Reference height is 2160, used only for the backdrop's gradient sheen.
    readonly property real uiScale: height > 0 ? height / 2160 : 1.0

    // --- Tile sizing: derived from the space actually available ---
    //
    // Tiles used to be a fixed 480x420 regardless of resolution or tile count,
    // which left them floating in the middle of the screen surrounded by dead
    // space and made the icons look small on a TV. Now the grid decides how big
    // a tile can be so the whole set fills a target share of the surface, and
    // Tile.qml derives everything inside from that. No absolute pixel sizes and
    // no reference resolution anywhere in the chain.
    readonly property real gridWidthFraction: 0.74
    readonly property real gridHeightFraction: 0.82
    readonly property real tileAspect: 1.14        // width / height

    readonly property int tileCount: tiles ? tiles.length : 0
    readonly property int tileCols: Math.max(1, nav.gridColumns)
    readonly property int tileRows: Math.max(1, Math.ceil(tileCount / tileCols))

    readonly property real tileSpacing: width * 0.022

    // Height the tiles may occupy, then the width that implies at our aspect.
    // Take whichever constraint binds so the grid never overflows either axis.
    readonly property real maxTileHeight:
        (height * gridHeightFraction - tileSpacing * (tileRows - 1)) / tileRows
    readonly property real maxTileWidth:
        (width * gridWidthFraction - tileSpacing * (tileCols - 1)) / tileCols

    // CAP: a tile never grows beyond the size it would be in the 2x2 Media
    // layout. Without this, workspaces with fewer tiles inflate them to fill
    // the same area — a single Steam tile became absurdly large, and DJ's two
    // tiles were bigger than Media's four. The 2x2 case is the reference for
    // "correct tile size at couch distance", so it becomes the ceiling:
    // more tiles tile smaller, fewer tiles just leave more space around them.
    readonly property real capRows: 2
    readonly property real capCols: 2
    readonly property real capTileHeight:
        Math.min((height * gridHeightFraction - tileSpacing * (capRows - 1)) / capRows,
                 (width * gridWidthFraction - tileSpacing * (capCols - 1)) / capCols / tileAspect)

    readonly property real tileHeight:
        Math.max(1, Math.min(maxTileHeight, maxTileWidth / tileAspect, capTileHeight))
    readonly property real tileWidth: tileHeight * tileAspect

    readonly property var workspaceConfig: nav.currentWorkspaceConfig()
    readonly property var tiles: (workspaceConfig && workspaceConfig.type === "grid") ? workspaceConfig.tiles : []

    // Wallpaper path comes from config.json's "wallpaper" key. Drop a file in
    // and set that key — no wallpaper daemon involved, and deliberately so:
    // this backdrop is OPAQUE (it has to be, it's what hides the desktop and
    // any background app), so a hyprpaper/swww desktop wallpaper would never
    // be visible behind it. Drawing it here is the only thing that actually
    // shows. Falls back to the flat colour if the file is missing or unset.
    readonly property string wallpaperSource: (nav.config && nav.config.wallpaper) ? nav.config.wallpaper : ""

    // Solid TV Shell Backdrop (covers any background running app on this workspace)
    Rectangle {
        anchors.fill: parent
        color: "#0A0A0A"

        Image {
            id: wallpaper
            anchors.fill: parent
            source: contentGrid.wallpaperSource
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: true
            // Only paint once it's actually decoded, so a slow or missing file
            // shows the flat colour rather than a white flash.
            visible: status === Image.Ready
            // Decode at the real surface size — a 4K photo scaled down by Qt
            // without this hint costs a lot of memory on a 16GB-ish box.
            sourceSize.width: contentGrid.width
            sourceSize.height: contentGrid.height
        }

        // Scrim. Tiles and labels have to stay readable over an arbitrary
        // photo, so darken whatever is behind them rather than trusting the
        // image to be dark enough.
        Rectangle {
            anchors.fill: parent
            visible: wallpaper.status === Image.Ready
            color: "#000000"
            opacity: 0.55
        }

        // Subtle gradient sheen
        Rectangle {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: Math.round(420 * contentGrid.uiScale)
            gradient: Gradient {
                GradientStop { position: 0.0; color: "#141410" }
                GradientStop { position: 1.0; color: "transparent" }
            }
            opacity: wallpaper.status === Image.Ready ? 0.5 : 1.0
        }
    }

    // Standard tile grid (Media, DJ, Gaming)
    Item {
        anchors.fill: parent
        visible: nav.activeWorkspace !== 6 && contentGrid.tiles && contentGrid.tiles.length > 0

        Grid {
            anchors.centerIn: parent
            columns: nav.gridColumns
            spacing: contentGrid.tileSpacing

            Repeater {
                model: contentGrid.tiles
                delegate: Tile {
                    width: contentGrid.tileWidth
                    height: contentGrid.tileHeight
                    label: modelData.label
                    icon: modelData.icon || modelData.id
                    focused: nav.state === "grid" && index === nav.focusedTile
                    onClicked: {
                        nav.state = "grid"
                        nav.focusedTile = index
                        nav.launchFocusedTile()
                    }
                }
            }
        }
    }

    // Util Workspace (Volume & VPN Live Monitor)
    UtilWorkspace {
        id: utilWorkspace
        anchors.fill: parent
        visible: nav.activeWorkspace === 3
    }

    // PC Workspace (Apps launcher with live search)
    PCWorkspace {
        id: pcWorkspace
        anchors.fill: parent
        visible: nav.activeWorkspace === 6
    }
}
