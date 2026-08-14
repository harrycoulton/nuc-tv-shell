// Halftone.qml — the dot dither that rides over the whole frame and over each
// tile blob.
//
// The handoff doc is explicit that this earns its place: "Keep it — it is what
// stops the glass reading as Apple." It is the cheapest element in the skin and
// the one most likely to get deleted as noise, so: it is not noise, it is the
// texture that makes the near-black read as a printed surface rather than as an
// empty framebuffer.
//
// Two deliberate deviations from the mockup's CSS:
//
// 1. The mockup uses `mix-blend-mode: overlay`. QML has no blend modes without
//    a dedicated shader pass, and over a near-black ground an overlay-blended
//    light dot and a low-opacity normally-blended one land in very nearly the
//    same place. Not worth a second full-screen pass on an Iris 640.
//
// 2. The dot pitch stays in DEVICE pixels rather than being scaled from the
//    authored 4K value. A dither is a screen-space texture: scaling 7px by 2/3
//    gives a 4.67px pitch, which cannot tile on a pixel grid and moires badly.
//    Constant pitch keeps it crisp at any resolution, which is the point.

import QtQuick
import "root:/"

Image {
    id: halftone

    // "frame" = bone dots over the backdrop, "tile" = near-black dots into the
    // tile glass. They are different textures, not the same one recoloured.
    property string variant: "frame"

    source: variant === "tile"
        ? Qt.resolvedUrl("../textures/halftone-tile.png")
        : Qt.resolvedUrl("../textures/halftone-frame.png")

    fillMode: Image.Tile
    // Tiled 1:1 — no filtering, or the dots blur into flat grey.
    smooth: false
    mipmap: false
    cache: true

    // Off by default — see Theme.halftoneEnabled for why. `visible: false`
    // rather than removing the callers, so it is one flag to bring back.
    visible: Theme.halftoneEnabled

    opacity: variant === "tile" ? Theme.halftoneTileOpacity : Theme.halftoneFrameOpacity
}
