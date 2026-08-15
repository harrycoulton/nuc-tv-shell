// Backdrop.qml — the shell's wallpaper, as one reusable piece.
//
// Supports both animated Y2K procedural shader backgrounds (7 plates, 5 ink palettes)
// and static image wallpapers.
//
// Two surfaces draw it and they must not drift apart:
//   - ContentGrid, full screen, behind the tiles on the grid workspaces
//   - the bar surface, as a short strip, on the terminal workspaces where the
//     panes occupy everything below the bar's reserved zone and the strip above
//     them would otherwise be bare compositor background

import QtQuick
import "root:/"

Item {
    id: backdrop

    property var nav: null

    // Background type: "animated" (default) or "image"
    readonly property string bgType: nav ? nav.bgType : "animated"

    readonly property string variant: nav ? nav.bgVariant : "Moiré"
    readonly property string ink: nav ? nav.bgInk : "Duotone"
    readonly property real pitch: nav ? nav.bgPitch : 2.0
    readonly property real speed: nav ? nav.bgSpeed : 1.0
    readonly property real grain: nav ? nav.bgGrain : 0.5
    readonly property real brightness: nav ? nav.bgBrightness : 0.9
    readonly property real warp: nav ? nav.bgWarp : 0.16

    // Absolute path or file:// URL for static wallpaper mode
    property string source: (nav && nav.config && nav.config.wallpaper) ? nav.config.wallpaper : ""

    // The size the background is composed for. Defaults to this item's own size.
    property real composeWidth: width
    property real composeHeight: height
    property real offsetX: 0
    property real offsetY: 0

    // NEVER pause on terminal workspaces so the animated background shines through translucent panes.
    property bool running: !nav || nav.isTerminalWorkspace || (nav.state !== "app_running")

    clip: true

    Rectangle {
        anchors.fill: parent
        color: Theme.bg
    }

    AnimatedBackground {
        id: animBg
        anchors.fill: parent
        visible: backdrop.bgType === "animated"
        running: backdrop.running && visible
        nav: backdrop.nav
        variant: backdrop.variant
        ink: backdrop.ink
        pitch: backdrop.pitch
        speed: backdrop.speed
        grain: backdrop.grain
        brightness: backdrop.brightness
        warp: backdrop.warp
        composeWidth: backdrop.composeWidth
        composeHeight: backdrop.composeHeight
        offsetX: backdrop.offsetX
        offsetY: backdrop.offsetY
    }

    Image {
        width: backdrop.composeWidth
        height: backdrop.composeHeight
        source: backdrop.source
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: true
        visible: backdrop.bgType === "image" && status === Image.Ready
        sourceSize.width: backdrop.composeWidth
        sourceSize.height: backdrop.composeHeight
    }

    // Scrim: lighter for animated shaders to keep crisp high-contrast duotone pop,
    // darker for static photography.
    Rectangle {
        anchors.fill: parent
        color: backdrop.bgType === "animated"
            ? Qt.rgba(0.016, 0.020, 0.016, 0.20)
            : Qt.rgba(0.016, 0.020, 0.016, 0.55)
    }
}
