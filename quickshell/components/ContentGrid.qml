import QtQuick
import "../workspaces"

Item {
    id: contentGrid

    readonly property var workspaceConfig: nav.currentWorkspaceConfig()
    readonly property var tiles: (workspaceConfig && workspaceConfig.type === "grid") ? workspaceConfig.tiles : []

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
                    focused: nav.state === "grid" && index === nav.focusedTile
                }
            }
        }
    }

    // PC Workspace (Apps launcher with live search)
    PCWorkspace {
        id: pcWorkspace
        anchors.fill: parent
        visible: nav.activeWorkspace === 6
    }
}
