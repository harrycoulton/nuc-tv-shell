// UtilWorkspace.qml — the Util workspace (3): a settings menu.
//
// A category column on the left, the selected category's controls on the right,
// both as glass cards in the shell's own skin. Arrow-key driven, sized for the
// couch. This replaces a brief detour through a Rofi menu — Rofi is the right
// tool for the app launcher, but settings want state ON SCREEN (what the volume
// IS, whether the VPN is up) rather than a list you filter by typing.
//
// ---- Where the data comes from ----
// Volume and mute are LIVE from Quickshell's native Pipewire service: no polling
// and no shelling out, and writing to `audio.volume` applies immediately.
//
// Everything else goes through system/settings.sh, a headless backend with
// `get <section>` / `do <section> <action> [value]` returning JSON. That split
// exists so the system integration can be tested from a terminal — the TV cannot
// be driven from an agent session, so anything only reachable by pressing a key
// on screen never gets verified.
//
// ---- Navigation ----
// Up/Down move within the focused column, Right steps into the controls, Left
// (or Escape) steps back to the categories, Escape at the categories hands back
// to the selector bar. Keys arrive via nav's `utilKey` signal rather than this
// component taking focus, because the bar owns the keyboard grab in grid state.

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import "root:/"
import "../components"

Item {
    id: root

    property var nav

    readonly property string backend: "/home/camelandpigeon/nuc-tv-shell/system/settings.sh"

    // 0 = category column, 1 = controls
    property int column: 0
    property int catIndex: 0
    property int rowIndex: 0
    property string busy: ""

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
    property var data: ({})

    // ---- Audio: native, live ----
    PwObjectTracker { objects: [Pipewire.defaultAudioSink] }

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property int volumePct: (sink && sink.audio) ? Math.round(sink.audio.volume * 100) : 0
    readonly property bool muted: (sink && sink.audio) ? sink.audio.muted : false

    function setVolume(pct) {
        if (!sink || !sink.audio) return
        // Cap at 100: this drives a TV over HDMI, and PipeWire will happily go
        // past 1.0 into software boost, which distorts long before it is loud.
        sink.audio.volume = Math.max(0, Math.min(100, pct)) / 100
    }

    // ---- Backend ----
    Process {
        id: getProc
        stdout: SplitParser {
            onRead: (line) => {
                try {
                    root.data = JSON.parse(line)
                    root.busy = ""
                    if (root.section === "wallpaper" && root.nav) root.nav.reloadConfig()
                } catch (e) { }
            }
        }
    }

    function refresh() {
        if (section === "volume") { data = ({}); return }
        getProc.command = [backend, "get", section]
        getProc.running = false
        getProc.running = true
    }

    function act(action, value) {
        busy = action
        getProc.command = value !== undefined
            ? [backend, "do", section, action, String(value)]
            : [backend, "do", section, action]
        getProc.running = false
        getProc.running = true
    }

    onSectionChanged: { rowIndex = 0; refresh() }
    onVisibleChanged: if (visible) refresh()
    Component.onCompleted: refresh()

    // Keep slow-changing sections honest while the page is open. 5s is frequent
    // enough that a VPN reconnect or a network change shows up on its own, and
    // rare enough to cost nothing — each poll is one short-lived script.
    Timer {
        interval: 5000
        running: root.visible && root.section !== "volume" && root.section !== "power"
        repeat: true
        onTriggered: root.refresh()
    }

    // ---- Rows for the current section ----
    // Each row: { label, value, action, arg, toggle }
    readonly property var rows: {
        const d = data || {}
        switch (section) {
        case "volume":
            return [
                { label: "Volume", value: (muted ? "muted" : volumePct + "%"), action: "slider" },
                { label: muted ? "Unmute" : "Mute", value: "", action: "mute" }
            ]
        case "audio":
            return (d.sinks || []).map(s => ({
                label: s.label, value: s.active ? "active" : "", action: "set", arg: s.name
            }))
        case "wallpaper": {
            const bg = d || {}
            const isAnim = (bg.type || "animated") === "animated"
            const out = [
                { label: "Background mode", value: isAnim ? "Animated Y2K" : "Static photo", action: "toggle-type", toggle: true }
            ]
            if (isAnim) {
                out.push(
                    { label: "Plate / Pattern", value: bg.variant || "Moiré", action: "cycle-variant" },
                    { label: "Ink palette", value: bg.ink || "Duotone", action: "cycle-ink" },
                    { label: "Pitch (density)", value: (bg.pitch !== undefined ? Number(bg.pitch).toFixed(1) : "2.0"), action: "cycle-pitch" },
                    { label: "Animation speed", value: (bg.speed !== undefined ? Number(bg.speed).toFixed(2) + "x" : "1.00x"), action: "cycle-speed" },
                    { label: "Grain texture", value: (bg.grain !== undefined ? Number(bg.grain).toFixed(2) : "0.50"), action: "cycle-grain" },
                    { label: "Brightness", value: (bg.brightness !== undefined ? Math.round(Number(bg.brightness) * 100) + "%" : "90%"), action: "cycle-brightness" }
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
                { label: "Scan for devices", value: busy === "scan" ? "scanning…" : "", action: "scan" }
            ]
            for (const b of (d.devices || [])) {
                out.push({
                    label: b.name,
                    value: b.connected ? "connected" : "",
                    action: b.connected ? "disconnect" : "connect",
                    arg: b.mac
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

    // Power actions are irreversible from a remote control, so they take a
    // second press rather than firing on the first.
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
            const cur = parseInt(data.rounding) || 0
            act("set-rounding", steps[(steps.indexOf(cur) + 1) % steps.length])
            return
        }
        if (r.action === "cycle-gaps") {
            const steps = [0, 6, 12, 20]
            const cur = parseInt(String(data.gaps).split(" ")[0]) || 0
            act("set-gaps", steps[(steps.indexOf(cur) + 1) % steps.length])
            return
        }
        act(r.action, r.arg)
    }

    function handleKey(key) {
        armed = ""
        if (column === 0) {
            if (key === Qt.Key_Down)        catIndex = Math.min(categories.length - 1, catIndex + 1)
            else if (key === Qt.Key_Up)     { if (catIndex === 0) { nav.state = "selector" } else catIndex-- }
            else if (key === Qt.Key_Right || key === Qt.Key_Return || key === Qt.Key_Enter) {
                if (rows.length > 0) { column = 1; rowIndex = 0 }
            }
            else if (key === Qt.Key_Escape) nav.state = "selector"
            return
        }
        // Controls column
        if (key === Qt.Key_Down)       rowIndex = Math.min(rows.length - 1, rowIndex + 1)
        else if (key === Qt.Key_Up)    { if (rowIndex === 0) column = 0; else rowIndex-- }
        else if (key === Qt.Key_Left) {
            // Left is the volume decrement on the volume row, and "back" elsewhere.
            if (section === "volume" && rowIndex === 0) setVolume(volumePct - 5)
            else column = 0
        }
        else if (key === Qt.Key_Right) {
            if (section === "volume" && rowIndex === 0) setVolume(volumePct + 5)
        }
        else if (key === Qt.Key_Return || key === Qt.Key_Enter) activateRow()
        else if (key === Qt.Key_Escape) column = 0
    }

    Connections {
        target: root.nav
        ignoreUnknownSignals: true
        function onUtilKey(key) { root.handleKey(key) }
    }

    // ---------------------------------------------------------------- UI ----

    readonly property real padX: Theme.sf(160)
    readonly property real colW: Theme.sf(620)
    readonly property real rowH: Theme.sf(112)
    readonly property real cardGap: Theme.sf(24)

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
                    required property int index
                    readonly property bool focused: root.column === 0 && root.catIndex === index
                    readonly property bool current: root.catIndex === index

                    width: catColumn.width
                    height: root.rowH
                    radius: height / 2

                    color: focused ? Theme.bone
                         : current ? Qt.rgba(0.831, 0.773, 0.663, 0.14)
                                   : Qt.rgba(0.831, 0.773, 0.663, 0.06)
                    border.width: 1.5
                    border.color: focused ? Theme.khakiLight
                                : current ? Qt.rgba(0.831, 0.773, 0.663, 0.35)
                                          : Qt.rgba(0.831, 0.773, 0.663, 0.14)

                    Behavior on color { ColorAnimation { duration: 140 } }
                    Behavior on border.color { ColorAnimation { duration: 140 } }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.leftMargin: Theme.sf(48)
                        text: root.categories[parent.index].label
                        color: parent.focused ? Theme.ink : Theme.bone
                        font.family: Theme.fontPrimary
                        font.pixelSize: Theme.sf(40)
                        font.weight: parent.current ? Font.Bold : Font.Medium
                    }
                }
            }
        }

        // ---- Controls panel ----
        Rectangle {
            anchors.top: parent.top
            anchors.left: catColumn.right
            anchors.leftMargin: Theme.sf(56)
            anchors.right: parent.right
            height: Math.min(parent.height, rowColumn.implicitHeight + Theme.sf(80))
            radius: Theme.sf(40)
            color: Qt.rgba(0.043, 0.051, 0.043, 0.55)
            border.width: 1.5
            border.color: Qt.rgba(0.831, 0.773, 0.663, root.column === 1 ? 0.35 : 0.16)

            Behavior on border.color { ColorAnimation { duration: 140 } }

            Column {
                id: rowColumn
                anchors.fill: parent
                anchors.margins: Theme.sf(40)
                spacing: Theme.sf(12)

                Repeater {
                    model: root.rows.length

                    delegate: Rectangle {
                        required property int index
                        readonly property var row: root.rows[index]
                        readonly property bool focused: root.column === 1 && root.rowIndex === index
                        readonly property bool inert: !row || !row.action

                        width: rowColumn.width
                        height: root.rowH * 0.86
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
                                const r = parent.row
                                if (!r) return ""
                                if (r.confirm && root.armed === r.action) return r.label + " — press again"
                                return r.label
                            }
                            color: parent.focused ? Theme.ink
                                 : parent.inert  ? Theme.boneDim
                                                 : Theme.bone
                            font.family: Theme.fontPrimary
                            font.pixelSize: Theme.sf(36)
                            font.weight: parent.focused ? Font.Bold : Font.Normal
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.right: parent.right
                            anchors.rightMargin: Theme.sf(32)
                            visible: !!parent.row && parent.row.value !== "" && !(root.section === "volume" && parent.index === 0)
                            text: parent.row ? parent.row.value : ""
                            color: parent.focused ? Theme.ink
                                 : (parent.row && (parent.row.value === "active" || parent.row.value === "connected" || parent.row.value === "on"))
                                     ? Theme.green
                                     : Theme.khaki
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.sf(32)
                        }

                        // Volume bar, drawn in place of the plain value text.
                        Item {
                            visible: root.section === "volume" && parent.index === 0
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.right: parent.right
                            anchors.rightMargin: Theme.sf(32)
                            width: parent.width * 0.34
                            height: Theme.sf(18)

                            Rectangle {
                                anchors.fill: parent
                                radius: height / 2
                                color: parent.parent.focused ? Qt.rgba(0.04, 0.05, 0.04, 0.22)
                                                             : Qt.rgba(0.831, 0.773, 0.663, 0.16)
                            }

                            Rectangle {
                                height: parent.height
                                width: parent.width * Math.max(0, Math.min(1, root.volumePct / 100))
                                radius: height / 2
                                color: root.muted ? Theme.boneDim
                                     : parent.parent.focused ? Theme.ink : Theme.khaki
                                Behavior on width { NumberAnimation { duration: 120; easing.type: Easing.OutQuad } }
                            }

                            Text {
                                anchors.right: parent.left
                                anchors.rightMargin: Theme.sf(24)
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.muted ? "muted" : root.volumePct + "%"
                                color: parent.parent.focused ? Theme.ink : Theme.khaki
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.sf(32)
                            }
                        }
                    }
                }
            }
        }
    }
}
