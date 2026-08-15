// UtilWorkspace.qml — the Util workspace (3): a settings menu.
//
// A category column on the left, the selected category's controls on the right,
// both as glass cards in the shell's own skin. Sized for the couch.
//
// ---- Where the data comes from ----
// Volume and mute are LIVE from Quickshell's native Pipewire service.
// Everything else goes through system/settings.sh, returning JSON.
//
// ---- Navigation ----
// Up/Down move within the focused column, Right steps into the controls, Left
// (or Escape) steps back to the categories, Escape at the categories hands back
// to the selector bar. Keys arrive via nav's `utilKey` signal.

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import "root:/"
import "../components"

Item {
    id: root

    property var nav
    property var backdropSource: null

    readonly property string backend: "/home/camelandpigeon/nuc-tv-shell/system/settings.sh"

    // 0 = category column, 1 = controls
    property int column: 0
    property int catIndex: 0
    property int rowIndex: 0
    property string busy: ""

    readonly property bool isNavActive: (nav ? nav.state === "grid" : true)

    readonly property var categories: [
        { key: "volume",    label: "Volume" },
        { key: "audio",     label: "Audio Output" },
        { key: "wallpaper", label: "Wallpaper" },
        { key: "network",   label: "Network" },
        { key: "bluetooth", label: "Bluetooth" },
        { key: "vpn",       label: "VPN" },
        { key: "display",   label: "Display" },
        { key: "system",    label: "System" },
        { key: "power",     label: "Power" }
    ]
    readonly property string section: categories[catIndex] ? categories[catIndex].key : "volume"

    // Per-section state, filled by the backend.
    property var sectionData: ({})

    // ---- Audio: native, live ----
    PwObjectTracker {
        objects: [Pipewire.defaultAudioSink].filter(Boolean)
    }

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property int volumePct: (sink && sink.audio) ? Math.round(sink.audio.volume * 100) : 0
    readonly property bool muted: (sink && sink.audio) ? sink.audio.muted : false

    function setVolume(pct) {
        if (!sink || !sink.audio) return
        sink.audio.volume = Math.max(0, Math.min(100, pct)) / 100
    }

    // ---- Backend ----
    Process {
        id: getProc
        stdout: SplitParser {
            onRead: (line) => {
                try {
                    root.sectionData = JSON.parse(line)
                    root.busy = ""
                    if (root.section === "wallpaper" && root.nav) {
                        root.nav.setBackground(root.sectionData)
                    }
                } catch (e) { }
            }
        }
    }

    function refresh() {
        if (section === "volume") { sectionData = ({}); return }
        getProc.command = [backend, "get", section]
        getProc.running = false
        getProc.running = true
    }

    function act(action, value) {
        busy = action
        if (section === "wallpaper" && nav) {
            const VARIANTS = ["Drape", "Moiré", "Photocopy", "Hexfield", "Warp", "Vortex", "Weave"]
            const INKS = ["Mono", "Duotone", "Sand", "Riso CMY", "Heatmap"]
            const PITCHES = [0.5, 1.0, 1.5, 2.0, 2.5]
            const SPEEDS = [0.25, 0.5, 1.0, 1.5, 2.0]
            const GRAINS = [0.0, 0.25, 0.5, 0.75, 1.0]
            const BRIGHTNESSES = [0.5, 0.7, 0.9, 1.1, 1.3]

            if (action === "toggle-type") {
                const nextType = nav.bgType === "animated" ? "image" : "animated"
                nav.setBackground({ type: nextType })
            } else if (action === "cycle-variant") {
                const idx = Math.max(0, VARIANTS.indexOf(nav.bgVariant))
                const next = VARIANTS[(idx + 1) % VARIANTS.length]
                nav.setBackground({ variant: next })
            } else if (action === "cycle-ink") {
                const idx = Math.max(0, INKS.indexOf(nav.bgInk))
                const next = INKS[(idx + 1) % INKS.length]
                nav.setBackground({ ink: next })
            } else if (action === "cycle-pitch") {
                const cur = nav.bgPitch
                let idx = 0, minD = 999
                for (let i = 0; i < PITCHES.length; i++) {
                    const d = Math.abs(PITCHES[i] - cur)
                    if (d < minD) { minD = d; idx = i }
                }
                const next = PITCHES[(idx + 1) % PITCHES.length]
                nav.setBackground({ pitch: next })
            } else if (action === "cycle-speed") {
                const cur = nav.bgSpeed
                let idx = 0, minD = 999
                for (let i = 0; i < SPEEDS.length; i++) {
                    const d = Math.abs(SPEEDS[i] - cur)
                    if (d < minD) { minD = d; idx = i }
                }
                const next = SPEEDS[(idx + 1) % SPEEDS.length]
                nav.setBackground({ speed: next })
            } else if (action === "cycle-grain") {
                const cur = nav.bgGrain
                let idx = 0, minD = 999
                for (let i = 0; i < GRAINS.length; i++) {
                    const d = Math.abs(GRAINS[i] - cur)
                    if (d < minD) { minD = d; idx = i }
                }
                const next = GRAINS[(idx + 1) % GRAINS.length]
                nav.setBackground({ grain: next })
            } else if (action === "cycle-brightness") {
                const cur = nav.bgBrightness
                let idx = 0, minD = 999
                for (let i = 0; i < BRIGHTNESSES.length; i++) {
                    const d = Math.abs(BRIGHTNESSES[i] - cur)
                    if (d < minD) { minD = d; idx = i }
                }
                const next = BRIGHTNESSES[(idx + 1) % BRIGHTNESSES.length]
                nav.setBackground({ brightness: next })
            }
            nav.saveConfig()
        }
        getProc.command = value !== undefined
            ? [backend, "do", section, action, String(value)]
            : [backend, "do", section, action]
        getProc.running = false
        getProc.running = true
    }

    onSectionChanged: { rowIndex = 0; refresh() }
    onVisibleChanged: if (visible) refresh()
    Component.onCompleted: refresh()

    // Keep slow-changing sections refreshed while open (excluding wallpaper so user edits are not clobbered).
    Timer {
        interval: 5000
        running: root.visible && root.section !== "volume" && root.section !== "power" && root.section !== "wallpaper"
        repeat: true
        onTriggered: root.refresh()
    }

    // ---- Rows for the current section ----
    readonly property var rows: {
        const d = sectionData || {}
        const s = section
        const v = volumePct
        const m = muted
        const b = busy
        const n = nav
        switch (s) {
        case "volume":
            return [
                { label: "Volume", value: (m ? "muted" : v + "%"), action: "slider" },
                { label: m ? "Unmute" : "Mute", value: "", action: "mute" }
            ]
        case "audio":
            return (d.sinks || []).map(s => ({
                label: s.label, value: s.active ? "active" : "", action: "set", arg: s.name
            }))
        case "wallpaper": {
            const isAnim = n ? (n.bgType === "animated") : ((d.type || "animated") === "animated")
            const out = [
                { label: "Background mode", value: isAnim ? "Animated Y2K" : "Static photo", action: "toggle-type", toggle: true }
            ]
            if (isAnim) {
                out.push(
                    { label: "Plate / Pattern", value: n ? n.bgVariant : (d.variant || "Moiré"), action: "cycle-variant" },
                    { label: "Ink palette", value: n ? n.bgInk : (d.ink || "Duotone"), action: "cycle-ink" },
                    { label: "Pitch (density)", value: n ? Number(n.bgPitch).toFixed(1) : (d.pitch !== undefined ? Number(d.pitch).toFixed(1) : "2.0"), action: "cycle-pitch" },
                    { label: "Animation speed", value: n ? Number(n.bgSpeed).toFixed(2) + "x" : (d.speed !== undefined ? Number(d.speed).toFixed(2) + "x" : "1.00x"), action: "cycle-speed" },
                    { label: "Grain texture", value: n ? Number(n.bgGrain).toFixed(2) : (d.grain !== undefined ? Number(d.grain).toFixed(2) : "0.50"), action: "cycle-grain" },
                    { label: "Brightness", value: n ? Math.round(Number(n.bgBrightness) * 100) + "%" : (d.brightness !== undefined ? Math.round(Number(d.brightness) * 100) + "%" : "90%"), action: "cycle-brightness" }
                )
            } else {
                out.push({ label: "Image file", value: "dunes.jpg", action: "" })
            }
            return out
        }
        case "network": {
            const out = [{ label: "Wi-Fi", value: d.wifiEnabled ? "on" : "off", action: "toggle", toggle: true }]
            for (const n of (d.networks || [])) {
                out.push({
                    label: n.ssid,
                    value: n.active ? "connected" : (n.signal + "%"),
                    action: n.active ? "disconnect" : "connect",
                    arg: n.ssid
                })
            }
            return out
        }
        case "bluetooth": {
            const out = [
                { label: "Bluetooth", value: d.powered ? "on" : "off", action: "toggle", toggle: true },
                { label: "Scan for devices", value: b === "scan" ? "scanning…" : "", action: "scan" }
            ]
            for (const item of (d.devices || [])) {
                out.push({
                    label: item.name,
                    value: item.connected ? "connected" : "",
                    action: item.connected ? "disconnect" : "connect",
                    arg: item.mac
                })
            }
            if ((d.devices || []).length === 0) out.push({ label: "No paired devices", value: "", action: "" })
            return out
        }
        case "vpn":
            return [
                { label: "Status", value: d.status || "…", action: "" },
                { label: "Server", value: d.server || "—", action: "" },
                { label: "Location", value: (d.city && d.country) ? (d.city + ", " + d.country) : (d.country || "—"), action: "" },
                { label: "Protocol", value: d.protocol || "—", action: "" },
                { label: "Reconnect (new UK server)", value: "", action: "reconnect" },
                { label: d.connected ? "Disconnect" : "Connect (UK)", value: "", action: d.connected ? "disconnect" : "connect" }
            ]
        case "display": {
            const out = [{ label: "Current", value: d.current || "—", action: "" }]
            for (const m of (d.modes || [])) {
                out.push({ label: m.label, value: m.active ? "active" : "", action: "set", arg: m.mode })
            }
            return out
        }
        case "system":
            return [
                { label: "Animations", value: d.animations ? "on" : "off", action: "toggle-animations", toggle: true },
                { label: "Window blur", value: d.blur ? "on" : "off", action: "toggle-blur", toggle: true },
                { label: "Corner rounding", value: String(d.rounding !== undefined ? d.rounding : "—"), action: "cycle-rounding" },
                { label: "Window gaps", value: String(d.gaps !== undefined ? d.gaps : "—"), action: "cycle-gaps" },
                { label: "Reload Hyprland config", value: "", action: "reload" },
                { label: "Reload shell", value: "", action: "reload-shell" }
            ]
        case "power":
            return [
                { label: "Reboot", value: "", action: "reboot", confirm: true },
                { label: "Shut down", value: "", action: "poweroff", confirm: true },
                { label: "Log out", value: "", action: "logout", confirm: true }
            ]
        }
        return []
    }

    property string armed: ""

    function activateRow() {
        const r = rows[rowIndex]
        if (!r || !r.action) return

        if (section === "volume") {
            if (r.action === "mute" && sink && sink.audio) sink.audio.muted = !sink.audio.muted
            return
        }
        if (r.confirm && armed !== r.action) { armed = r.action; return }
        armed = ""

        if (r.action === "cycle-rounding") {
            const steps = [0, 8, 16, 24]
            const cur = parseInt(sectionData.rounding) || 0
            act("set-rounding", steps[(steps.indexOf(cur) + 1) % steps.length])
            return
        }
        if (r.action === "cycle-gaps") {
            const steps = [0, 6, 12, 20]
            const cur = parseInt(String(sectionData.gaps).split(" ")[0]) || 0
            act("set-gaps", steps[(steps.indexOf(cur) + 1) % steps.length])
            return
        }
        act(r.action, r.arg)
    }

    function handleKey(key) {
        armed = ""
        if (column === 0) {
            if (key === Qt.Key_Down)        catIndex = Math.min(categories.length - 1, catIndex + 1)
            else if (key === Qt.Key_Up)     { if (catIndex === 0) { if (nav) nav.state = "selector" } else catIndex-- }
            else if (key === Qt.Key_Right || key === Qt.Key_Return || key === Qt.Key_Enter) {
                if (rows.length > 0) { column = 1; rowIndex = 0 }
            }
            else if (key === Qt.Key_Escape) { if (nav) nav.state = "selector" }
            return
        }
        // Controls column
        if (key === Qt.Key_Down)       rowIndex = Math.min(rows.length - 1, rowIndex + 1)
        else if (key === Qt.Key_Up)    { if (rowIndex === 0) column = 0; else rowIndex-- }
        else if (key === Qt.Key_Left) {
            if (section === "volume" && rowIndex === 0) setVolume(volumePct - 5)
            else column = 0
        }
        else if (key === Qt.Key_Right) {
            if (section === "volume" && rowIndex === 0) setVolume(volumePct + 5)
            else activateRow()
        }
        else if (key === Qt.Key_Return || key === Qt.Key_Enter || key === Qt.Key_Space) activateRow()
        else if (key === Qt.Key_Escape) column = 0
    }

    Connections {
        target: root.nav
        ignoreUnknownSignals: true
        function onUtilKey(key) { root.handleKey(key) }
    }

    // ---------------------------------------------------------------- UI ----
    //
    // Skinned to the same language as the app bubbles (2026-08-15), because it
    // was the odd page out: flat opaque rectangles, an inverted bone fill for
    // focus, and no materialise. Three things came across from Tile.qml:
    //
    //   - The GLASS. Every card is the same LiquidGlass material as a tile,
    //     over the same shared blurred backdrop.
    //   - The MERCURY. Focus is the liquid body flowing between rows, not a
    //     block of colour appearing on one. As on the tiles, the focused card's
    //     own glass and border go transparent so the mercury reads as its fill
    //     rather than as something sitting inside a ring.
    //   - The DROPLET MATERIALISE. Real width and height expand from a 12% seed
    //     on the shared reveal curve, staggered down the column, with the same
    //     directional drift and late-resolving text.
    //
    // ---- Fixed slots, arithmetic layout ----
    // Cards are positioned by index rather than stacked in a Column, for the
    // reason ContentGrid gives: the mercury has to know where each card's
    // centre is, and a Column whose children are animating their own height
    // would also reflow on every frame of the materialise — the whole list
    // would slide about while it arrived.

    readonly property real padX: Theme.sf(160)
    readonly property real colW: Theme.sf(660)
    readonly property real rowH: Theme.sf(128)
    readonly property real cardGap: Theme.sf(28)
    readonly property real ctrlRowH: Theme.sf(112)
    readonly property real ctrlRowGap: Theme.sf(14)
    readonly property real panelPad: Theme.sf(40)
    readonly property real panelGap: Theme.sf(56)
    // Shared with the terminal panes, so the two pages start on the same line.
    readonly property real contentTop: Theme.contentTopPx()

    // Page transition state, shared with every other element on the page.
    readonly property bool pageRevealed: nav ? nav.pageRevealed : true
    readonly property real dissolveDir: nav ? nav.dissolveDirection : 1.0

    // The tiles' droplet curve, in one place so the two columns cannot drift
    // apart from each other or from the grid.
    function dropletScale(p) { return 0.12 + 0.88 * Math.pow(p, 0.75) }
    function driftFor(p) {
        return (1.0 - p) * Theme.sf(40) * (root.dissolveDir >= 0 ? -1.0 : 1.0)
    }

    Item {
        id: contentArea
        anchors.fill: parent
        anchors.topMargin: root.contentTop
        anchors.leftMargin: root.padX
        anchors.rightMargin: root.padX
        anchors.bottomMargin: Theme.sf(120)

        // ---- Category column ----
        Item {
            id: catColumn
            width: root.colW
            height: root.categories.length * root.rowH
                    + Math.max(0, root.categories.length - 1) * root.cardGap
            anchors.top: parent.top
            anchors.left: parent.left

            function slotY(i) { return i * (root.rowH + root.cardGap) }

            // The liquid selection, behind the cards so a focused card's
            // transparent glass lets it read as that card's own fill. Same
            // arrangement as the grid's mercury under the tiles.
            Mercury {
                id: catMercury
                anchors.fill: parent
                running: root.visible

                source: root.backdropSource
                globalX: root.padX
                globalY: root.contentTop
                rootWidth: root.width
                rootHeight: root.height

                targetX: root.colW / 2
                targetY: catColumn.slotY(root.catIndex) + root.rowH / 2
                targetW: root.colW * 0.99
                targetH: root.rowH * 0.94

                // Present but quiet when focus has stepped across into the
                // controls: it still says which category you are in, without
                // competing with the column that owns the keys.
                targetAlpha: !root.isNavActive ? 0.0
                           : root.column === 0 ? 1.0 : 0.45
                tint: Qt.rgba(0.741, 0.718, 0.420, root.column === 0 ? 0.35 : 0.18)
            }

            Repeater {
                model: root.categories.length

                delegate: Item {
                    id: catCard
                    required property int index

                    readonly property bool current: root.catIndex === index
                    readonly property bool focused: root.isNavActive && root.column === 0 && current

                    x: 0
                    y: catColumn.slotY(index)
                    width: root.colW
                    height: root.rowH

                    GlassReveal {
                        id: catReveal
                        revealed: root.pageRevealed
                        index: catCard.index
                        stagger: Theme.revealStagger
                        inDuration: Theme.revealIn
                        outStagger: Theme.revealOutStagger
                        outDuration: Theme.revealOut
                    }

                    readonly property real f: root.dropletScale(catReveal.progress)

                    // Real width and height, not `scale`. The glass shader
                    // recomputes its bezel from the element's actual size, so
                    // an animated size is what makes the rim sweep across the
                    // content behind it; a transform would only zoom a picture
                    // of the rim. See docs/GLASS.md.
                    Item {
                        id: catPill
                        width: Math.max(4, root.colW * catCard.f)
                        height: Math.max(4, root.rowH * catCard.f)
                        x: (parent.width - width) / 2 + root.driftFor(catReveal.progress)
                        y: (parent.height - height) / 2
                        opacity: Math.min(1.0, catReveal.progress * 3.0)

                        readonly property real globalLeft: root.padX + x
                        readonly property real globalTop: root.contentTop + catCard.y + y

                        LiquidGlass {
                            anchors.fill: parent
                            // Gone when focused so the mercury behind becomes
                            // this card's fill — the tiles' rule.
                            visible: !catCard.focused && root.backdropSource !== null
                            source: root.backdropSource
                            glassPreset: "tile"
                            cornerRadius: height / 2
                            roundingPower: 2.0
                            adaptiveBoost: 0.16 + 0.16 * (1.0 - catReveal.progress)
                            glassOpacity: Math.min(1.0, catReveal.progress * 1.4)
                            globalX: catPill.globalLeft
                            globalY: catPill.globalTop
                            rootWidth: root.width
                            rootHeight: root.height
                        }

                        // Fallback body for the case where the shared backdrop
                        // has not been bound yet, so the card is never an
                        // invisible hole.
                        Rectangle {
                            anchors.fill: parent
                            visible: !catCard.focused && root.backdropSource === null
                            radius: height / 2
                            gradient: Gradient {
                                GradientStop { position: 0.0; color: Qt.rgba(0.831, 0.773, 0.663, 0.14) }
                                GradientStop { position: 1.0; color: Qt.rgba(0.027, 0.035, 0.031, 0.55) }
                            }
                        }

                        // Legibility scrim.
                        //
                        // The tiles get away with pure glass because they hold
                        // a logo; these hold WORDS, and the animated background
                        // behind them swings from near-black to near-bone
                        // within the width of one pill. Bone text on unmodified
                        // glass therefore reads fine on half the row and
                        // vanishes on the other half — checked on the real
                        // panel, not assumed. This floors the contrast without
                        // touching the rim, which is where the glass actually
                        // reads.
                        //
                        // Lighter under focus, because the mercury is providing
                        // the body there and a scrim on top of it would mute
                        // the one thing that says where you are.
                        Rectangle {
                            anchors.fill: parent
                            radius: height / 2
                            color: Qt.rgba(0.027, 0.035, 0.031,
                                           catCard.focused ? 0.14 : 0.42)
                            Behavior on color { ColorAnimation { duration: Theme.durIcon } }
                        }

                        // Edge. Hairline at rest, a bright khaki rim when this
                        // card owns the keys — the same cue the selected bar
                        // bubble wears, rather than an inverted fill.
                        Rectangle {
                            anchors.fill: parent
                            radius: height / 2
                            color: "transparent"
                            border.width: catCard.focused ? Math.max(2, Theme.sf(3))
                                                          : Math.max(1, Theme.sf(2))
                            border.color: catCard.focused
                                ? Qt.rgba(0.88, 0.84, 0.48, 0.95)
                                : catCard.current ? Qt.rgba(0.831, 0.773, 0.663, 0.50)
                                                  : Qt.rgba(0.925, 0.906, 0.863, 0.24)
                            Behavior on border.color { ColorAnimation { duration: Theme.durIcon } }
                        }

                        // Organic blob marker, in place of an icon. The shell's
                        // vocabulary is off-round blobs and each one differs —
                        // the same rule the tiles follow, so the column reads as
                        // part of the same family without inventing nine icons
                        // that do not exist in quickshell/icons.
                        Blob {
                            anchors.verticalCenter: parent.verticalCenter
                            x: Theme.sf(46)
                            width: Theme.sf(34)
                            height: Theme.sf(34)
                            shapeIndex: catCard.index * 3 + 1
                            fillColor: catCard.focused ? Theme.bone
                                     : catCard.current ? Theme.khakiLight
                                                       : Qt.rgba(0.831, 0.773, 0.663, 0.38)
                            opacity: catReveal.lateProgress
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left
                            anchors.leftMargin: Theme.sf(110)
                            // Sized off the card's FINAL width, not the
                            // animating pill's. Bound to the pill it re-elides
                            // on every frame of the materialise, so a long
                            // label visibly ticks through "Bluetoo…" as it
                            // arrives.
                            width: root.colW - Theme.sf(150)
                            elide: Text.ElideRight
                            text: root.categories[catCard.index].label
                            color: Theme.bone
                            font.family: Theme.fontPrimary
                            font.pixelSize: Theme.sf(50)
                            font.weight: catCard.current ? Font.Bold : Font.Medium
                            // Resolves after the glass has formed, so the card
                            // arrives as a body with a label inside it rather
                            // than as one flat thing fading up.
                            opacity: catReveal.lateProgress
                        }
                    }
                }
            }
        }

        // ---- Controls panel ----
        //
        // The rows sit ON this panel's glass rather than each carrying their
        // own. Glass over glass reads as muddy, and nine category pills plus a
        // panel is already ten live ShaderEffects on a two-core box — see
        // ContentGrid's note on what full-surface work costs here.
        Item {
            id: ctrlPanel
            anchors.top: parent.top
            anchors.left: catColumn.right
            anchors.leftMargin: root.panelGap
            anchors.right: parent.right
            height: Math.min(parent.height,
                             root.rows.length * root.ctrlRowH
                             + Math.max(0, root.rows.length - 1) * root.ctrlRowGap
                             + 2 * root.panelPad)

            function slotY(i) { return root.panelPad + i * (root.ctrlRowH + root.ctrlRowGap) }

            GlassReveal {
                id: panelReveal
                revealed: root.pageRevealed
                index: 1
                stagger: Theme.revealStagger
                inDuration: Theme.revealIn
                outStagger: Theme.revealOutStagger
                outDuration: Theme.revealOut
            }

            readonly property real f: root.dropletScale(panelReveal.progress)

            // The panel materialises as its own droplet, at the same rate as
            // the cards. Its CONTENTS are laid out against the panel's full
            // rect, not against this animating body — otherwise every row
            // would slide as the container grew.
            Item {
                id: panelBody
                width: Math.max(4, parent.width * ctrlPanel.f)
                height: Math.max(4, parent.height * ctrlPanel.f)
                anchors.centerIn: parent
                opacity: Math.min(1.0, panelReveal.progress * 3.0)

                LiquidGlass {
                    anchors.fill: parent
                    visible: root.backdropSource !== null
                    source: root.backdropSource
                    // Large surface, so the full-strength preset rather than
                    // the toned-down tile one.
                    glassPreset: "surface"
                    cornerRadius: Theme.sf(40)
                    glassOpacity: Math.min(1.0, panelReveal.progress * 1.4)
                    globalX: root.padX + root.colW + root.panelGap
                             + (ctrlPanel.width - width) / 2
                    globalY: root.contentTop + (ctrlPanel.height - height) / 2
                    rootWidth: root.width
                    rootHeight: root.height
                }

                Rectangle {
                    anchors.fill: parent
                    visible: root.backdropSource === null
                    radius: Theme.sf(40)
                    color: Qt.rgba(0.028, 0.033, 0.028, 0.88)
                }

                Rectangle {
                    anchors.fill: parent
                    radius: Theme.sf(40)
                    color: "transparent"
                    border.width: Math.max(1, Theme.sf(2))
                    border.color: root.isNavActive && root.column === 1
                        ? Qt.rgba(0.831, 0.773, 0.663, 0.55)
                        : Qt.rgba(0.831, 0.773, 0.663, 0.26)
                    Behavior on border.color { ColorAnimation { duration: Theme.durIcon } }
                }
            }

            // Selection body for the rows, on the panel and under them.
            Mercury {
                id: rowMercury
                anchors.fill: parent
                running: root.visible && root.rows.length > 0

                source: root.backdropSource
                globalX: root.padX + root.colW + root.panelGap
                globalY: root.contentTop
                rootWidth: root.width
                rootHeight: root.height

                targetX: parent.width / 2
                targetY: ctrlPanel.slotY(Math.min(root.rowIndex, Math.max(0, root.rows.length - 1)))
                         + root.ctrlRowH / 2
                targetW: Math.max(0, parent.width - 2 * root.panelPad) * 0.99
                targetH: root.ctrlRowH * 0.92
                targetAlpha: (root.isNavActive && root.column === 1) ? 1.0 : 0.0
                tint: Qt.rgba(0.741, 0.718, 0.420, 0.32)
            }

            Repeater {
                model: root.rows.length

                delegate: Item {
                    id: rowCard
                    required property int index

                    readonly property var row: root.rows[index]
                    readonly property bool current: root.rowIndex === index
                    readonly property bool focused: root.isNavActive && root.column === 1 && current
                    readonly property bool inert: !row || !row.action

                    x: root.panelPad
                    y: ctrlPanel.slotY(index)
                    width: Math.max(0, ctrlPanel.width - 2 * root.panelPad)
                    height: root.ctrlRowH

                    // Rows materialise after the panel that holds them, so the
                    // container arrives first and the contents resolve inside
                    // it rather than everything appearing at once.
                    GlassReveal {
                        id: rowReveal
                        revealed: root.pageRevealed
                        index: 2 + rowCard.index
                        stagger: Theme.revealStagger
                        inDuration: Theme.revealIn
                        outStagger: Theme.revealOutStagger
                        outDuration: Theme.revealOut
                    }

                    readonly property real f: root.dropletScale(rowReveal.progress)

                    Item {
                        id: rowPill
                        width: Math.max(4, rowCard.width * rowCard.f)
                        height: Math.max(4, rowCard.height * rowCard.f)
                        x: (parent.width - width) / 2 + root.driftFor(rowReveal.progress)
                        y: (parent.height - height) / 2
                        opacity: Math.min(1.0, rowReveal.progress * 3.0)

                        // A tint rather than its own glass — see the panel's
                        // note. Transparent when focused so the mercury under
                        // it is the fill.
                        Rectangle {
                            anchors.fill: parent
                            radius: height / 2
                            color: rowCard.focused ? "transparent"
                                 : rowCard.current ? Qt.rgba(0.831, 0.773, 0.663, 0.07)
                                                   : "transparent"
                            border.width: rowCard.focused ? Math.max(2, Theme.sf(3)) : 0
                            border.color: rowCard.focused ? Qt.rgba(0.88, 0.84, 0.48, 0.95)
                                                          : "transparent"
                            Behavior on color { ColorAnimation { duration: 120 } }
                            Behavior on border.color { ColorAnimation { duration: 120 } }
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left
                            anchors.leftMargin: Theme.sf(36)
                            // Final width, not the animating pill's — see the
                            // category label's note on re-eliding.
                            width: rowCard.width * 0.60
                            elide: Text.ElideRight
                            opacity: rowReveal.lateProgress
                            text: {
                                const r = rowCard.row
                                if (!r) return ""
                                if (r.confirm && root.armed === r.action) return r.label + " — press again"
                                return r.label
                            }
                            color: rowCard.inert ? Theme.boneDim : Theme.bone
                            font.family: Theme.fontPrimary
                            font.pixelSize: Theme.sf(44)
                            font.weight: rowCard.focused ? Font.Bold : Font.Normal
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.right: parent.right
                            anchors.rightMargin: Theme.sf(36)
                            opacity: rowReveal.lateProgress
                            visible: !!rowCard.row && rowCard.row.value !== ""
                                     && !(root.section === "volume" && rowCard.index === 0)
                            text: rowCard.row ? rowCard.row.value : ""
                            color: (rowCard.row && (rowCard.row.value === "active"
                                                    || rowCard.row.value === "connected"
                                                    || rowCard.row.value === "on"))
                                ? Theme.green
                                : Theme.khakiLight
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.sf(38)
                        }

                        // Volume bar
                        Item {
                            visible: root.section === "volume" && rowCard.index === 0
                            opacity: rowReveal.lateProgress
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.right: parent.right
                            anchors.rightMargin: Theme.sf(36)
                            width: parent.width * 0.34
                            height: Theme.sf(18)

                            Rectangle {
                                anchors.fill: parent
                                radius: height / 2
                                color: Qt.rgba(0.831, 0.773, 0.663, 0.16)
                            }

                            Rectangle {
                                height: parent.height
                                width: parent.width * Math.max(0, Math.min(1, root.volumePct / 100))
                                radius: height / 2
                                color: root.muted ? Theme.boneDim : Theme.khakiLight
                                Behavior on width { NumberAnimation { duration: 120; easing.type: Easing.OutQuad } }
                            }

                            Text {
                                anchors.right: parent.left
                                anchors.rightMargin: Theme.sf(24)
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.muted ? "muted" : root.volumePct + "%"
                                color: Theme.khakiLight
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.sf(38)
                            }
                        }
                    }
                }
            }
        }
    }
}
