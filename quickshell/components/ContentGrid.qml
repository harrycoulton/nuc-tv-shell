// ContentGrid.qml — the workspace content area, skinned to design/SKIN-CONTEXT.md.
//
// Backdrop, per the handoff doc: flat near-black above, a dune-horizon image
// plate across the lower 62%, a 1px khaki/bone horizon line, a slow green bloom
// above it, a drifting haze band, and the halftone dither over everything.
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
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#0A0B0A" }
            GradientStop { position: 0.5; color: Theme.bg }
            GradientStop { position: 1.0; color: Theme.bgLow }
        }
    }

    // Dune plate — lower 62% of the SCREEN. This surface's bottom is the
    // screen's bottom, so anchoring to the bottom and taking the fraction of
    // screen height puts the horizon exactly where the mockup has it.
    Item {
        id: dunePlate
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: Theme.screenHeight * Theme.duneHeightFraction
        clip: true

        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0.00; color: Theme.surface }
                GradientStop { position: 0.62; color: "#060706" }
                GradientStop { position: 1.00; color: Theme.bgLow }
            }
        }

        Image {
            id: wallpaper
            anchors.fill: parent
            source: contentGrid.wallpaperSource
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: true
            // Only paint once decoded, so a slow or missing file shows the
            // gradient rather than a white flash.
            visible: status === Image.Ready
            // Decode at the real drawn size — a 4K photo scaled down by Qt
            // without this hint costs a lot of memory on a 16GB box.
            sourceSize.width: dunePlate.width
            sourceSize.height: dunePlate.height
        }

        // Fade the plate down into the near-black rather than letting it end on
        // a hard edge, and keep the tiles readable over an arbitrary photo.
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0.00; color: Qt.rgba(0.016, 0.020, 0.016, 0.45) }
                GradientStop { position: 0.62; color: Qt.rgba(0.016, 0.020, 0.016, 0.82) }
                GradientStop { position: 1.00; color: Qt.rgba(0.016, 0.020, 0.016, 0.96) }
            }
        }

        // 1px horizon line along the top of the plate.
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: 1
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.00; color: "transparent" }
                GradientStop { position: 0.28; color: Qt.rgba(0.741, 0.718, 0.420, 0.35) }
                GradientStop { position: 0.50; color: Qt.rgba(0.925, 0.906, 0.863, 0.42) }
                GradientStop { position: 0.72; color: Qt.rgba(0.741, 0.718, 0.420, 0.35) }
                GradientStop { position: 1.00; color: "transparent" }
            }
        }
    }

    // Green bloom sitting just above the horizon, breathing slowly.
    //
    // The mockup gets its softness from `filter: blur(130px)`. Without that
    // blur this is a hard-edged green pill lying across the middle of the
    // screen — which is exactly how it first rendered. The blur is not optional
    // decoration here, it IS the element.
    //
    // Structured so the blurred SOURCE never changes: the breathing animates
    // the effect's opacity, not the rectangle underneath it. Animating the
    // source would re-run the blur every frame, which is real cost on an
    // Iris 640 for something meant to be ambient.
    // Built as a real RADIAL GRADIENT rather than a blurred rectangle. The CSS
    // is `radial-gradient(closest-side, rgba(74,222,128,.2), transparent)` —
    // the falloff is the gradient itself, and the blur only softens what is
    // already soft. Approximating it as a solid rect plus a blur pass gave a
    // hard-edged green slab lying across the middle of the screen, because a
    // 64px blur does nothing to the interior of a 1400px-wide solid.
    //
    // This version costs one gradient-filled ellipse and no offscreen pass.
    Item {
        id: bloom
        anchors.horizontalCenter: parent.horizontalCenter
        width: parent.width * 0.56
        height: Theme.sf(320)
        y: dunePlate.y - height * 0.44

        Shape {
            // Drawn as a CIRCLE at the item's height, then stretched
            // horizontally — Shape's RadialGradient is circular, and the
            // mockup's is a wide ellipse.
            width: bloom.height
            height: bloom.height
            anchors.centerIn: parent
            preferredRendererType: Shape.CurveRenderer

            transform: Scale {
                origin.x: bloom.height / 2
                origin.y: bloom.height / 2
                xScale: bloom.width / bloom.height
                yScale: 1.0
            }

            ShapePath {
                strokeColor: "transparent"
                fillGradient: RadialGradient {
                    centerX: bloom.height / 2
                    centerY: bloom.height / 2
                    centerRadius: bloom.height / 2
                    focalX: centerX
                    focalY: centerY
                    GradientStop { position: 0.0; color: Qt.rgba(0.290, 0.871, 0.502, 0.20) }
                    GradientStop { position: 1.0; color: Qt.rgba(0.290, 0.871, 0.502, 0.0) }
                }

                startX: bloom.height / 2
                startY: 0
                PathArc {
                    x: bloom.height / 2; y: bloom.height
                    radiusX: bloom.height / 2; radiusY: bloom.height / 2
                    direction: PathArc.Clockwise
                }
                PathArc {
                    x: bloom.height / 2; y: 0
                    radiusX: bloom.height / 2; radiusY: bloom.height / 2
                    direction: PathArc.Clockwise
                }
            }
        }

        // Gated on visibility. An ambient animation that keeps running while
        // the grid is hidden repaints the whole 2560x1440 surface every frame
        // behind a fullscreen app, for something nobody can see.
        SequentialAnimation on opacity {
            running: contentGrid.visible
            loops: Animation.Infinite
            NumberAnimation {
                from: Theme.bloomOpacityLow; to: Theme.bloomOpacityHigh
                duration: 9000; easing.type: Easing.InOutQuad
            }
            NumberAnimation {
                from: Theme.bloomOpacityHigh; to: Theme.bloomOpacityLow
                duration: 9000; easing.type: Easing.InOutQuad
            }
        }
    }

    // Drifting haze band across the upper third. Same story as the bloom — the
    // mockup blurs it by 80px, and unblurred it is a visible grey stripe.
    Rectangle {
        id: hazeSource
        anchors.left: parent.left
        anchors.right: parent.right
        y: parent.height * 0.08
        height: parent.height * 0.34
        visible: false
        layer.enabled: true
        gradient: Gradient {
            GradientStop { position: 0.0; color: "transparent" }
            GradientStop { position: 0.5; color: Qt.rgba(0.925, 0.906, 0.863, 0.045) }
            GradientStop { position: 1.0; color: "transparent" }
        }
    }

    MultiEffect {
        source: hazeSource
        y: hazeSource.y
        width: hazeSource.width
        height: hazeSource.height
        blurEnabled: true
        blur: 1.0
        blurMax: 48
        opacity: 0.5

        // Gated on visibility, same reason as the bloom.
        SequentialAnimation on x {
            running: contentGrid.visible
            loops: Animation.Infinite
            NumberAnimation {
                from: -contentGrid.width * 0.02; to: contentGrid.width * 0.03
                duration: Theme.hazeSeconds * 500; easing.type: Easing.InOutSine
            }
            NumberAnimation {
                from: contentGrid.width * 0.03; to: -contentGrid.width * 0.02
                duration: Theme.hazeSeconds * 500; easing.type: Easing.InOutSine
            }
        }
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

    // ---- Bottom-left status block ----
    // Clock, date and VPN, as the mockup places them. This moved out of the
    // selector bar: the skin's bar holds icons and nothing else.
    //
    // Consequence worth knowing: this lives on the GRID surface, which is not
    // mapped on the terminal workspaces (5 and 7), so the clock and VPN readout
    // are not visible there. Putting them on the always-mapped bar surface
    // instead would contradict the bar's design.
    Column {
        id: statusBlock
        anchors.left: parent.left
        anchors.leftMargin: Theme.sf(150)
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Theme.sf(126)
        spacing: Theme.sf(14)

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
            spacing: Theme.sf(22)

            Text {
                text: statusBlock.currentTime
                color: Theme.bone
                font.family: Theme.fontPrimary
                font.weight: Font.Light
                font.pixelSize: Theme.s(Theme.fsClock)
            }

            Text {
                anchors.bottom: parent.bottom
                anchors.bottomMargin: Theme.sf(18)
                text: statusBlock.currentZone
                color: Qt.rgba(0.925, 0.906, 0.863, 0.38)
                font.family: Theme.fontMono
                font.pixelSize: Theme.s(Theme.fsMeta)
                font.letterSpacing: Theme.sf(5)
            }
        }

        Text {
            text: statusBlock.currentDate
            color: Qt.rgba(0.925, 0.906, 0.863, 0.48)
            font.family: Theme.fontMono
            font.pixelSize: Theme.s(Theme.fsMeta)
            font.letterSpacing: Theme.sf(7)
        }

        VpnStatusIndicator {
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

    // PC Workspace (apps launcher with live search). Also not skinned yet — the
    // mockup's 6-column blob launcher is a separate job from the standard grid.
    PCWorkspace {
        id: pcWorkspace
        anchors.fill: parent
        visible: nav.activeWorkspace === 6
    }
}
