import QtQuick
import "../workspaces"

Item {
    id: contentGrid

    readonly property var workspaceConfig: nav.currentWorkspaceConfig()
    readonly property var tiles: (workspaceConfig && workspaceConfig.type === "grid") ? workspaceConfig.tiles : []

    // Solid TV Shell Backdrop (covers any background running app on this workspace)
    Rectangle {
        anchors.fill: parent
        color: "#0A0A0A"

        // Subtle gradient sheen
        Rectangle {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 420
            gradient: Gradient {
                GradientStop { position: 0.0; color: "#141410" }
                GradientStop { position: 1.0; color: "transparent" }
            }
        }
    }

    // Standard tile grid (Media, DJ, Gaming)
    Item {
        anchors.fill: parent
        visible: nav.activeWorkspace !== 6 && contentGrid.tiles && contentGrid.tiles.length > 0

        Grid {
            anchors.centerIn: parent
            columns: nav.gridColumns
            spacing: 48

            Repeater {
                model: contentGrid.tiles
                delegate: Tile {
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
