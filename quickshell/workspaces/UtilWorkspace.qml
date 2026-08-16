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

    // Has this section's backend read come back yet?
    //
    // This is load-bearing, not cosmetic. Before it existed, arriving at a
    // section showed only the rows that need no backend data — for Network
    // that is the single "Wi-Fi on/off" row — while `nmcli device wifi list`
    // took a second or so to answer. Down clamps at the end of the list, so
    // two quick Downs both stayed on row 0, and Enter turned the Wi-Fi OFF
    // when the user was aiming at the third network in a list that had not
    // drawn yet. (Done exactly that from a test script on 2026-08-16, and lost
    // the box's connection doing it.) A section that has not loaded now shows
    // one INERT row, so there is nothing to accidentally fire.
    property bool sectionLoaded: false

    // Sections whose rows come from the backend rather than from live QML
    // state. `volume` is native Pipewire and `wallpaper` reads nav directly,
    // so both are correct on the first frame.
    readonly property bool sectionNeedsBackend:
        section !== "volume" && section !== "wallpaper"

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

    // A one-line message from the backend when an action could not be carried
    // out — see settings.sh's NOTICE. Cleared by the next read.
    property string notice: ""

    // ---- Backend ----
    //
    // TWO processes, deliberately. They were one until 2026-08-16, and the poll
    // Timer below restarts its process by writing `running = false`, which
    // SIGKILLs whatever is in flight. A bluetooth scan blocks for 8s, so the
    // 5s poll reliably killed it mid-scan and the row sat on "scanning…" until
    // something unrelated answered. **A poll must never be able to cancel the
    // user's action.**
    //
    // Each carries the section it was fired for, because a reply that arrives
    // after the user has moved on would otherwise be written into whatever
    // section is on screen now.

    function applyResult(line) {
        try {
            const d = JSON.parse(line)
            root.sectionData = d
            root.sectionLoaded = true
            // Only ever RAISE a notice here, never clear one. A `get` carries
            // an empty notice by construction (NOTICE is per-process), so the
            // 5s poll — or any read that follows an action — would otherwise
            // wipe the message the action just produced before it could be
            // read. Clearing is the job of act() and of moving the cursor.
            if (d.notice) root.notice = d.notice
        } catch (e) { }
    }

    Process {
        id: getProc
        property string forSection: ""
        stdout: SplitParser {
            onRead: (line) => {
                if (getProc.forSection === root.section) root.applyResult(line)
            }
        }
    }

    Process {
        id: actProc
        property string forSection: ""
        stdout: SplitParser {
            onRead: (line) => {
                if (actProc.forSection === root.section) root.applyResult(line)
            }
        }
        // On exit, not on read: an action that produces no parseable output
        // still has to release the busy flag, or the poll never resumes.
        //
        // A `do` returns the section's new state, so there is normally nothing
        // left to fetch. The one case that needs a read is a reply that was
        // DISCARDED because the user moved to another section while it was in
        // flight — that section's data is now whatever was on screen before.
        onExited: {
            const stale = actProc.forSection !== root.section
            root.busy = ""
            if (stale) root.refresh()
        }
    }

    function refresh() {
        // Never poll over an action in flight — that is the bug above.
        if (busy !== "") return
        if (section === "volume") { sectionData = ({}); notice = ""; return }
        getProc.forSection = section
        getProc.command = [backend, "get", section]
        getProc.running = false
        getProc.running = true
    }

    // ---- The animated background's option ladders ----
    // These are duplicated in settings.sh's do_wallpaper, which still serves
    // the command line. If one changes, change both.
    readonly property var bgVariants: ["Drape", "Moiré", "Photocopy", "Hexfield", "Warp", "Vortex", "Weave"]
    readonly property var bgInks: ["Mono", "Duotone", "Sand", "Riso CMY", "Heatmap"]
    readonly property var bgPitches: [0.5, 1.0, 1.5, 2.0, 2.5]
    readonly property var bgSpeeds: [0.25, 0.5, 1.0, 1.5, 2.0]
    readonly property var bgGrains: [0.0, 0.25, 0.5, 0.75, 1.0]
    readonly property var bgBrightnesses: [0.5, 0.7, 0.9, 1.1, 1.3]

    // Step to the next entry of a NUMERIC ladder, snapping to the nearest
    // current entry first. The snap is load-bearing wherever the live value
    // came from somewhere other than this ladder: Hyprland's rounding is 18
    // and the rounding steps are [0, 8, 16, 24], so an indexOf-based cycle
    // answered -1 and the first press jumped to 0 instead of stepping up.
    function nextInLadder(ladder, current) {
        let idx = 0, best = Infinity
        for (let i = 0; i < ladder.length; i++) {
            const d = Math.abs(Number(ladder[i]) - Number(current))
            if (d < best) { best = d; idx = i }
        }
        return ladder[(idx + 1) % ladder.length]
    }

    // Same, for a ladder of strings — an unknown current value starts at the top.
    function nextInList(list, current) {
        const idx = list.indexOf(current)
        return list[(idx < 0 ? 0 : idx + 1) % list.length]
    }

    function applyWallpaperAction(action) {
        switch (action) {
        case "toggle-type":
            nav.setBackground({ type: nav.bgType === "animated" ? "image" : "animated" }); break
        case "cycle-variant":
            nav.setBackground({ variant: nextInList(bgVariants, nav.bgVariant) }); break
        case "cycle-ink":
            nav.setBackground({ ink: nextInList(bgInks, nav.bgInk) }); break
        case "cycle-pitch":
            nav.setBackground({ pitch: nextInLadder(bgPitches, nav.bgPitch) }); break
        case "cycle-speed":
            nav.setBackground({ speed: nextInLadder(bgSpeeds, nav.bgSpeed) }); break
        case "cycle-grain":
            nav.setBackground({ grain: nextInLadder(bgGrains, nav.bgGrain) }); break
        case "cycle-brightness":
            nav.setBackground({ brightness: nextInLadder(bgBrightnesses, nav.bgBrightness) }); break
        }
    }

    function act(action, value) {
        notice = ""

        // ---- The wallpaper section is QML-owned, and only QML-owned ----
        // It used to do BOTH: cycle the value here AND run
        // `settings.sh do wallpaper <action>`, whose python cycles the same
        // value again and rewrites config.json. So one press of "Plate /
        // Pattern" advanced two steps, and `saveConfig()` and the script both
        // wrote a file that FileView is watching for changes.
        // The QML path is the live one — it drives the shader uniforms the
        // instant the key lands, where the backend round trip is a reload —
        // so it is the single writer now. `do_wallpaper` stays in settings.sh
        // for command-line use and is no longer reachable from this page.
        if (section === "wallpaper") {
            if (nav) { applyWallpaperAction(action); nav.saveConfig() }
            return
        }

        busy = action
        actProc.forSection = section
        actProc.command = value !== undefined
            ? [backend, "do", section, action, String(value)]
            : [backend, "do", section, action]
        actProc.running = false
        actProc.running = true
    }

    // Moving the cursor drops both transient states: a half-armed confirm, and
    // a notice about a row you are no longer on.
    onSectionChanged: {
        rowIndex = 0; disarm(); notice = ""; sectionLoaded = false
        refresh(); publishCursor()
    }
    onColumnChanged: { disarm(); notice = ""; publishCursor() }
    onRowIndexChanged: { disarm(); notice = ""; publishCursor() }
    onVisibleChanged: if (visible) refresh()
    Component.onCompleted: { refresh(); publishCursor() }

    // Keep slow-changing sections refreshed while open. Wallpaper is excluded
    // because QML owns that state and a read would clobber an edit in progress;
    // `busy` is in the guard so a poll can never restart over a live action.
    Timer {
        interval: 5000
        running: root.visible && root.busy === ""
                 && root.section !== "volume" && root.section !== "power"
                 && root.section !== "wallpaper"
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

        // One inert row until the backend answers — see sectionLoaded. Never
        // show a PARTIAL list: the rows that need no data would be navigable
        // and activatable while the rest are still on their way.
        if (sectionNeedsBackend && !sectionLoaded) {
            return [{ label: "Loading…", value: "", action: "" }]
        }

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
            // Turning Wi-Fi OFF takes a confirm. This box is administered over
            // the network as well as used from the couch, so one stray press
            // on the top row of this section cuts the machine off entirely —
            // and it is the row a mis-aimed keypress lands on. Turning it back
            // ON is harmless and stays a single press.
            const out = [{
                label: "Wi-Fi",
                value: d.wifiEnabled ? "on" : "off",
                action: "toggle",
                toggle: true,
                confirm: d.wifiEnabled === true
            }]
            // `net`, not `n` — `n` is nav, captured at the top of this binding.
            for (const net of (d.networks || [])) {
                // A secured network with no saved profile cannot be joined from
                // a remote: there is nowhere to type the password, and
                // `nmcli device wifi connect` exits 0 having done nothing. Mark
                // it on the row; pressing it explains itself via the notice.
                const needsPassword = net.secure && !net.saved && !net.active
                out.push({
                    label: net.ssid,
                    value: net.active ? "connected"
                         : needsPassword ? ("locked · " + net.signal + "%")
                                         : (net.signal + "%"),
                    action: net.active ? "disconnect" : "connect",
                    arg: net.ssid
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

    // ---- The confirm gate ----
    // Destructive rows (the whole Power section) arm on the first activate and
    // fire on the second. `armed` holds the action that is hot.
    property string armed: ""

    // The arm goes cold on its own. Walking away from a half-armed Reboot
    // should not leave it one keypress from firing for the rest of the session.
    Timer {
        id: armTimer
        interval: 4000
        repeat: false
        onTriggered: root.armed = ""
    }

    function disarm() { armed = ""; armTimer.stop() }

    function activateRow() {
        const r = rows[rowIndex]
        if (!r || !r.action) return

        if (section === "volume") {
            if (r.action === "mute" && sink && sink.audio) sink.audio.muted = !sink.audio.muted
            return
        }
        if (r.confirm && armed !== r.action) {
            armed = r.action
            armTimer.restart()
            return
        }
        disarm()

        // Both of these snap to the nearest step before advancing — see
        // nextInLadder. Corner rounding is live at 18, which is in neither
        // ladder, and the old indexOf cycle sent the first press to 0.
        if (r.action === "cycle-rounding") {
            act("set-rounding", nextInLadder([0, 8, 16, 24], parseInt(sectionData.rounding) || 0))
            return
        }
        if (r.action === "cycle-gaps") {
            // settings.sh now emits gaps as a plain int rather than Hyprland's
            // CSS quad ("0 0 0 0"), so there is nothing left to split here.
            act("set-gaps", nextInLadder([0, 6, 12, 20], parseInt(sectionData.gaps) || 0))
            return
        }
        act(r.action, r.arg)
    }

    // Which keys mean "do the thing". This exists so the confirm gate is not
    // cleared by the very key that is confirming it — see handleKey.
    function isActivateKey(key) {
        if (key === Qt.Key_Return || key === Qt.Key_Enter || key === Qt.Key_Space) return true
        // Right activates in the controls column, except on the volume slider
        // where it nudges the volume instead.
        return column === 1 && key === Qt.Key_Right
               && !(section === "volume" && rowIndex === 0)
    }

    function handleKey(key) {
        // Any NAVIGATION key disarms: moving off a confirm row should forget
        // it. This used to clear UNCONDITIONALLY, at the top of this function,
        // including on the activate key — so the second Enter wiped the arm it
        // was meant to satisfy and simply re-armed. Reboot, Shut down and Log
        // out could be pressed forever and never fired; the entire Power
        // section was dead from the couch.
        if (!isActivateKey(key)) disarm()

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

    // Publish the cursor so `nav dump` can report it — see nav.utilCursor.
    // `focusedRow` is the label an activate key would fire right now, which is
    // the one thing a headless check actually needs to know.
    function publishCursor() {
        if (!nav) return
        // `rows` is a binding over sectionData and can still be undefined on
        // the first Component.onCompleted pass, before it has evaluated once.
        const rs = rows || []
        const r = rs[rowIndex]
        nav.utilCursor = {
            section: section,
            column: column,
            rowIndex: rowIndex,
            rowCount: rs.length,
            loaded: !sectionNeedsBackend || sectionLoaded,
            focusedRow: (column === 1 && r) ? r.label : "",
            focusedAction: (column === 1 && r && r.action) ? r.action : "",
            needsConfirm: !!(column === 1 && r && r.confirm),
            armed: armed,
            busy: busy,
            notice: notice
        }
    }

    onRowsChanged: publishCursor()
    onCatIndexChanged: publishCursor()
    onArmedChanged: publishCursor()
    onBusyChanged: publishCursor()
    onNoticeChanged: publishCursor()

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

            // ---- The selection, as an even fill ----
            //
            // This was a `Mercury` — the same liquid metaball the tile grid
            // uses. On the grid it reads beautifully; here it did not, and the
            // user called it out by name on 2026-08-16 ("this weird bubble over
            // selected items"). The reason is shape. Mercury is a lens: it
            // domes, it is brightest through its middle and it tapers at the
            // ends. Over a big round-ended TILE that reads as liquid; stretched
            // across a 660x128 text row it reads as a smear sitting ON the row
            // rather than as the row being selected, and its taper leaves the
            // label's own ends dimmer than its middle.
            //
            // So: one flat, evenly-tinted body that slides between slots. It
            // keeps the thing the mercury was actually for — selection FLOWS
            // rather than jumping — and drops the lens distortion. The move is
            // on the same OutQuint the rest of the shell uses.
            //
            // Do NOT put a LiquidGlass in here. Each category card already
            // carries its own glass; a second glass layer over it is the
            // "glass over glass reads as muddy" problem the controls panel
            // documents, and it would be a tenth live ShaderEffect on a
            // two-core box for no gain.
            Rectangle {
                id: catSelection
                width: root.colW
                height: root.rowH
                x: 0
                y: catColumn.slotY(root.catIndex)
                radius: height / 2

                // Quieter, not gone, once focus has stepped into the controls:
                // it still says which category you are in without competing
                // with the column that owns the keys.
                readonly property real strength:
                    !root.isNavActive ? 0.0 : root.column === 0 ? 1.0 : 0.55

                // The focused card hides its own glass (see the Repeater below),
                // so this fill is what the user actually sees in that slot —
                // it has to carry the body on its own.
                color: Qt.rgba(0.741, 0.718, 0.420, 0.38 * strength)
                opacity: root.pageRevealed ? 1.0 : 0.0

                Behavior on y { NumberAnimation { duration: 260; easing.type: Easing.OutQuint } }
                Behavior on color { ColorAnimation { duration: Theme.durIcon } }
                Behavior on opacity { NumberAnimation { duration: Theme.durIcon } }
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
                            visible: !catCard.current && root.backdropSource !== null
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
                            visible: !catCard.current && root.backdropSource === null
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
                                           catCard.current ? 0.14 : 0.42)
                            Behavior on color { ColorAnimation { duration: Theme.durIcon } }
                        }

                        // Edge. Hairline throughout.
                        //
                        // The focused state used to wear a 3px rim at 0.95
                        // alpha — a hard bright ring. With catSelection now
                        // providing an even body, that ring was a SECOND
                        // selection marker drawn on top of the first, which is
                        // exactly the thing that was taken off the selector bar
                        // (see STATE.md: "No focus ring... a hard khaki circle
                        // is a second selection marker competing with the
                        // droplet"). The fill says where you are; the edge just
                        // says where the card ends.
                        Rectangle {
                            anchors.fill: parent
                            radius: height / 2
                            color: "transparent"
                            border.width: Math.max(1, Theme.sf(2))
                            border.color: catCard.focused
                                ? Qt.rgba(0.88, 0.84, 0.48, 0.42)
                                : catCard.current ? Qt.rgba(0.831, 0.773, 0.663, 0.40)
                                                  : Qt.rgba(0.925, 0.906, 0.863, 0.22)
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

            // Selection body for the rows — an even fill that slides between
            // slots, for the reason catSelection gives at length. These rows
            // are 112px of text across most of the screen, which is the worst
            // possible shape for a lens.
            Rectangle {
                id: rowSelection
                x: root.panelPad
                width: Math.max(0, parent.width - 2 * root.panelPad)
                height: root.ctrlRowH
                y: ctrlPanel.slotY(Math.min(root.rowIndex, Math.max(0, root.rows.length - 1)))
                radius: height / 2

                visible: root.rows.length > 0
                opacity: (root.isNavActive && root.column === 1 && root.pageRevealed) ? 1.0 : 0.0

                // Warmer and brighter while a row is ARMED, so a confirm is
                // not carried by the label text alone — from the couch the
                // "— press again" suffix is a lot of reading, and this is the
                // only destructive state in the shell.
                color: root.armed !== ""
                    ? Qt.rgba(0.88, 0.62, 0.30, 0.34)
                    : Qt.rgba(0.741, 0.718, 0.420, 0.28)

                Behavior on y { NumberAnimation { duration: 220; easing.type: Easing.OutQuint } }
                Behavior on color { ColorAnimation { duration: Theme.durIcon } }
                Behavior on opacity { NumberAnimation { duration: Theme.durIcon } }
            }

            // Why an action did not happen. Most of what settings.sh drives
            // (nmcli, bluetoothctl) exits 0 whether or not it did anything, so
            // without this the only difference between "connected" and
            // "silently refused" is that nothing on screen changes — which
            // reads as the button being broken. Sits under the panel rather
            // than in it, so it cannot change the panel's height mid-reveal.
            Text {
                anchors.top: parent.bottom
                anchors.topMargin: Theme.sf(30)
                anchors.left: parent.left
                anchors.right: parent.right
                wrapMode: Text.WordWrap
                visible: root.notice.length > 0
                text: root.notice
                color: Theme.khakiLight
                font.family: Theme.fontMono
                font.pixelSize: Theme.sf(34)
                opacity: root.pageRevealed ? 1.0 : 0.0
                Behavior on opacity { NumberAnimation { duration: Theme.durIcon } }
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
                        // note. Transparent when focused so rowSelection
                        // underneath is this row's fill.
                        //
                        // No border at all any more. It used to carry a 3px
                        // 0.95-alpha rim on focus, on top of the selection body
                        // — two markers for one selection, the thing the user
                        // was seeing as a "bubble" with a ring round it.
                        Rectangle {
                            anchors.fill: parent
                            radius: height / 2
                            color: (!rowCard.focused && rowCard.current)
                                 ? Qt.rgba(0.831, 0.773, 0.663, 0.07)
                                 : "transparent"
                            Behavior on color { ColorAnimation { duration: 120 } }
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
