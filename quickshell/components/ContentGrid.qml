import QtQuick
import "../workspaces"

Item {
    id: contentGrid

    // Reference height is 2160, so uiScale is 1.0 at 4K, 0.667 at 1440p and
    // 0.5 at 1080p. Everything sized off this keeps its physical size on the
    // TV regardless of the resolution the panel is driven at.
    readonly property real uiScale: height > 0 ? height / 2160 : 1.0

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
            spacing: Math.round(48 * contentGrid.uiScale)

            Repeater {
                model: contentGrid.tiles
                delegate: Tile {
                    uiScale: contentGrid.uiScale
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
