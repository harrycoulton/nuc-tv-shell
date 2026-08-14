// PCWorkspace.qml — Application Launcher with Live Search for Workspace 6 (PC)
// Large 10-foot TV UI: Prominent Search Box, 5-column card grid, Dune/Liquid Glass styling.

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import "root:/"

Item {
    id: root

    readonly property int columns: 5

    readonly property var rawApps: DesktopEntries.applications.values || []

    property var allAppsList: []
    property var filteredAppsList: []

    function updateApps() {
        const raw = DesktopEntries.applications.values || []
        const list = []
        for (let i = 0; i < raw.length; i++) {
            const app = raw[i]
            if (!app || app.noDisplay) continue
            if (!app.name || app.name.trim().length === 0) continue
            if (app.id && (app.id.includes("url-handler") || app.id.includes("open-with"))) continue

            let resolvedIcon = ""
            if (app.icon) {
                try {
                    if (app.icon.startsWith("/") || Quickshell.hasThemeIcon(app.icon)) {
                        resolvedIcon = Quickshell.iconPath(app.icon, "")
                    }
                } catch (e) {
                    resolvedIcon = ""
                }
            }

            list.push({
                entry: app,
                id: app.id || "",
                name: app.name || "",
                genericName: app.genericName || app.comment || "",
                icon: resolvedIcon
            })
        }

        list.sort((a, b) => (a.name || "").localeCompare(b.name || "", undefined, { sensitivity: "base" }))
        allAppsList = list
        applyFilter()
    }

    function applyFilter() {
        const query = (nav && nav.searchQuery) ? nav.searchQuery.trim().toLowerCase() : ""
        if (query.length === 0) {
            filteredAppsList = allAppsList
        } else {
            filteredAppsList = allAppsList.filter(app => {
                const name = (app.name || "").toLowerCase()
                const gen = (app.genericName || "").toLowerCase()
                const id = (app.id || "").toLowerCase()
                return name.includes(query) || gen.includes(query) || id.includes(query)
            })
        }

        const count = filteredAppsList.length
        const cols = root.columns
        Qt.callLater(() => {
            if (nav) {
                nav.appsCount = count
                nav.appCols = cols
            }
        })
    }


    Connections {
        target: DesktopEntries
        function onApplicationsChanged() {
            updateApps()
        }
    }

    Component.onCompleted: {
        updateApps()
    }

    Connections {
        target: nav ? nav : null
        function onSearchQueryChanged() {
            applyFilter()
            if (gridView) gridView.currentIndex = 0
        }
        function onRequestLaunchApp(index) {
            launchApp(index)
        }
        function onFocusedTileChanged() {
            if (nav && nav.activeWorkspace === 6 && gridView) {
                gridView.currentIndex = nav.focusedTile
            }
        }
    }

    function launchApp(index) {
        if (index < 0 || !filteredAppsList || index >= filteredAppsList.length) return
        const item = filteredAppsList[index]
        console.log("Launching application:", item.name, "| id:", item.id)

        // Focus workspace 6 and release Quickshell's keyboard grab BEFORE
        // spawning — not after. The new window's own focus request can
        // otherwise race Quickshell's exclusive-keyboard-grab release,
        // leaving it mapped but never actually focused by Hyprland. See
        // NavigationController.beginAppLaunch()'s comment for how this was
        // confirmed live.
        if (nav) nav.beginAppLaunch()

        if (item.entry && item.entry.command && item.entry.command.length > 0) {
            appLaunchProcess.command = item.entry.command
            appLaunchProcess.running = true
        } else if (item.entry && item.entry.execString) {
            appLaunchProcess.command = ["sh", "-c", item.entry.execString]
            appLaunchProcess.running = true
        }
    }

    Process {
        id: appLaunchProcess
    }

    // Rich Dark Console Backdrop Surface
    Rectangle {
        anchors.fill: parent
        color: "#0C0C0A"
        opacity: 0.98

        // Subtle gradient sheen
        Rectangle {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 1
            color: "#282822"
        }
    }

    // Top Section Header with Prominent TV Search Bar
    Item {
        id: headerSection
        anchors.top: parent.top
        anchors.topMargin: 20
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: 80
        anchors.rightMargin: 80
        height: 72

        // Large TV Search Box
        Rectangle {
            id: searchBox
            anchors.fill: parent
            radius: 36
            color: (nav && nav.state === "grid") ? "#1C1C17" : "#161613"
            border.width: (nav && nav.state === "grid") ? 3.0 : 1.5
            border.color: (nav && nav.state === "grid") ? "#BDB76B" : "#33332D"

            Behavior on border.color { ColorAnimation { duration: 140 } }
            Behavior on color { ColorAnimation { duration: 140 } }

            // Inner subtle glow when active
            Rectangle {
                anchors.fill: parent
                anchors.margins: 3
                radius: 33
                color: "transparent"
                border.width: 2
                border.color: (nav && nav.state === "grid") ? "#4ADE80" : "transparent"
                opacity: (nav && nav.state === "grid") ? 0.3 : 0.0

                Behavior on opacity { NumberAnimation { duration: 140 } }
            }

            Row {
                anchors.left: parent.left
                anchors.leftMargin: 28
                anchors.verticalCenter: parent.verticalCenter
                spacing: 20

                // Search Icon (SVG magnifying glass)
                Canvas {
                    width: 28
                    height: 28
                    anchors.verticalCenter: parent.verticalCenter
                    onPaint: {
                        const ctx = getContext("2d")
                        ctx.reset()
                        ctx.strokeStyle = "#BDB76B"
                        ctx.lineWidth = 3
                        ctx.beginPath()
                        ctx.arc(11, 11, 8, 0, 2 * Math.PI)
                        ctx.moveTo(17, 17)
                        ctx.lineTo(25, 25)
                        ctx.stroke()
                    }
                }

                // Search Text / Placeholder
                Item {
                    height: 36
                    width: searchBox.width - 320
                    anchors.verticalCenter: parent.verticalCenter

                    Row {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2

                        Text {
                            id: searchText
                            text: (nav && nav.searchQuery && nav.searchQuery.length > 0) ? nav.searchQuery : ""
                            color: "#ECE7DC"
                            font.pixelSize: 26
                            font.weight: Font.DemiBold
                            visible: text.length > 0
                        }

                        // Blinking Cursor
                        Rectangle {
                            width: 3
                            height: 30
                            color: "#4ADE80"
                            visible: !!(nav && nav.state === "grid")
                            opacity: cursorTimer.cursorVisible ? 1.0 : 0.0

                            Timer {
                                id: cursorTimer
                                property bool cursorVisible: true
                                interval: 530
                                running: !!(nav && nav.state === "grid")
                                repeat: true
                                onTriggered: cursorVisible = !cursorVisible
                            }
                        }

                        Text {
                            text: "Type on keyboard to search..."
                            color: "#6E6E64"
                            font.pixelSize: 24
                            font.weight: Font.Normal
                            visible: !searchText.visible
                        }
                    }
                }
            }

            // Results Counter Badge (Right side of search box)
            Rectangle {
                anchors.right: parent.right
                anchors.rightMargin: 20
                anchors.verticalCenter: parent.verticalCenter
                width: badgeText.implicitWidth + 32
                height: 40
                radius: 20
                color: "#25251F"
                border.width: 1.5
                border.color: "#444438"

                Text {
                    id: badgeText
                    anchors.centerIn: parent
                    text: root.filteredAppsList.length + " APPS"
                    color: "#D4C98A"
                    font.pixelSize: 16
                    font.weight: Font.Bold
                    font.letterSpacing: 1.0
                }
            }
        }
    }

    // Main GridView of Applications
    GridView {
        id: gridView
        anchors.top: headerSection.bottom
        anchors.topMargin: 20
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 24
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: 80
        anchors.rightMargin: 80

        clip: true
        cellWidth: Math.floor(width / root.columns)
        cellHeight: 270
        model: root.filteredAppsList
        currentIndex: (nav && nav.state === "grid" && nav.activeWorkspace === 6) ? nav.focusedTile : -1

        delegate: Item {
            id: appDelegate
            width: gridView.cellWidth
            height: gridView.cellHeight

            readonly property bool isFocused: !!nav && nav.state === "grid" && nav.activeWorkspace === 6 && index === nav.focusedTile
            readonly property var appItem: modelData

            Rectangle {
                anchors.centerIn: parent
                width: parent.width - 24
                height: parent.height - 20
                radius: 22

                // Dune palette: dark sand surface with khaki/green focus
                color: appDelegate.isFocused ? "#2A2A22" : "#181815"
                border.width: appDelegate.isFocused ? 3.5 : 1.5
                border.color: appDelegate.isFocused ? "#BDB76B" : "#32322C"
                scale: appDelegate.isFocused ? 1.04 : 1.0

                Behavior on scale {
                    NumberAnimation { duration: 120; easing.type: Easing.OutQuad }
                }
                Behavior on color {
                    ColorAnimation { duration: 120 }
                }
                Behavior on border.color {
                    ColorAnimation { duration: 120 }
                }

                // Inner glow on focus
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 3
                    radius: 19
                    color: "transparent"
                    border.width: 2
                    border.color: appDelegate.isFocused ? "#4ADE80" : "transparent"
                    opacity: appDelegate.isFocused ? 0.35 : 0.0

                    Behavior on opacity {
                        NumberAnimation { duration: 120 }
                    }
                }

                // App Icon Container
                Rectangle {
                    id: iconContainer
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: parent.top
                    anchors.topMargin: 24
                    width: 90
                    height: 90
                    radius: 20
                    color: appDelegate.isFocused ? "#38382E" : "#22221D"
                    border.width: 1.5
                    border.color: appDelegate.isFocused ? "#BDB76B" : "#3A3A32"

                    Image {
                        id: iconImg
                        anchors.centerIn: parent
                        width: 66
                        height: 66
                        fillMode: Image.PreserveAspectFit
                        source: appItem.icon || ""
                        sourceSize.width: 132
                        sourceSize.height: 132
                        smooth: true
                        visible: status === Image.Ready
                    }

                    Text {
                        anchors.centerIn: parent
                        visible: iconImg.status !== Image.Ready
                        text: (appItem.name && appItem.name.length > 0) ? appItem.name.charAt(0).toUpperCase() : "?"
                        color: appDelegate.isFocused ? "#4ADE80" : "#BDB76B"
                        font.pixelSize: 42
                        font.weight: Font.Bold
                    }
                }

                // App Name
                Text {
                    id: nameText
                    anchors.top: iconContainer.bottom
                    anchors.topMargin: 14
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    text: appItem.name || ""
                    color: appDelegate.isFocused ? "#ECE7DC" : "#ECE7DCB3"
                    font.pixelSize: 22
                    font.weight: Font.DemiBold
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                }

                // App Category / Generic Subtitle
                Text {
                    anchors.top: nameText.bottom
                    anchors.topMargin: 4
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    text: appItem.genericName || appItem.id || ""
                    color: "#A4A494"
                    font.pixelSize: 15
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    opacity: 0.8
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    hoverEnabled: true
                    onClicked: {
                        if (nav) nav.focusedTile = index
                        root.launchApp(index)
                    }
                    onEntered: {
                        if (nav && nav.state === "grid") {
                            nav.focusedTile = index
                        }
                    }
                }
            }
        }
    }

    // Empty State (when search query yields 0 results)
    Item {
        anchors.centerIn: parent
        width: 800
        height: 240
        visible: root.filteredAppsList.length === 0

        Rectangle {
            anchors.fill: parent
            radius: 28
            color: "#161613"
            border.width: 2
            border.color: "#383830"

            Column {
                anchors.centerIn: parent
                spacing: 16

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "No applications found"
                    color: Theme.bone
                    font.pixelSize: 28
                    font.weight: Font.Bold
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "No matches for \"" + (nav ? nav.searchQuery : "") + "\""
                    color: "#BDB76B"
                    font.pixelSize: 20
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "Press Backspace to edit search, or Escape to clear"
                    color: "#8E8E82"
                    font.pixelSize: 17
                }
            }
        }
    }
}
