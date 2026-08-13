// ContentGrid.qml — T-012: basic tile grid for the active workspace.
// Embedded region within shell.qml's single root surface (see shell.qml's
// header comment for why this isn't its own PanelWindow, deviating from the
// ticket text). Positioned below the 70px selector bar, fills the rest.

import QtQuick

Item {
    id: contentGrid

    required property var nav

    readonly property var workspaceConfig: nav.currentWorkspaceConfig()
    readonly property var tiles: (workspaceConfig && workspaceConfig.type === "grid") ? workspaceConfig.tiles : []

    visible: tiles.length > 0

    Grid {
        anchors.centerIn: parent
        columns: nav.gridColumns
        spacing: 24

        Repeater {
            model: contentGrid.tiles
            delegate: Tile {
                label: modelData.label
                focused: nav.state === "grid" && index === nav.focusedTile
            }
        }
    }
}
