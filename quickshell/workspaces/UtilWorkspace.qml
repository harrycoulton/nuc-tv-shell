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

    readonly property real padX: Theme.sf(160)
    readonly property real colW: Theme.sf(660)
    readonly property real rowH: Theme.sf(128)
    readonly property real cardGap: Theme.sf(28)

    Item {
        anchors.fill: parent
        anchors.topMargin: Theme.sf(Theme.barSurfaceHeight)
        anchors.leftMargin: root.padX
        anchors.rightMargin: root.padX
        anchors.bottomMargin: Theme.sf(120)

        // ---- Category column ----
        Column {
            id: catColumn
            width: root.colW
            anchors.top: parent.top
            anchors.left: parent.left
            spacing: root.cardGap

            Repeater {
                model: root.categories.length

                delegate: Rectangle {
                    id: catCard
                    required property int index
                    readonly property bool current: root.catIndex === index
                    readonly property bool focused: root.isNavActive && root.column === 0 && current

                    GlassReveal {
                        id: catReveal
                        revealed: root.nav ? root.nav.pageRevealed : true
                        index: catCard.index
                        stagger: Theme.revealStagger
                        inDuration: Theme.revealIn
                        outStagger: Theme.revealOutStagger
                        outDuration: Theme.revealOut
                    }

                    width: catColumn.width
                    // Real height, animated — not `scale`. The glass shader
                    // recomputes its bezel from fullSize, so an actual size
                    // change is what makes the rim sweep across the row's
                    // content. A transform would just zoom it. See docs/GLASS.md.
                    height: Math.max(1, root.rowH * (0.20 + 0.80 * Math.pow(catReveal.progress, 0.80)))
                    opacity: Math.min(1.0, catReveal.progress * 2.5)
                    radius: height / 2

                    color: focused ? Theme.bone
                         : current ? Qt.rgba(0.055, 0.062, 0.050, 0.78)
                                   : Qt.rgba(0.035, 0.040, 0.035, 0.60)
                    border.width: 1.5
                    border.color: focused ? Theme.khakiLight
                                : current ? Qt.rgba(0.831, 0.773, 0.663, 0.55)
                                          : Qt.rgba(0.831, 0.773, 0.663, 0.22)

                    Behavior on color { ColorAnimation { duration: 140 } }
                    Behavior on border.color { ColorAnimation { duration: 140 } }

                    LiquidGlass {
                        anchors.fill: parent
                        visible: !catCard.focused && root.backdropSource !== null
                        source: root.backdropSource
                        glassPreset: "tile"
                        cornerRadius: height / 2
                        roundingPower: 2.0
                        glassOpacity: catReveal.progress
                        globalX: root.padX
                        globalY: Theme.sf(Theme.barSurfaceHeight) + index * (root.rowH + root.cardGap)
                        rootWidth: root.width
                        rootHeight: root.height
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.leftMargin: Theme.sf(48)
                        text: root.categories[catCard.index].label
                        color: catCard.focused ? Theme.ink : Theme.bone
                        font.family: Theme.fontPrimary
                        font.pixelSize: Theme.sf(50)
                        font.weight: catCard.current ? Font.Bold : Font.Medium
                    }
                }
            }
        }

        // ---- Controls panel ----
        Rectangle {
            id: ctrlPanel
            anchors.top: parent.top
            anchors.left: catColumn.right
            anchors.leftMargin: Theme.sf(56)
            anchors.right: parent.right
            height: Math.min(parent.height, rowColumn.implicitHeight + Theme.sf(80))
            radius: Theme.sf(40)
            color: Qt.rgba(0.028, 0.033, 0.028, 0.88)
            border.width: 1.5
            border.color: Qt.rgba(0.831, 0.773, 0.663, root.isNavActive && root.column === 1 ? 0.55 : 0.30)

            Behavior on border.color { ColorAnimation { duration: 140 } }

            GlassReveal {
                id: panelReveal
                revealed: root.nav ? root.nav.pageRevealed : true
                index: 1
                stagger: Theme.revealStagger
                inDuration: Theme.revealIn
                outStagger: Theme.revealOutStagger
                outDuration: Theme.revealOut
            }

            // The panel is large, so it gets the full-strength "surface"
            // preset rather than the toned-down tile one.
            LiquidGlass {
                anchors.fill: parent
                visible: root.backdropSource !== null
                source: root.backdropSource
                glassPreset: "surface"
                cornerRadius: Theme.sf(40)
                glassOpacity: panelReveal.progress
                globalX: root.padX + root.colW + Theme.sf(56)
                globalY: Theme.sf(Theme.barSurfaceHeight)
                rootWidth: root.width
                rootHeight: root.height
            }

            Column {
                id: rowColumn
                anchors.fill: parent
                anchors.margins: Theme.sf(40)
                spacing: Theme.sf(12)

                Repeater {
                    model: root.rows.length

                    delegate: Rectangle {
                        id: rowCard
                        required property int index
                        readonly property var row: root.rows[index]
                        readonly property bool current: root.rowIndex === index
                        readonly property bool focused: root.isNavActive && root.column === 1 && current
                        readonly property bool inert: !row || !row.action

                        // Rows materialise after the panel that holds them, so
                        // the container arrives first and the contents resolve
                        // inside it rather than everything appearing at once.
                        GlassReveal {
                            id: rowReveal
                            revealed: root.nav ? root.nav.pageRevealed : true
                            index: 2 + rowCard.index
                            stagger: Theme.revealStagger
                            inDuration: Theme.revealIn
                            outStagger: Theme.revealOutStagger
                            outDuration: Theme.revealOut
                        }

                        width: rowColumn.width
                        height: Math.max(1, root.rowH * 0.86 * (0.20 + 0.80 * Math.pow(rowReveal.progress, 0.80)))
                        opacity: Math.min(1.0, rowReveal.progress * 2.5)
                        radius: Theme.sf(20)

                        color: focused ? Theme.bone : "transparent"
                        border.width: 1.5
                        border.color: focused ? Theme.khakiLight : "transparent"

                        Behavior on color { ColorAnimation { duration: 120 } }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left
                            anchors.leftMargin: Theme.sf(32)
                            width: parent.width * 0.62
                            elide: Text.ElideRight
                            text: {
                                const r = rowCard.row
                                if (!r) return ""
                                if (r.confirm && root.armed === r.action) return r.label + " — press again"
                                return r.label
                            }
                            color: rowCard.focused ? Theme.ink
                                 : rowCard.inert  ? Theme.boneDim
                                                  : Theme.bone
                            font.family: Theme.fontPrimary
                            font.pixelSize: Theme.sf(44)
                            font.weight: rowCard.focused ? Font.Bold : Font.Normal
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.right: parent.right
                            anchors.rightMargin: Theme.sf(32)
                            visible: !!rowCard.row && rowCard.row.value !== "" && !(root.section === "volume" && rowCard.index === 0)
                            text: rowCard.row ? rowCard.row.value : ""
                            color: rowCard.focused ? Theme.ink
                                 : (rowCard.row && (rowCard.row.value === "active" || rowCard.row.value === "connected" || rowCard.row.value === "on"))
                                     ? Theme.green
                                     : Theme.khaki
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.sf(38)
                        }

                        // Volume bar
                        Item {
                            visible: root.section === "volume" && rowCard.index === 0
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.right: parent.right
                            anchors.rightMargin: Theme.sf(32)
                            width: parent.width * 0.34
                            height: Theme.sf(18)

                            Rectangle {
                                anchors.fill: parent
                                radius: height / 2
                                color: rowCard.focused ? Qt.rgba(0.04, 0.05, 0.04, 0.22)
                                                       : Qt.rgba(0.831, 0.773, 0.663, 0.16)
                            }

                            Rectangle {
                                height: parent.height
                                width: parent.width * Math.max(0, Math.min(1, root.volumePct / 100))
                                radius: height / 2
                                color: root.muted ? Theme.boneDim
                                     : rowCard.focused ? Theme.ink : Theme.khaki
                                Behavior on width { NumberAnimation { duration: 120; easing.type: Easing.OutQuad } }
                            }

                            Text {
                                anchors.right: parent.left
                                anchors.rightMargin: Theme.sf(24)
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.muted ? "muted" : root.volumePct + "%"
                                color: rowCard.focused ? Theme.ink : Theme.khaki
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
