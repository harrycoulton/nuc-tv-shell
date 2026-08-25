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

    // 0 = category column, 1 = the panel
    property int column: 0

    // ---- The panel is a small page STACK, not one long list ----
    //
    // "" = the section's root, "list" = its devices/networks, "item" = the
    // actions for one of them.
    //
    // Why: the user's call, 2026-08-16 — "we don't want to have to scroll
    // through all devices to get to the utils". With everything on one page,
    // Scan and the radio toggle sat below however many networks happened to be
    // in range, so the fixed controls moved every time the scan results did.
    // The root page is now a constant three or four rows whatever is nearby,
    // and the list is one press away behind "Networks ›" / "Devices ›".
    //
    // And selecting a device NEVER acts on it — it opens "item". Landing on a
    // connected device and having Enter disconnect it is exactly the behaviour
    // the user rejected. Connect / Disconnect / Forget are all explicit.
    property string panelPage: ""
    property var selectedItem: null
    // Where the cursor was in the list, so popping back does not dump you at
    // the top of it.
    property int listReturnIndex: 0
    // An item submenu can be reached from the paired list or from the scan
    // results, and Left has to go back where you came from.
    property string itemReturnPage: "list"

    // Wi-Fi password entry. Modal over everything: while it is up it takes
    // every key, because a D-pad cannot be in two places at once.
    property bool keyboardOpen: false
    property string pendingSsid: ""

    // ---- What the modal keyboard is being used FOR ----
    //
    // "password" (join a Wi-Fi network) or "rename" (set a bluetooth device's
    // Alias). Both need the same full-width modal and the same key routing;
    // only the title, the prompt and what happens on accept differ, so they
    // share one OnScreenKeyboard rather than getting one each.
    property string kbMode: "password"
    property string kbTarget: ""      // the SSID, or the device MAC
    property string kbSubject: ""     // what to put in the title
    property int catIndex: 1
    property int rowIndex: 0
    property string busy: ""

    readonly property bool isNavActive: (nav ? nav.state === "grid" : true)

    // Grouped at the user's request, 2026-08-16 — the devices you attach to the
    // box, kept apart from the shell's own settings. Nine flat rows gave no clue
    // which of them was hardware and which was decoration.
    //
    // Headers are entries in the same list rather than a nested structure, so
    // the slot arithmetic below stays one pass. `catIndex` steps over them; see
    // seekCat(). The SHELL group is named for the group, not for the "System"
    // row inside it, so the two do not read as the same thing.
    readonly property var categories: [
        { key: "__hAudio",  label: "Audio",        header: true },
        { key: "volume",    label: "Volume" },
        { key: "audio",     label: "Audio Output" },
        { key: "ambience",  label: "Ambience" },
        { key: "__hDev",    label: "Devices",      header: true },
        { key: "network",   label: "Network" },
        { key: "bluetooth", label: "Bluetooth" },
        { key: "display",   label: "Display" },
        { key: "__hShell",  label: "Shell",        header: true },
        { key: "wallpaper", label: "Wallpaper" },
        { key: "typography", label: "Typography" },
        { key: "workspaces", label: "Workspaces" },
        { key: "vpn",       label: "VPN" },
        { key: "system",    label: "System" },
        { key: "power",     label: "Power" }
    ]

    function catIsHeader(i) {
        const c = categories[i]
        return !!c && c.header === true
    }

    function seekCat(from, dir) {
        let i = from
        for (let n = 0; n < categories.length; n++) {
            i += dir
            if (i < 0 || i >= categories.length) return from
            if (!catIsHeader(i)) return i
        }
        return from
    }

    // Slot table for the category column, for the same reason the rows have
    // one: headers are shorter than cards.
    function catHeightAt(i) { return catIsHeader(i) ? ctrlHeaderH : rowH }

    readonly property var catSlots: {
        const out = []
        let y = 0
        for (let i = 0; i < categories.length; i++) {
            const h = catHeightAt(i)
            out.push({ y: y, h: h })
            y += h + cardGap
        }
        return out
    }

    readonly property real catExtent: {
        const n = categories.length
        if (n === 0) return 0
        const last = catSlots[n - 1]
        return last.y + last.h
    }

    // Never a header — catIndex starts at 1 and seekCat keeps it off them.
    readonly property string section: (categories[catIndex] && !categories[catIndex].header)
        ? categories[catIndex].key : "volume"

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

    // Last good payload per section.
    //
    // The backend is fast (35-70ms a section) but a fetch still costs a round
    // trip through Process, and the page was showing "Loading…" on EVERY
    // category change — measured at 150-250ms, on top of a 280ms reveal, so
    // the panel visibly materialised holding the word "Loading…" and then
    // popped its real contents in without animating. That is the lag the user
    // reported; it was not the shell scripts.
    //
    // With a cache, a section you have already visited renders its last known
    // rows instantly and the refresh happens underneath. Only a genuine first
    // visit can show "Loading…", and prefetchAll() below removes most of those
    // too.
    property var sectionCache: ({})

    // Sections whose rows come from the backend rather than from live QML
    // state. `volume` is native Pipewire and `wallpaper`/`typography`/`ambience` reads nav directly,
    // so all are correct on the first frame.
    readonly property bool sectionNeedsBackend:
        section !== "volume" && section !== "wallpaper" && section !== "typography"
        && section !== "ambience" && section !== "workspaces"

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
            // Object.assign, not a mutation: QML only re-evaluates bindings on
            // ASSIGNMENT to the property, so writing into the existing object
            // would cache the value and tell nobody.
            const merged = Object.assign({}, root.sectionCache)
            merged[root.section] = d
            root.sectionCache = merged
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

        // Serve what we already know while the real read is in flight.
        const cached = sectionCache[section]
        if (cached !== undefined) {
            sectionData = cached
            sectionLoaded = true
        }

        getProc.forSection = section
        getProc.command = [backend, "get", section]
        getProc.running = false
        getProc.running = true
    }

    // ---- Prefetch ----
    //
    // Warm every section once when the page is first shown, so the FIRST visit
    // to a category is instant too, not just the second. Sections are fetched
    // one at a time rather than in parallel: this is a two-core box and seven
    // concurrent python/nmcli/bluetoothctl pipelines during a page transition
    // is exactly the kind of thing that makes the shell drop frames.
    property var prefetchQueue: []

    Process {
        id: prefetchProc
        property string forSection: ""
        stdout: SplitParser {
            onRead: (line) => {
                try {
                    const d = JSON.parse(line)
                    const merged = Object.assign({}, root.sectionCache)
                    merged[prefetchProc.forSection] = d
                    root.sectionCache = merged
                    // If the user has already walked onto this section while it
                    // was in flight, this IS its data.
                    if (prefetchProc.forSection === root.section && root.busy === "") {
                        root.sectionData = d
                        root.sectionLoaded = true
                    }
                } catch (e) { }
            }
        }

        // ⚠ CHAIN THE NEXT FETCH THROUGH A TIMER, NEVER DIRECTLY FROM HERE.
        //
        // The first version called prefetchStep() straight out of onExited, and
        // prefetchStep did the usual `running = false; running = true` restart
        // dance. Writing `running = false` to a process that has ALREADY exited
        // re-emits `exited`, which re-enters prefetchStep, which writes
        // `running = false` again — unbounded recursion, one spawned process
        // per turn.
        //
        // On hardware that took the shell to 111% CPU and 74% of system memory
        // with the log filling up with "QSocketNotifier: Invalid socket N and
        // type 'Read', disabling" — file descriptors exhausted. The UI and the
        // IPC socket both stopped responding, which from the couch looks
        // exactly like the shell has hung. Killed and rebuilt 2026-08-16.
        //
        // The Timer breaks the call chain: the handler returns, the event loop
        // turns, and the next fetch starts from a clean stack.
        onExited: prefetchNextTimer.restart()
    }

    Timer {
        id: prefetchNextTimer
        interval: 40
        repeat: false
        onTriggered: root.prefetchStep()
    }

    function prefetchAll() {
        // Already warm, or already working on it — do not start a second pass.
        // `onVisibleChanged` fires every time the page is shown, so without this
        // guard every visit queues another seven fetches.
        if (prefetchQueue.length > 0) return
        const want = ["audio", "network", "bluetooth", "vpn", "display", "system", "wallpaper"]
        const missing = want.filter(k => sectionCache[k] === undefined)
        if (missing.length === 0) return
        prefetchQueue = missing
        prefetchStep()
    }

    function prefetchStep() {
        if (prefetchQueue.length === 0) return
        // Never contend with a real action or a live read.
        if (busy !== "") { prefetchQueue = []; return }
        // Never restart a process that is still going — that is the other half
        // of the recursion above.
        if (prefetchProc.running) return

        const next = prefetchQueue[0]
        prefetchQueue = prefetchQueue.slice(1)
        prefetchProc.forSection = next
        prefetchProc.command = [backend, "get", next]
        prefetchProc.running = true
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

    readonly property var fontFamilies: [
        "Caer",
        "Space Grotesk",
        "IBM Plex Mono",
        "Caer SpreadStyle-025",
        "Caer SpreadStyle-050"
    ]

    // The launcher's list text, in AUTHORED (4K) px — 44 is 22px on the 1080p
    // TV. The floor is `Theme.fsMinOnScreen` (32 authored), which is why the
    // ladder stops at 36 rather than going smaller: below that it would be
    // possible to set the launcher under the shell's own couch-legibility
    // limit from the menu. See T-060.
    readonly property var launcherFontSizes: [36, 40, 44, 48, 52]

    readonly property var ambientTracks: [
        "Manami - Grounded 010.mp3",
        "Batu - Long Strange Dream.mp3",
        "Raica - Relaxing Experimental Ambient Mix Vol. 3.mp3"
    ]
    readonly property var ambientVolumes: [0.05, 0.10, 0.15, 0.20, 0.25, 0.35, 0.50]

    function applyAmbienceAction(action) {
        if (!nav) return
        switch (action) {
        case "toggle-enabled":
            nav.setAmbience({ enabled: !nav.ambientEnabled }); break
        case "cycle-track":
            nav.setAmbience({ track: nextInList(ambientTracks, nav.ambientTrack) }); break
        case "cycle-volume":
            nav.setAmbience({ volume: nextInLadder(ambientVolumes, nav.ambientVolume) }); break
        }
    }

    function applyTypographyAction(action) {
        if (!nav) return
        switch (action) {
        case "cycle-all": {
            const next = nextInList(fontFamilies, nav.fontPrimary)
            nav.setFont({
                primary: next,
                popups: next,
                clock: next,
                vpn: next,
                util: next
            })
            break
        }
        case "cycle-popups":
            nav.setFont({ popups: nextInList(fontFamilies, nav.fontPopups) }); break
        case "cycle-clock":
            nav.setFont({ clock: nextInList(fontFamilies, nav.fontClock) }); break
        case "cycle-vpn":
            nav.setFont({ vpn: nextInList(fontFamilies, nav.fontVpn) }); break
        case "cycle-util":
            nav.setFont({ util: nextInList(fontFamilies, nav.fontUtil) }); break
        case "cycle-primary":
            nav.setFont({ primary: nextInList(fontFamilies, nav.fontPrimary) }); break
        // The launcher is rofi, not QML, so this only writes the number.
        // `system/app-launcher.sh` reads it out of config.json on the next
        // open — there is no live surface to update.
        case "cycle-launcher":
            nav.setFont({
                launcherSize: nextInList(launcherFontSizes, nav.launcherFontSize)
            }); break
        }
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

    function act(action, value, value2) {
        notice = ""

        // ---- The wallpaper, typography, and ambience sections are QML-owned ----
        if (section === "wallpaper") {
            if (nav) { applyWallpaperAction(action); nav.saveConfig() }
            return
        }
        if (section === "typography") {
            if (nav) { applyTypographyAction(action); nav.saveConfig() }
            return
        }
        if (section === "ambience") {
            if (nav) { applyAmbienceAction(action); nav.saveConfig() }
            return
        }
        // Workspaces are handled entirely in activateRow — every one of its
        // actions rewrites the list and commits through nav.setWorkspaces(),
        // which has its own guards. Nothing here reaches settings.sh.
        if (section === "workspaces") return

        // One action at a time. Writing `running = false` over a live process
        // re-emits `exited`, whose handler clears `busy` — so a second action
        // fired on top of the first would unset the flag that the poll checks
        // and let a background read restart in the middle of the work. That is
        // the same class of bug as the prefetch recursion above; here it is
        // cheaper to refuse than to sequence.
        if (busy !== "" || actProc.running) return

        busy = action
        actProc.forSection = section
        actProc.command =
              value2 !== undefined ? [backend, "do", section, action, String(value), String(value2)]
            : value  !== undefined ? [backend, "do", section, action, String(value)]
            :                        [backend, "do", section, action]
        actProc.running = true
    }

    // Fired when the controls panel's contents have been swapped for a
    // different category, so the panel and its rows can materialise again
    // rather than the new contents simply appearing. See GlassReveal.replay().
    signal submenuArrived()

    // Moving the cursor drops both transient states: a half-armed confirm, and
    // a notice about a row you are no longer on.
    onSectionChanged: {
        rowIndex = 0; disarm(); notice = ""
        // Rescan on entry rather than once at startup: an icon dropped into
        // quickshell/icons/ while the shell is running should appear without a
        // restart, which is the complaint T-080 existed to fix.
        if (section === "workspaces") {
            iconScanProc.running = false
            iconScanProc.running = true
        }
        // Only blank the page if there is genuinely nothing cached for the
        // section being entered — otherwise show the last known state and let
        // refresh() update it underneath.
        sectionLoaded = (sectionCache[section] !== undefined)
        resetPages()
        refresh(); publishCursor()
        submenuArrived()
    }
    onColumnChanged: { disarm(); notice = ""; publishCursor() }
    onRowIndexChanged: { disarm(); notice = ""; publishCursor() }
    onVisibleChanged: if (visible) { refresh(); prefetchAll() }
    // Rescan on every entry to the section rather than once at startup: an icon
    // dropped into quickshell/icons/ while the shell is running should show up
    // without a restart, which is the whole complaint T-080 was about.

    Component.onCompleted: { refresh(); publishCursor() }

    // Keep slow-changing sections refreshed while open. Wallpaper, typography, and
    // ambience are excluded because QML owns that state and a read would clobber an edit;
    // `busy` is in the guard so a poll can never restart over a live action.
    Timer {
        interval: 5000
        running: root.visible && root.busy === ""
                 && root.section !== "volume" && root.section !== "power"
                 && root.section !== "wallpaper" && root.section !== "typography"
                 && root.section !== "workspaces"
                 && root.section !== "ambience"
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

        // The actions for one selected network or device. Same shape as any
        // other row, so the selection body, reveal and slot table all work on
        // it without knowing it is a submenu.
        if (panelPage === "item") {
            const acts = itemActionsFor(selectedItem)
            const out = [{ label: selectedItem ? selectedItem.label : "", kind: "header",
                           value: "", action: "" }]
            for (const a of acts) {
                // `kind` and `value` pass through when the action supplies them
                // (T-082 needs headers and current-value readouts inside an
                // item page); everything that came before omits both and still
                // gets the old {kind:"action", value:""}.
                out.push({ kind: a.kind || "action", label: a.label,
                           value: a.value !== undefined ? a.value : "",
                           action: a.action, arg: a.arg, confirm: a.confirm === true })
            }
            return out
        }

        // ---- Workspace editor pages (T-082) ----
        if (panelPage === "wsTile") {
            const list = (n && n.workspaces) ? n.workspaces : []
            const wi = wsIndexById(list, selectedItem ? selectedItem.arg : -1)
            const tiles = (wi >= 0 && list[wi].tiles) ? list[wi].tiles : []
            const t = tiles[selectedTileIndex]
            if (!t) return [{ label: "That program is gone", kind: "header", value: "", action: "" }]
            return [
                { label: t.label || t.id, kind: "header", value: "", action: "" },
                // Same picker the workspaces use. Tiles could not offer this
                // before T-083 because Tile.qml hand-built "icons/<name>.svg"
                // and so could only render a bare-named svg; it goes through
                // Theme.iconFor now, so any scanned file works.
                { kind: "action", label: "Icon", value: iconLabel(t.icon),
                  action: "__tileIcon" },
                { kind: "action", label: "Move earlier", value: selectedTileIndex === 0 ? "first" : "",
                  action: "__tileUp" },
                { kind: "action", label: "Move later",
                  value: selectedTileIndex === tiles.length - 1 ? "last" : "", action: "__tileDown" },
                { kind: "action", label: "Remove from this workspace", value: "",
                  action: "__tileRemove", confirm: true }
            ]
        }

        // One picker, two subjects: the workspace on "wsIcon", the selected
        // tile on "tileIcon". Same list, same keys, same marking of the current
        // one — only the target of the pick differs, so it is one block.
        if (panelPage === "wsIcon" || panelPage === "tileIcon") {
            const forTile = (panelPage === "tileIcon")
            const list = (n && n.workspaces) ? n.workspaces : []
            const wi = wsIndexById(list, selectedItem ? selectedItem.arg : -1)
            let cur = ""
            if (forTile) {
                const t2 = currentTile()
                cur = t2 ? (t2.icon || "") : ""
            } else {
                cur = wi >= 0 ? (list[wi].icon || "") : ""
            }
            const out = [{ label: forTile ? "Program icon" : "Workspace icon",
                           kind: "header", value: "", action: "" }]
            if (!iconChoices.length) {
                out.push({ label: "No icons found in quickshell/icons/",
                           kind: "header", value: "", action: "" })
                return out
            }
            for (let i = 0; i < iconChoices.length; i++) {
                out.push({ kind: "icon", label: iconLabel(iconChoices[i]),
                           value: iconChoices[i] === cur ? "current" : "",
                           action: forTile ? "__pickTileIcon" : "__pickIcon",
                           arg: i })
            }
            return out
        }

        if (panelPage === "wsApps") {
            const apps = appChoices
            const out = [{ label: "Add a program", kind: "header", value: "", action: "" }]
            if (!apps.length) {
                out.push({ label: "No applications found", kind: "header", value: "", action: "" })
                return out
            }
            for (let i = 0; i < apps.length; i++) {
                out.push({ kind: "app", label: apps[i].name, value: "",
                           action: "__addApp", arg: i })
            }
            return out
        }

        // Adding a NEW bluetooth device. Its own page rather than a row on the
        // root, because discovery is a different activity from managing the
        // things you already own: it takes 30 seconds, the results change while
        // you watch, and none of it should push the paired list around.
        if (panelPage === "scan") {
            const found = d.discovered || []
            const out = []

            if (b === "scan") {
                out.push({ label: "Scanning…  up to 30s", kind: "header", value: "", action: "" })
                out.push({ label: "Put the device in pairing mode now",
                           kind: "header", value: "", action: "" })
            } else {
                out.push({ label: found.length ? "Found" : "Nothing new found",
                           kind: "header", value: "", action: "" })
            }

            for (const it of found) out.push({
                kind: "newdevice", label: it.name, value: "", action: "__item", arg: it.mac
            })

            if (!found.length && b !== "scan") {
                out.push({ label: "Nothing nearby is advertising. Put the device in",
                           kind: "header", value: "", action: "" })
                out.push({ label: "pairing mode and scan again.",
                           kind: "header", value: "", action: "" })
            }

            out.push({ label: "Controls", kind: "header", value: "", action: "" })
            out.push({ kind: "action",
                       label: b === "scan" ? "Scanning…" : "Scan again",
                       value: "", action: b === "scan" ? "" : "__scan" })
            return out
        }

        switch (s) {
        case "volume":
            return [
                { label: "Volume", value: (m ? "muted" : v + "%"), action: "slider" },
                { label: m ? "Unmute" : "Mute", value: "", action: "mute" }
            ]
        case "audio": {
            // Grouped and submenu-driven like the other device lists. No drill
            // level though: there is nothing else on this page to scroll past,
            // and the outputs ARE the page. The in-use one is inert — a
            // submenu whose only entry is "you are already using this" is
            // worse than not opening one.
            const sinks = d.sinks || []
            const out = []
            const inUse = sinks.filter(x => x.active)
            const spare = sinks.filter(x => !x.active)

            if (inUse.length) {
                out.push({ label: "In use", kind: "header", value: "", action: "" })
                for (const snk of inUse) out.push({
                    kind: "sink", label: snk.label, value: "active", action: "", arg: snk.name
                })
            }
            if (spare.length) {
                out.push({ label: "Available", kind: "header", value: "", action: "" })
                for (const snk of spare) out.push({
                    kind: "sink", label: snk.label, value: "", action: "__item", arg: snk.name
                })
            }
            if (!sinks.length) {
                out.push({ label: "No audio outputs found", kind: "header", value: "", action: "" })
            }
            return out
        }
        case "ambience": {
            const enabled = n ? n.ambientEnabled : true
            const track = n ? n.ambientTrack : "Manami - Grounded 010.mp3"
            const trackClean = track.replace(/\.mp3$/, "")
            const vol = n ? Math.round(Number(n.ambientVolume) * 100) + "%" : "20%"

            return [
                { label: "Background music", value: enabled ? "on" : "off", action: "toggle-enabled", toggle: true },
                { label: "Track", value: trackClean, action: "cycle-track" },
                { label: "Ambience volume", value: vol, action: "cycle-volume" }
            ]
        }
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
        case "workspaces": {
            const list = (n && n.workspaces) ? n.workspaces : []
            const out = [{ label: "Order", kind: "header", value: "", action: "" }]
            for (let i = 0; i < list.length; i++) {
                const w = list[i]
                const count = (w.tiles || []).length
                // The POSITION is what this page edits, so it is what the row
                // shows. The Hyprland id is deliberately not surfaced — it is
                // plumbing, and showing it would invite someone to "fix" it.
                out.push({
                    kind: "workspace",
                    label: w.label || w.key,
                    value: (i + 1) + " · " + (w.type === "grid"
                              ? (count + (count === 1 ? " program" : " programs"))
                              : w.type),
                    action: "__item", arg: w.id
                })
            }
            out.push({ kind: "action", label: "Add a workspace…", value: "",
                       action: "__wsAdd" })
            return out
        }
        case "typography": {
            const p = n ? n.fontPrimary : (d.primary || "Caer")
            const pop = n ? n.fontPopups : (d.popups || "Caer")
            const clk = n ? n.fontClock : (d.clock || "Caer")
            const vpn = n ? n.fontVpn : (d.vpn || "Caer")
            const utl = n ? n.fontUtil : (d.util || "Caer")
            // Authored px, same as it is stored — the other ladders on this
            // page show their raw value too (pitch, speed, grain).
            const lsz = n ? Math.round(n.launcherFontSize) : 44

            return [
                { label: "All UI Typography", value: p, action: "cycle-all" },
                { label: "Popups & OSD", value: pop, action: "cycle-popups" },
                { label: "Clock & Date", value: clk, action: "cycle-clock" },
                { label: "VPN Indicator", value: vpn, action: "cycle-vpn" },
                { label: "Util Menu", value: utl, action: "cycle-util" },
                { label: "Primary / Labels", value: p, action: "cycle-primary" },
                { label: "Launcher Text", value: lsz + " px", action: "cycle-launcher" }
            ]
        }
        case "network": {
            if (!d.wifiEnabled) {
                return [
                    { label: "Wi-Fi is off", kind: "header", value: "", action: "" },
                    { label: "Turn Wi-Fi on", kind: "toggle", value: "", action: "toggle" }
                ]
            }

            const nets = d.networks || []
            const active = nets.filter(x => x.active)[0]

            // ---- Root: a constant shape, whatever is in range ----
            if (panelPage !== "list") {
                return [
                    { label: "Networks", kind: "drill", action: "__drill",
                      value: active ? active.ssid : (nets.length + " found"),
                      connected: !!active,
                      signal: active ? active.signal : undefined },
                    { label: "Controls", kind: "header", value: "", action: "" },
                    { kind: "action",
                      label: b === "scan" ? "Scanning…" : "Scan for networks",
                      value: "", action: b === "scan" ? "" : "scan" },
                    { label: "Turn Wi-Fi off", kind: "toggle",
                      value: "", action: "toggle", confirm: true }
                ]
            }

            // ---- The list, grouped ----
            // `net`, not `n` — `n` is nav, captured at the top of this binding.
            function netRow(net) {
                // A secured network with no saved profile needs a password.
                // That is now reachable (the on-screen keyboard), so this is a
                // marker rather than a dead end.
                const locked = net.secure && !net.saved && !net.active
                return {
                    kind: "network",
                    saved: net.saved === true,
                    label: net.ssid,
                    value: net.active ? "connected" : (locked ? "locked" : ""),
                    signal: net.signal,
                    locked: locked,
                    action: "__item",
                    arg: net.ssid
                }
            }

            const out = []
            const saved     = nets.filter(x => !x.active && x.saved)
            const available = nets.filter(x => !x.active && !x.saved)

            if (active) {
                out.push({ label: "Connected", kind: "header", value: "", action: "" })
                out.push(netRow(active))
            }
            if (saved.length) {
                out.push({ label: "Saved", kind: "header", value: "", action: "" })
                for (const net of saved) out.push(netRow(net))
            }
            if (available.length) {
                out.push({ label: "Available", kind: "header", value: "", action: "" })
                for (const net of available) out.push(netRow(net))
            }
            if (!nets.length) {
                out.push({ label: "No networks in range", kind: "header", value: "", action: "" })
            }
            return out
        }
        case "bluetooth": {
            if (!d.powered) {
                return [
                    { label: "Bluetooth is off", kind: "header", value: "", action: "" },
                    { label: "Turn Bluetooth on", kind: "toggle", value: "", action: "toggle" }
                ]
            }

            const devs = d.devices || []

            // ---- T-048: the devices ARE the page ----
            //
            // They used to sit behind a "Devices — 2 paired" drill-down, so
            // connecting a controller was Enter (Devices), Enter (the device),
            // Enter (Connect) — three activations for the only thing anyone
            // comes to this page to do, and the root showed a COUNT where the
            // useful information is which device is connected.
            //
            // The backend already sorts connected first, so one DEVICES group
            // with the state on each row reads better here than the old
            // Connected/Paired split: with two controllers that split was two
            // headers for one row each.
            const out = []

            out.push({ label: "Devices", kind: "header", value: "", action: "" })

            if (devs.length) {
                for (const item of devs) out.push({
                    kind: "device",
                    // `hint` is the MAC tail, and the backend sets it ONLY on
                    // devices whose name collides with another — two DualShocks
                    // both called "Wireless Controller". Rename one and it goes.
                    label: item.hint ? (item.name + "  ·  " + item.hint) : item.name,
                    value: item.connected ? "connected" : "",
                    icon: item.icon || "bt-generic",
                    action: "__item", arg: item.mac, deviceName: item.name
                })
            } else {
                out.push({ label: "Nothing paired yet — use Add a new device below",
                           kind: "header", value: "", action: "" })
            }

            out.push({ label: "Controls", kind: "header", value: "", action: "" })
            out.push({ kind: "action",
                       label: b === "scan" ? "Scanning…" : "Add a new device",
                       value: "", action: b === "scan" ? "" : "__scan" })
            out.push({ label: "Turn Bluetooth off", kind: "toggle",
                       value: "", action: "toggle", confirm: true })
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

    // ---- Row slots ----
    //
    // Rows were all one height and positioned by `panelPad + i * (h + gap)`.
    // Group headers broke that: a header at a full 112px wastes a third of the
    // panel, and Network can now be three headers plus a toggle on top of the
    // networks themselves, which overflowed the panel entirely.
    //
    // So slots are a computed table rather than an arithmetic series. Still
    // absolute positions, for the reason the layout comment gives — the
    // selection body has to know where each row's centre is, and a Column whose
    // children animate their own height would reflow on every frame of the
    // materialise.
    function rowHeightAt(i) {
        const r = rows[i]
        return (r && r.kind === "header") ? ctrlHeaderH : ctrlRowH
    }

    readonly property var rowSlots: {
        const out = []
        let y = panelPad
        for (let i = 0; i < rows.length; i++) {
            const h = rowHeightAt(i)
            out.push({ y: y, h: h })
            y += h + ctrlRowGap
        }
        return out
    }

    readonly property real rowsExtent: {
        const n = rows.length
        if (n === 0) return 0
        const last = rowSlots[n - 1]
        return last.y + last.h - panelPad
    }

    // Headers are labels, not rows: the cursor steps over them.
    function isSelectable(i) {
        const r = rows[i]
        return !!r && r.kind !== "header" && !!r.action
    }

    function seekRow(from, dir) {
        let i = from
        for (let n = 0; n < rows.length; n++) {
            i += dir
            if (i < 0 || i >= rows.length) return from
            if (isSelectable(i)) return i
        }
        return from
    }

    function firstSelectableRow() {
        for (let i = 0; i < rows.length; i++) if (isSelectable(i)) return i
        return 0
    }

    // Coming back from a sub-page restores the row you left from, but the page
    // underneath may have RESHAPED while you were away — a tile removed, a
    // workspace moved — so the remembered index can now land on a header or
    // past the end. Both leave the cursor somewhere Up/Down cannot escape,
    // because seekRow only moves between selectable rows and returns `from`
    // when there is nowhere to go. Search outward from the remembered spot.
    function nearestSelectableRow(want) {
        if (rows.length === 0) return 0
        const start = Math.max(0, Math.min(want, rows.length - 1))
        if (isSelectable(start)) return start
        for (let d = 1; d < rows.length; d++) {
            if (start - d >= 0 && isSelectable(start - d)) return start - d
            if (start + d < rows.length && isSelectable(start + d)) return start + d
        }
        return firstSelectableRow()
    }

    // ---- Per-item actions (column 2) ----
    //
    // Selecting a network or a device used to DO the one thing the row was
    // hard-coded for — connect if disconnected, disconnect if connected — so
    // there was nowhere to put "forget", and no way to join a secured network
    // at all. Now a row with more than one sensible verb opens its own short
    // list instead of guessing.
    //
    // Rows that have exactly one meaning (a toggle, Scan, an audio sink) still
    // act immediately. A submenu over a single action is a keypress tax.
    // The verbs available for one network or device. Never applied
    // automatically — selecting a row opens this list, it does not act.
    function itemActionsFor(it) {
        if (!it) return []
        const out = []

        if (it.kind === "workspace") {
            const list = (nav && nav.workspaces) ? nav.workspaces : []
            const i = wsIndexById(list, it.arg)
            if (i < 0) return []
            const w = list[i]
            const tiles = w.tiles || []
            const out = []
            out.push({ label: "Move up",   action: "__wsUp",
                       value: i === 0 ? "first" : "" })
            out.push({ label: "Move down", action: "__wsDown",
                       value: i === list.length - 1 ? "last" : "" })
            out.push({ label: "Rename",    action: "__wsRename", value: w.label || "" })
            // A DRILL, not a cycle. There are ~50 icons on this box; stepping
            // through them one activate at a time to find the one you want is
            // not something anyone does twice from a sofa.
            out.push({ label: "Icon",      action: "__wsIcon",   value: iconLabel(w.icon) })

            // Only grid workspaces hold tiles. The settings, desktop and
            // terminal pages build their own contents, so offering to add a
            // program to one would promise something that cannot happen.
            if (w.type === "grid") {
                out.push({ label: "Programs", kind: "header" })
                for (let t = 0; t < tiles.length; t++) {
                    out.push({ label: tiles[t].label || tiles[t].id,
                               action: "__wsTile", arg: t, value: String(t + 1) })
                }
                if (!tiles.length)
                    out.push({ label: "None yet", kind: "header" })
                out.push({ label: "Add a program…", action: "__wsApps" })
            }
            // Roles carry behaviour the shell cannot do without, and a
            // workspace still holding programs is almost certainly a misfire.
            // Both are refused in deleteWorkspace(); shown here so the reason
            // is visible before the press rather than after it.
            out.push({ label: "Delete this workspace",
                       value: w.role ? ("the " + w.role + " page")
                                     : (tiles.length ? "remove programs first" : ""),
                       action: "__wsDelete", confirm: true })
            return out
        }

        if (it.kind === "network") {
            if (it.value === "connected") {
                out.push({ label: "Disconnect", action: "disconnect", arg: it.arg })
            } else if (it.locked) {
                // The only route onto a secured network from a remote — see
                // OnScreenKeyboard.
                out.push({ label: "Enter password and connect", action: "__password", arg: it.arg })
            } else {
                out.push({ label: "Connect", action: "connect", arg: it.arg })
            }
            // Only meaningful when there is a stored profile to delete.
            if (it.saved) {
                out.push({ label: "Forget this network", action: "forget", arg: it.arg, confirm: true })
            }
            return out
        }

        if (it.kind === "newdevice") {
            // `connect` in the backend already does pair -> trust -> connect;
            // trust is what makes it come back on its own next time.
            out.push({ label: "Pair and connect", action: "connect", arg: it.arg })
            return out
        }

        if (it.kind === "sink") {
            // `set` also moves already-playing streams, or the change only
            // applies to the next thing to start and looks like it did nothing
            // (see settings.sh's do_audio).
            out.push({ label: "Use this output", action: "set", arg: it.arg })
            return out
        }

        if (it.kind === "device") {
            out.push(it.value === "connected"
                ? { label: "Disconnect", action: "disconnect", arg: it.arg }
                : { label: "Connect", action: "connect", arg: it.arg })
            // Two paired DualShocks both report "Wireless Controller" from the
            // factory and there is no other way to tell the rows apart. This
            // writes bluez's own Alias, so it sticks across reconnects and
            // every other bluetooth tool sees it too.
            out.push({ label: "Rename this device", action: "__rename", arg: it.arg })
            out.push({ label: "Forget this device", action: "forget", arg: it.arg, confirm: true })
            return out
        }

        return []
    }

    // ---- Workspace editor (T-082) ----
    //
    // The whole point of T-077..T-081 was to make this safe to build: order is
    // the array position, ids are never renumbered, the Hyprland side is
    // generated, and behaviour hangs off `role` rather than a name. So this
    // page only ever REORDERS the array and edits labels/icons/tiles — it never
    // touches an id, and it never has to know a Hyprland workspace number.
    //
    // Every mutation goes through commitWorkspaces(), which is the only writer.

    property int selectedTileIndex: -1

    // Icons are SCANNED, not listed here — a fixed list would rot the moment
    // someone drops a new svg in, which is the same class of mistake as the
    // Theme.selectorIcon table T-080 deleted.
    property var iconChoices: []

    Process {
        id: iconScanProc
        command: ["sh", "-c",
                  "cd /home/camelandpigeon/nuc-tv-shell/quickshell && "
                  + "find icons -maxdepth 2 \\( -name '*.svg' -o -name '*.png' \\) | sort"]
        stdout: StdioCollector {
            onStreamFinished: {
                const list = String(text).trim().split("\n").filter(x => x.length > 0)
                root.iconChoices = list
                console.log("UtilWorkspace: scanned", list.length, "icons")
            }
        }
    }

    function iconLabel(path) {
        if (!path) return "none"
        const base = String(path).split("/").pop()
        return base.replace(/\.(png|svg|jpe?g|webp)$/i, "")
    }

    // A deep copy, always. nav.workspaces is the live config object; mutating
    // it in place would change what is on screen before the guards in
    // setWorkspaces() have had a chance to refuse the edit.
    function wsListCopy() {
        const list = (nav && nav.workspaces) ? nav.workspaces : []
        return JSON.parse(JSON.stringify(list))
    }

    function wsIndexById(list, id) {
        for (let i = 0; i < list.length; i++) if (list[i].id === id) return i
        return -1
    }

    function commitWorkspaces(list) {
        if (!nav) return false
        const ok = nav.setWorkspaces(list)
        if (!ok) notice = "That change was refused — it would leave no way back here"
        return ok
    }

    // Move a workspace, or a tile within one, by one position. `delta` is -1/+1.
    function moveWorkspace(id, delta) {
        const list = wsListCopy()
        const i = wsIndexById(list, id)
        if (i < 0) return
        const j = i + delta
        if (j < 0 || j >= list.length) { notice = delta < 0 ? "Already first" : "Already last"; return }
        const w = list[i]
        list.splice(i, 1)
        list.splice(j, 0, w)
        commitWorkspaces(list)
    }

    function moveTile(wsId, tileIndex, delta) {
        const list = wsListCopy()
        const i = wsIndexById(list, wsId)
        if (i < 0) return
        const tiles = list[i].tiles || []
        const j = tileIndex + delta
        if (j < 0 || j >= tiles.length) { notice = delta < 0 ? "Already first" : "Already last"; return }
        const t = tiles[tileIndex]
        tiles.splice(tileIndex, 1)
        tiles.splice(j, 0, t)
        list[i].tiles = tiles
        if (commitWorkspaces(list)) selectedTileIndex = j
    }

    function removeTile(wsId, tileIndex) {
        const list = wsListCopy()
        const i = wsIndexById(list, wsId)
        if (i < 0) return
        const tiles = list[i].tiles || []
        if (tileIndex < 0 || tileIndex >= tiles.length) return
        tiles.splice(tileIndex, 1)
        list[i].tiles = tiles
        commitWorkspaces(list)
    }

    function renameWorkspace(id, label) {
        const list = wsListCopy()
        const i = wsIndexById(list, id)
        if (i < 0) return
        list[i].label = label
        commitWorkspaces(list)
    }

    function cycleWorkspaceIcon(id) {
        if (!iconChoices.length) { notice = "No icons found"; return }
        const list = wsListCopy()
        const i = wsIndexById(list, id)
        if (i < 0) return
        const cur = iconChoices.indexOf(list[i].icon || "")
        list[i].icon = iconChoices[(cur + 1) % iconChoices.length]
        commitWorkspaces(list)
    }

    // Adding a program from the desktop-entry scan. The tile gets NO `match`
    // list: we do not know the window class until the app has run once, and a
    // guessed regex that silently matches nothing is worse than none — the
    // window then simply opens on the workspace that launched it.
    function addTileFromEntry(wsId, entry) {
        if (!entry) return
        const list = wsListCopy()
        const i = wsIndexById(list, wsId)
        if (i < 0) return
        const id = String(entry.id || entry.name || "app").replace(/\.desktop$/, "")
                     .replace(/[^A-Za-z0-9_-]/g, "-").toLowerCase()
        const tiles = list[i].tiles || []
        if (tiles.some(t => t.id === id)) { notice = "Already on this workspace"; return }
        tiles.push({
            id: id,
            label: entry.name || id,
            icon: "",                       // falls back to the tile placeholder
            launch: { type: "app", command: entry.command }
        })
        list[i].tiles = tiles
        if (commitWorkspaces(list)) notice = "Added " + (entry.name || id)
    }

    // ---- Creating a workspace (T-083) ----
    //
    // The id is the Hyprland workspace number and is allocated ONCE, here. It
    // is deliberately max+1 rather than the smallest free number: a freed id
    // can still be sitting in Hyprland's own state (a persistent rule, a window
    // that outlived the config edit), and handing it straight back out would
    // silently adopt whatever is left there. Ids are cheap; collisions are not.
    function nextWorkspaceId(list) {
        let max = 0
        for (let i = 0; i < list.length; i++) if (list[i].id > max) max = list[i].id
        return max + 1
    }

    function addWorkspace(label) {
        const list = wsListCopy()
        const name = String(label || "").trim() || "New"
        const id = nextWorkspaceId(list)
        // A key has to be unique — workspaceIdForKey returns the first match,
        // so a duplicate would make the second unreachable by key forever.
        let key = name.toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-+|-+$/g, "")
        if (!key.length) key = "ws"
        let candidate = key, n = 2
        while (list.some(w => w.key === candidate)) { candidate = key + "-" + n; n++ }

        list.push({
            id: id,
            key: candidate,
            label: name,
            // First scanned icon rather than none, so the bar has something to
            // draw the moment the workspace exists. The user changes it from
            // the Icon page, which is one press away.
            icon: iconChoices.length ? iconChoices[0] : "",
            type: "grid",
            tiles: []
            // No `role`. Roles are behaviour (settings/desktop/terminal) and a
            // second one would shadow the first — workspaceIdForRole returns
            // the first match. A new page is an ordinary page.
        })
        if (commitWorkspaces(list)) {
            notice = "Added " + name
            return id
        }
        return -1
    }

    // Creating without deleting would make every mistake permanent from a sofa.
    function deleteWorkspace(id) {
        const list = wsListCopy()
        const i = wsIndexById(list, id)
        if (i < 0) return false
        if (list[i].role) {
            // setWorkspaces would refuse a settings delete anyway, but the other
            // roles matter too: losing the desktop role strands the launcher and
            // losing the terminal role strands the escape hatch.
            notice = "Cannot delete the " + list[i].role + " workspace"
            return false
        }
        if ((list[i].tiles || []).length > 0) {
            notice = "Remove its programs first"
            return false
        }
        list.splice(i, 1)
        return commitWorkspaces(list)
    }

    function setTileIcon(wsId, tileIndex, icon) {
        const list = wsListCopy()
        const i = wsIndexById(list, wsId)
        if (i < 0) return false
        const tiles = list[i].tiles || []
        if (tileIndex < 0 || tileIndex >= tiles.length) return false
        tiles[tileIndex].icon = icon
        list[i].tiles = tiles
        return commitWorkspaces(list)
    }

    // The tile currently being edited, or null. Both the wsTile page and the
    // tile icon picker need it, and reaching through selectedItem.arg plus
    // selectedTileIndex at every use site is how the two drift apart.
    function currentTile() {
        const list = (nav && nav.workspaces) ? nav.workspaces : []
        const i = wsIndexById(list, selectedItem ? selectedItem.arg : -1)
        if (i < 0) return null
        const tiles = list[i].tiles || []
        return tiles[selectedTileIndex] || null
    }

    function setWorkspaceIcon(id, icon) {
        const list = wsListCopy()
        const i = wsIndexById(list, id)
        if (i < 0) return
        list[i].icon = icon
        commitWorkspaces(list)
    }

    // The installed applications, same source PCWorkspace uses. Filtered and
    // sorted here rather than reused from there because that file is dead
    // (rofi replaced it) and reaching into it would resurrect a dependency.
    readonly property var appChoices: {
        const raw = DesktopEntries.applications.values || []
        const out = []
        for (let i = 0; i < raw.length; i++) {
            const a = raw[i]
            if (!a || a.noDisplay) continue
            if (!a.name || a.name.trim().length === 0) continue
            if (a.id && (a.id.includes("url-handler") || a.id.includes("open-with"))) continue
            // A DesktopEntry exposes `command` (an argv array) and/or
            // `execString` (the raw Exec line). The tile stores a SHELL string,
            // because that is what commandForTile hands to `sh -c`.
            //
            // ⚠ Strip the Exec field codes. %U %f %i %c %k are placeholders the
            // spec says the launcher substitutes; passed through verbatim they
            // arrive as literal arguments and some apps refuse to start, which
            // would look like "the tile does nothing".
            let cmd = ""
            if (a.execString && a.execString.length) cmd = a.execString
            else if (a.command && a.command.length) cmd = a.command.join(" ")
            else continue
            cmd = cmd.replace(/%[UufFikcDdNnvm]/g, "").replace(/\s+/g, " ").trim()
            if (!cmd.length) continue
            out.push({ id: a.id || "", name: a.name, command: cmd })
        }
        out.sort((x, y) => x.name.localeCompare(y.name, undefined, { sensitivity: "base" }))
        return out
    }

    // ---- Page stack ----
    function pushPage(page) {
        if (page === "list") listReturnIndex = 0
        panelPage = page
        rowIndex = 0
        Qt.callLater(() => { rowIndex = firstSelectableRow() })
    }

    function popPage() {
        disarm()
        // Both editor sub-pages sit UNDER an item page (the selected
        // workspace), so they pop back to it rather than to the section root —
        // and selectedItem must survive, or the item page has nothing to show.
        // Back to the tile it was opened from — and selectedTileIndex must
        // SURVIVE, unlike the pops below, or the tile page has no tile.
        if (panelPage === "tileIcon") {
            panelPage = "wsTile"
            Qt.callLater(() => { rowIndex = nearestSelectableRow(listReturnIndex) })
            return true
        }
        if (panelPage === "wsTile" || panelPage === "wsApps" || panelPage === "wsIcon") {
            panelPage = "item"
            selectedTileIndex = -1
            Qt.callLater(() => { rowIndex = nearestSelectableRow(listReturnIndex) })
            return true
        }
        if (panelPage === "item") {
            panelPage = itemReturnPage
            selectedItem = null
            // Back to the device you were looking at, not the top of the list.
            Qt.callLater(() => { rowIndex = nearestSelectableRow(listReturnIndex) })
            return true
        }
        if (panelPage === "list" || panelPage === "scan") {
            panelPage = ""
            Qt.callLater(() => { rowIndex = firstSelectableRow() })
            return true
        }
        return false
    }

    // Changing category always returns to that section's root.
    function resetPages() {
        panelPage = ""; selectedItem = null; listReturnIndex = 0; itemReturnPage = "list"
        selectedTileIndex = -1
    }

    // ---- The confirm gate ----    // ---- The confirm gate ----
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
        // Drill into the section's list.
        if (r.action === "__drill") { disarm(); pushPage("list"); return }

        // Discovery gets its own page, and arriving starts a scan so the user
        // does not have to ask twice for the thing they just asked for.
        if (r.action === "__scan") {
            disarm()
            if (panelPage !== "scan") pushPage("scan")
            act("scan")
            return
        }

        // Selecting a network or device opens ITS actions. It must never act:
        // Enter landing on a connected device and disconnecting it is the
        // behaviour the user rejected outright.
        if (r.action === "__item") {
            disarm()
            listReturnIndex = rowIndex
            // Whatever page we came from, including the section ROOT ("").
            // This used to collapse everything that was not "scan" into
            // "list" — fine while every device list lived on a list page, but
            // T-048 put bluetooth's devices on the root, and backing out of one
            // would have landed on an empty list page.
            itemReturnPage = panelPage
            selectedItem = r
            pushPage("item")
            return
        }

        // Password entry is modal, not a backend call.
        if (r.action === "__password") {
            disarm()
            kbMode = "password"
            kbTarget = r.arg
            kbSubject = r.arg
            pendingSsid = r.arg
            keyboard.reset()
            keyboardOpen = true
            return
        }

        // ---- Workspace editor (T-082) ----
        // None of these reach settings.sh; they rewrite the list and commit.
        if (r.action === "__wsUp")   { disarm(); moveWorkspace(selectedItem.arg, -1); return }
        if (r.action === "__wsDown") { disarm(); moveWorkspace(selectedItem.arg,  1); return }
        if (r.action === "__wsIcon") {
            disarm()
            listReturnIndex = rowIndex
            pushPage("wsIcon")
            return
        }

        if (r.action === "__pickIcon") {
            disarm()
            setWorkspaceIcon(selectedItem.arg, iconChoices[r.arg])
            popPage()
            return
        }

        // Naming it up front, rather than creating "New workspace" and making
        // the user find the rename: the keyboard is already the slowest part of
        // this page and asking twice doubles it.
        if (r.action === "__wsAdd") {
            disarm()
            kbMode = "wsAdd"
            kbTarget = ""
            kbSubject = "workspace"
            keyboard.reset()
            keyboardOpen = true
            return
        }

        if (r.action === "__wsDelete") {
            if (armed !== r.action) { armed = r.action; armTimer.restart(); return }
            disarm()
            if (deleteWorkspace(selectedItem.arg)) popPage()
            return
        }

        if (r.action === "__wsRename") {
            disarm()
            kbMode = "wsRename"
            kbTarget = String(selectedItem.arg)
            kbSubject = r.value || ""
            keyboard.reset()
            keyboardOpen = true
            return
        }

        if (r.action === "__wsTile") {
            disarm()
            listReturnIndex = rowIndex
            selectedTileIndex = r.arg
            pushPage("wsTile")
            return
        }

        if (r.action === "__wsApps") {
            disarm()
            listReturnIndex = rowIndex
            pushPage("wsApps")
            return
        }

        if (r.action === "__tileIcon") {
            disarm()
            listReturnIndex = rowIndex
            pushPage("tileIcon")
            return
        }

        if (r.action === "__pickTileIcon") {
            disarm()
            setTileIcon(selectedItem.arg, selectedTileIndex, iconChoices[r.arg])
            popPage()
            return
        }

        if (r.action === "__tileUp")   { disarm(); moveTile(selectedItem.arg, selectedTileIndex, -1); return }
        if (r.action === "__tileDown") { disarm(); moveTile(selectedItem.arg, selectedTileIndex,  1); return }

        if (r.action === "__tileRemove") {
            if (armed !== r.action) { armed = r.action; armTimer.restart(); return }
            disarm()
            removeTile(selectedItem.arg, selectedTileIndex)
            popPage()
            return
        }

        if (r.action === "__addApp") {
            disarm()
            addTileFromEntry(selectedItem.arg, appChoices[r.arg])
            popPage()
            return
        }

        // Renaming a bluetooth device — same modal, different verb.
        if (r.action === "__rename") {
            disarm()
            kbMode = "rename"
            kbTarget = r.arg
            kbSubject = selectedItem ? (selectedItem.deviceName || selectedItem.label) : ""
            keyboard.reset()
            keyboardOpen = true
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
        // An item action is done with its page; drop back to the list so the
        // result is visible in context rather than behind a stale submenu.
        if (panelPage === "item") popPage()
    }

    // Which keys mean "do the thing". This exists so the confirm gate is not
    // cleared by the very key that is confirming it — see handleKey.
    function isActivateKey(key) {
        if (key === Qt.Key_Return || key === Qt.Key_Enter || key === Qt.Key_Space) return true
        // Right activates in the controls column and in the item actions,
        // except on the volume slider where it nudges the volume instead.
        return column === 1 && key === Qt.Key_Right
               && !(section === "volume" && rowIndex === 0)
    }

    function handleKey(key) {
        // ---- The escape hatch, before anything else can swallow it ----
        // Hyprland binds bare Home and XF86HomePage to quickshell:focusbar, so
        // these normally never reach here. This is the belt-and-braces path for
        // the case where they do: from ANY depth, including with the modal
        // keyboard up, Home leaves. Being unable to get out of a settings page
        // from a sofa is the worst failure this shell can have.
        if (key === Qt.Key_Home || key === Qt.Key_Backspace) {
            keyboardOpen = false
            disarm()
            resetPages()
            column = 0
            if (nav) nav.returnToBar()
            return
        }

        // The keyboard is modal — while it is up it owns every key, including
        // Escape (which cancels it rather than leaving the section).
        if (keyboardOpen) { keyboard.handleKey(key); return }

        // Any NAVIGATION key disarms: moving off a confirm row should forget
        // it. This used to clear UNCONDITIONALLY, at the top of this function,
        // including on the activate key — so the second Enter wiped the arm it
        // was meant to satisfy and simply re-armed. Reboot, Shut down and Log
        // out could be pressed forever and never fired; the entire Power
        // section was dead from the couch.
        if (!isActivateKey(key)) disarm()

        if (column === 0) {
            if (key === Qt.Key_Down)        catIndex = seekCat(catIndex, +1)
            else if (key === Qt.Key_Up) {
                const prev = seekCat(catIndex, -1)
                // Nothing above but headers means we are at the top of the
                // column: hand back to the selector bar.
                if (prev === catIndex) { if (nav) nav.state = "selector" }
                else catIndex = prev
            }
            else if (key === Qt.Key_Right || key === Qt.Key_Return || key === Qt.Key_Enter) {
                // Land on the first row you can actually act on, never on a
                // group header.
                if (rows.length > 0) { column = 1; rowIndex = firstSelectableRow() }
            }
            else if (key === Qt.Key_Escape) { if (nav) nav.state = "selector" }
            return
        }
        // Controls column
        if (key === Qt.Key_Down)       rowIndex = seekRow(rowIndex, +1)
        else if (key === Qt.Key_Up)    {
            const prev = seekRow(rowIndex, -1)
            // Nothing selectable above means the top of the page. Pop a level
            // if there is one, otherwise hand back to the categories.
            if (prev === rowIndex) { if (!popPage()) column = 0 }
            else rowIndex = prev
        }
        else if (key === Qt.Key_Left) {
            if (section === "volume" && rowIndex === 0) setVolume(volumePct - 5)
            // Left is the universal "back" here: out of a submenu, out of the
            // list, then out to the categories. One key, one meaning, however
            // deep you are.
            else if (!popPage()) column = 0
        }
        else if (key === Qt.Key_Right) {
            if (section === "volume" && rowIndex === 0) setVolume(volumePct + 5)
            else activateRow()
        }
        else if (key === Qt.Key_Return || key === Qt.Key_Enter || key === Qt.Key_Space) activateRow()
        else if (key === Qt.Key_Escape) { if (!popPage()) column = 0 }
    }

    Connections {
        target: root.nav
        ignoreUnknownSignals: true
        function onUtilKey(key) { root.handleKey(key) }
    }

    // Home / the bar taking focus back must not leave this page mid-flight.
    // returnToBar() only moves nav.state, so without this the password
    // keyboard stayed mapped over the page and you came back three levels deep
    // in a submenu you had already left.
    onIsNavActiveChanged: {
        if (!isNavActive) {
            keyboardOpen = false
            disarm()
            resetPages()
            column = 0
            rowIndex = 0
        }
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

    onRowsChanged: {
        // A refresh can reshape the list under the cursor — a network appears
        // and pushes a header into the slot the cursor was on. Never leave it
        // parked on something that cannot be activated.
        if (rows.length > 0 && !isSelectable(rowIndex)) rowIndex = firstSelectableRow()
        publishCursor()
    }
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

    // T-060. Was padX 160 / colW 660, i.e. an 80px margin and a 330px column
    // on a 1920 screen — the ratio that made this page read as a narrow strip
    // against a large dead area, while DESIGN.md asks for generous spacing.
    // ctrlPanel is anchored `catViewport.right + panelGap` to `parent.right`,
    // so widening the column takes the space out of the panel automatically
    // and there is nothing else to keep in step.
    readonly property real padX: Theme.sf(200)
    readonly property real colW: Theme.sf(860)
    readonly property real rowH: Theme.sf(128)
    readonly property real cardGap: Theme.sf(28)
    readonly property real ctrlRowH: Theme.sf(112)
    // Group headers ("Connected", "Saved", "Available") — short, because they
    // are a label rather than something you can land on.
    readonly property real ctrlHeaderH: Theme.sf(64)
    readonly property real ctrlRowGap: Theme.sf(14)
    readonly property real panelPad: Theme.sf(40)
    readonly property real panelGap: Theme.sf(56)
    // Shared with the terminal panes, so the two pages start on the same line.
    readonly property real contentTop: Theme.contentTopPx()

    // ---- How far a slot is from the viewport's ends (T-060) ----
    //
    // 1 through the body of the list, ramping to 0 as a slot approaches either
    // end and reaching 0 exactly when its leading edge meets the boundary.
    // That is the whole point: a card is already invisible by the time `clip`
    // would have anything to cut, so the hard edge cannot be seen. A row half
    // out of the viewport is GONE rather than halved — also the better answer
    // on a TV, where there is nothing to gain from a sliver of a row.
    //
    // `catScrollY` is the scroll TARGET while `catColumn.y` is still animating
    // toward it, so this leads the motion by up to the 240ms scroll. That is
    // the right way round: the outgoing card starts fading as the list decides
    // to move, not once it has arrived.
    readonly property real edgeFadePx: Theme.sf(150)

    function edgeFade(slotY, slotH, viewH) {
        if (viewH <= 0) return 1.0

        const top = slotY - catScrollY
        const bottom = viewH - (top + slotH)

        // ⚠ An end with nothing scrolled past it must NOT fade. At the bottom
        // of the list the focused row is flush against the boundary by
        // definition, and the first version of this dimmed "Power" — the row
        // the cursor was actually on — to nothing. Same at the top for
        // "Volume" on an unscrolled list.
        //
        // So push a card away from an end in proportion to how little has
        // gone past it: full exemption when that end holds the list's limit,
        // none once a fade-band's worth has scrolled by, and a continuous ramp
        // between, so nothing pops on the first press.
        const overflow = catExtent - viewH
        const pastTop  = Math.max(0, catScrollY)
        const pastBot  = Math.max(0, overflow - catScrollY)

        const dTop = top    + Math.max(0, edgeFadePx - pastTop)
        const dBot = bottom + Math.max(0, edgeFadePx - pastBot)

        const d = Math.min(dTop, dBot)
        if (d >= edgeFadePx) return 1.0
        if (d <= 0) return 0.0
        return d / edgeFadePx
    }

    // Page transition state, shared with every other element on the page.
    readonly property bool pageRevealed: nav ? nav.pageRevealed : true
    readonly property real dissolveDir: nav ? nav.dissolveDirection : 1.0

    // The tiles' droplet curve, in one place so the two columns cannot drift
    // apart from each other or from the grid.
    function dropletScale(p) { return 0.12 + 0.88 * Math.pow(p, 0.75) }
    function driftFor(p) {
        return (1.0 - p) * Theme.sf(40) * (root.dissolveDir >= 0 ? -1.0 : 1.0)
    }

    // Smooth scrolling offset for categories column when total height exceeds visible area
    readonly property real catScrollY: {
        const viewH = contentArea.height
        if (root.catExtent <= viewH || root.catSlots.length === 0) return 0
        const maxScroll = Math.max(0, root.catExtent - viewH)
        const slot = root.catSlots[root.catIndex]
        if (!slot) return 0

        const itemCenter = slot.y + slot.h / 2
        const ideal = itemCenter - viewH / 2
        return Math.max(0, Math.min(maxScroll, ideal))
    }

    // Smooth scrolling offset for controls rows when rows exceed panel height
    readonly property real ctrlScrollY: {
        const viewH = ctrlPanel.height - 2 * root.panelPad
        if (root.rowsExtent <= viewH || root.rowSlots.length === 0) return 0
        const maxScroll = Math.max(0, root.rowsExtent - viewH)
        const slot = root.rowSlots[Math.min(root.rowIndex, Math.max(0, root.rowSlots.length - 1))]
        if (!slot) return 0

        const slotRelY = slot.y - root.panelPad
        const itemCenter = slotRelY + slot.h / 2
        const ideal = itemCenter - viewH / 2
        return Math.max(0, Math.min(maxScroll, ideal))
    }

    Item {
        id: contentArea
        anchors.fill: parent
        anchors.topMargin: root.contentTop
        anchors.leftMargin: root.padX
        anchors.rightMargin: root.padX
        anchors.bottomMargin: Theme.sf(120)

        // ---- Category column ----
        //
        // A clipped viewport with a taller column scrolling inside it. Note
        // where this closes: ctrlPanel below is a SIBLING of this, not a child.
        // When the viewport was introduced its closing brace was left out and a
        // stray one appended at the end of the file, so the file still parsed
        // while ctrlPanel became a child of this 660px clipped column — its
        // `anchors.right: parent.right` collapsed it and the clip hid the rest.
        // The whole settings panel rendered as nothing, with no QML error.
        Item {
            id: catViewport
            width: root.colW
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            clip: true

            // ---- T-060: the ends dissolve, they do not get sliced ----
            //
            // `clip` alone cut whichever row straddled the viewport edge
            // straight through its middle — "Volume" halved at the top and
            // "System" halved at the bottom — which is the one hard edge in a
            // shell where everything else fades or dissolves.
            //
            // The fade is PER CARD (`root.edgeFade`), not a mask over this
            // viewport. A gradient-alpha `MultiEffect` mask was built first and
            // did not survive contact: on the plugin's defaults it erased the
            // whole column, and with a spread it dimmed the MIDDLE and left the
            // ends solid — the exact opposite of the gradient it was handed.
            // Whatever it was sampling, it was not the mask this code wrote,
            // and three shell restarts did not settle which. Per-card opacity
            // needs no FBO and no second texture, and it can be read straight
            // off the arithmetic. Don't re-introduce the mask.

            Item {
                id: catColumn
                width: root.colW
                height: root.catExtent
                y: -root.catScrollY

                Behavior on y {
                    NumberAnimation { duration: 240; easing.type: Easing.OutQuint }
                }

                // Measured, not derived — group headers are shorter. See catSlots.
                function slotY(i) { return root.catSlots[i] ? root.catSlots[i].y : 0 }
                function slotH(i) { return root.catSlots[i] ? root.catSlots[i].h : root.rowH }

                // ---- The selection, as an even fill ----
                Rectangle {
                    id: catSelection
                    width: root.colW
                    height: catColumn.slotH(root.catIndex)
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
                    // Fades with its row. It is drawn separately from the
                    // cards, so without this it would ride out over the edge
                    // as a bare khaki bar after its card had already gone.
                    opacity: (root.pageRevealed ? 1.0 : 0.0)
                             * root.edgeFade(catColumn.slotY(root.catIndex),
                                             catColumn.slotH(root.catIndex),
                                             catViewport.height)

                    Behavior on y { NumberAnimation { duration: 260; easing.type: Easing.OutQuint } }
                    Behavior on color { ColorAnimation { duration: Theme.durIcon } }
                    Behavior on opacity { NumberAnimation { duration: Theme.durIcon } }
                }

                Repeater {
                    model: root.categories.length

                    delegate: Item {
                        id: catCard
                        required property int index

                        readonly property bool isHeader: root.catIsHeader(index)
                        readonly property bool current: root.catIndex === index && !isHeader
                        readonly property bool focused: root.isNavActive && root.column === 0 && current

                        x: 0
                        y: catColumn.slotY(index)
                        width: root.colW
                        height: catColumn.slotH(index)

                        // Dissolve into the viewport's ends rather than being
                        // clipped through the middle. See root.edgeFade().
                        opacity: root.edgeFade(catColumn.slotY(index),
                                               catColumn.slotH(index),
                                               catViewport.height)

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

                        Item {
                            id: catPill
                            width: Math.max(4, root.colW * catCard.f)
                            height: Math.max(4, root.rowH * catCard.f)
                            x: (parent.width - width) / 2 + root.driftFor(catReveal.progress)
                            y: (parent.height - height) / 2
                            opacity: Math.min(1.0, catReveal.progress * 3.0)

                            readonly property real globalLeft: root.padX + x
                            readonly property real globalTop: root.contentTop + catColumn.y + catCard.y + y

                            LiquidGlass {
                                anchors.fill: parent
                                // Gone when focused so the mercury behind becomes
                                // this card's fill — the tiles' rule.
                                visible: !catCard.isHeader && !catCard.current && root.backdropSource !== null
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
                                visible: !catCard.isHeader && !catCard.current && root.backdropSource === null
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
                                visible: !catCard.isHeader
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
                                visible: !catCard.isHeader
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
                                visible: !catCard.isHeader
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
                                anchors.leftMargin: catCard.isHeader ? Theme.sf(18) : Theme.sf(110)
                                // Sized off the card's FINAL width, not the
                                // animating pill's. Bound to the pill it re-elides
                                // on every frame of the materialise, so a long
                                // label visibly ticks through "Bluetoo…" as it
                                // arrives.
                                width: root.colW - Theme.sf(150)
                                elide: Text.ElideRight
                                text: root.categories[catCard.index].label
                                color: catCard.isHeader ? Theme.khakiLight : Theme.bone
                                font.family: Theme.fontUtil
                                // T-060: the header was sf(30), i.e. 15px at
                                // 1080p, and `Theme.fsMinOnScreen` is 32 —
                                // the only text in the shell rendering below
                                // the shell's own stated floor. Above it now,
                                // with a little room rather than sitting
                                // exactly on the line.
                                font.pixelSize: catCard.isHeader ? Theme.sf(36) : Theme.sf(50)
                                font.weight: catCard.current ? Font.Bold : Font.Medium
                                font.letterSpacing: catCard.isHeader ? Theme.sf(3) : 0
                                font.capitalization: catCard.isHeader ? Font.AllUppercase
                                                                      : Font.MixedCase
                                // Resolves after the glass has formed, so the card
                                // arrives as a body with a label inside it rather
                                // than as one flat thing fading up.
                                opacity: catReveal.lateProgress
                            }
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
            anchors.left: catViewport.right
            anchors.leftMargin: root.panelGap
            anchors.right: parent.right
            height: Math.min(parent.height, root.rowsExtent + 2 * root.panelPad)

            // Slots are measured, not derived — group headers are shorter than
            // rows. See root.rowSlots.
            function slotY(i) { return root.rowSlots[i] ? root.rowSlots[i].y : root.panelPad }
            function slotH(i) { return root.rowSlots[i] ? root.rowSlots[i].h : root.ctrlRowH }

            GlassReveal {
                id: panelReveal
                revealed: root.pageRevealed
                index: 1
                stagger: Theme.revealStagger
                inDuration: Theme.revealIn
                outStagger: Theme.revealOutStagger
                outDuration: Theme.revealOut

                // Re-materialise on every category change, not only on page
                // arrival. Stepping from Volume to Network used to swap the
                // panel's contents instantly under a panel that never moved,
                // so the submenu had no arrival of its own — the one thing the
                // rest of the shell always gives you.
                Connections {
                    target: root
                    function onSubmenuArrived() { panelReveal.replay() }
                }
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

                // Starts as a circle and resolves into the panel's own corner
                // radius, exactly as the terminal droplets do — the hole there
                // opens round and squares up into the pane's rounding as it
                // grows. A body that is the final shape from the first frame
                // reads as a box being scaled; one that rounds down reads as a
                // droplet spreading.
                readonly property real dr: Math.min(
                    Math.min(width, height) / 2,
                    Theme.sf(40) + (Math.min(width, height) / 2 - Theme.sf(40))
                                   * (1.0 - panelReveal.progress))

                LiquidGlass {
                    anchors.fill: parent
                    visible: root.backdropSource !== null
                    source: root.backdropSource
                    // Large surface, so the full-strength preset rather than
                    // the toned-down tile one.
                    glassPreset: "surface"
                    cornerRadius: panelBody.dr
                    glassOpacity: Math.min(1.0, panelReveal.progress * 1.4)
                    globalX: root.padX + ctrlPanel.x + (ctrlPanel.width - width) / 2
                    globalY: root.contentTop + (ctrlPanel.height - height) / 2
                    rootWidth: root.width
                    rootHeight: root.height
                }

                Rectangle {
                    anchors.fill: parent
                    visible: root.backdropSource === null
                    radius: panelBody.dr
                    color: Qt.rgba(0.028, 0.033, 0.028, 0.88)
                }

                Rectangle {
                    anchors.fill: parent
                    radius: panelBody.dr
                    color: "transparent"
                    border.width: Math.max(1, Theme.sf(2))
                    border.color: root.isNavActive && root.column === 1
                        ? Qt.rgba(0.831, 0.773, 0.663, 0.55)
                        : Qt.rgba(0.831, 0.773, 0.663, 0.26)
                    Behavior on border.color { ColorAnimation { duration: Theme.durIcon } }
                }

                // ---- The travelling rim ----
                readonly property real rimAlpha:
                    Math.sin(Math.PI * Math.min(1, Math.max(0, panelReveal.progress)))

                // Outer soft glow, a touch outside the edge.
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: -Theme.sf(10)
                    radius: panelBody.dr + Theme.sf(10)
                    color: "transparent"
                    border.width: Math.max(1, Theme.sf(3))
                    border.color: Qt.rgba(0.741, 0.718, 0.420, 0.20 * panelBody.rimAlpha)
                    visible: panelBody.rimAlpha > 0.01
                }

                // The bright edge itself.
                Rectangle {
                    anchors.fill: parent
                    radius: panelBody.dr
                    color: "transparent"
                    border.width: Math.max(1, Theme.sf(2))
                    border.color: Qt.rgba(0.88, 0.84, 0.48, 0.85 * panelBody.rimAlpha)
                    visible: panelBody.rimAlpha > 0.01
                }
            }

            Item {
                id: rowsViewport
                anchors.fill: parent
                clip: true

                Item {
                    id: rowsContainer
                    width: parent.width
                    height: Math.max(parent.height, root.rowsExtent + 2 * root.panelPad)
                    y: -root.ctrlScrollY

                    Behavior on y {
                        NumberAnimation { duration: 240; easing.type: Easing.OutQuint }
                    }

                    // Selection body for the rows — an even fill that slides between
                    // slots, for the reason catSelection gives at length.
                    Rectangle {
                        id: rowSelection
                        x: root.panelPad
                        width: Math.max(0, parent.width - 2 * root.panelPad)
                        height: ctrlPanel.slotH(Math.min(root.rowIndex, Math.max(0, root.rows.length - 1)))
                        y: ctrlPanel.slotY(Math.min(root.rowIndex, Math.max(0, root.rows.length - 1)))
                        radius: height / 2

                        visible: root.rows.length > 0
                        opacity: (root.isNavActive && root.column === 1 && root.pageRevealed
                                  && root.isSelectable(root.rowIndex)) ? 1.0 : 0.0

                        color: root.armed !== ""
                            ? Qt.rgba(0.88, 0.62, 0.30, 0.34)
                            : Qt.rgba(0.741, 0.718, 0.420, 0.28)

                        Behavior on y { NumberAnimation { duration: 220; easing.type: Easing.OutQuint } }
                        Behavior on color { ColorAnimation { duration: Theme.durIcon } }
                        Behavior on opacity { NumberAnimation { duration: Theme.durIcon } }
                    }

                    // Why an action did not happen.
                    Text {
                        anchors.top: parent.bottom
                        anchors.topMargin: Theme.sf(30)
                        anchors.left: parent.left
                        anchors.right: parent.right
                        wrapMode: Text.WordWrap
                        visible: root.notice.length > 0
                        text: root.notice
                        color: Theme.khakiLight
                        font.family: Theme.fontUtil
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
                            readonly property bool isHeader: !!row && row.kind === "header"
                            readonly property bool current: root.rowIndex === index && !isHeader
                            readonly property bool focused: root.isNavActive && root.column === 1 && current
                            readonly property bool inert: !row || !row.action

                            x: root.panelPad
                            y: ctrlPanel.slotY(index)
                            width: Math.max(0, ctrlPanel.width - 2 * root.panelPad)
                            height: ctrlPanel.slotH(index)

                            GlassReveal {
                                id: rowReveal
                                revealed: root.pageRevealed
                                index: 2 + rowCard.index
                                stagger: Theme.revealStagger
                                inDuration: Theme.revealIn
                                outStagger: Theme.revealOutStagger
                                outDuration: Theme.revealOut

                                Connections {
                                    target: root
                                    function onSubmenuArrived() { rowReveal.replay() }
                                }
                            }

                            readonly property real f: root.dropletScale(rowReveal.progress)

                            Item {
                                id: rowPill
                                width: Math.max(4, rowCard.width * rowCard.f)
                                height: Math.max(4, rowCard.height * rowCard.f)
                                x: (parent.width - width) / 2 + root.driftFor(rowReveal.progress)
                                y: (parent.height - height) / 2
                                opacity: Math.min(1.0, rowReveal.progress * 3.0)

                                Rectangle {
                                    anchors.fill: parent
                                    radius: height / 2
                                    color: (!rowCard.focused && rowCard.current)
                                         ? Qt.rgba(0.831, 0.773, 0.663, 0.07)
                                         : "transparent"
                                    Behavior on color { ColorAnimation { duration: 120 } }
                                }

                                // ---- Device type icon (T-048) ----
                                //
                                // Only rows that carry an `icon` get one — the
                                // bluetooth device rows. The category column
                                // next door deliberately uses Blob markers
                                // instead, because it would need nine icons
                                // that do not exist; here the icon is real
                                // information (which of these is the gamepad,
                                // which the headphones) and bluez tells us the
                                // type, so it earns its place.
                                Image {
                                    id: rowIcon
                                    visible: !!rowCard.row && !!rowCard.row.icon
                                             && !rowCard.isHeader
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.left: parent.left
                                    anchors.leftMargin: Theme.sf(36)
                                    width: Theme.sf(58)
                                    height: Theme.sf(58)
                                    opacity: rowReveal.lateProgress
                                             * (rowCard.focused ? 1.0 : 0.72)
                                    source: (rowCard.row && rowCard.row.icon)
                                        ? Qt.resolvedUrl("../icons/" + rowCard.row.icon + ".svg")
                                        : ""
                                    // Rendered at the size it is drawn at, the
                                    // same as Tile.qml — an SVG scaled up from
                                    // its natural size goes soft on the TV.
                                    sourceSize.width: Theme.sf(58)
                                    sourceSize.height: Theme.sf(58)
                                    smooth: true
                                    asynchronous: true
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.left: parent.left
                                    anchors.leftMargin: rowCard.isHeader ? Theme.sf(14)
                                                      : rowIcon.visible ? Theme.sf(126)
                                                                        : Theme.sf(36)
                                    width: rowCard.width * 0.60
                                    elide: Text.ElideRight
                                    opacity: rowReveal.lateProgress
                                    text: {
                                        const r = rowCard.row
                                        if (!r) return ""
                                        if (r.confirm && root.armed === r.action) return r.label + " — press again"
                                        return r.label
                                    }
                                    color: rowCard.isHeader ? Theme.khakiLight
                                         : rowCard.inert ? Theme.boneDim : Theme.bone
                                    font.family: Theme.fontUtil
                                    font.pixelSize: rowCard.isHeader ? Theme.sf(30) : Theme.sf(44)
                                    font.weight: rowCard.focused ? Font.Bold : Font.Normal
                                    font.letterSpacing: rowCard.isHeader ? Theme.sf(3) : 0
                                    font.capitalization: rowCard.isHeader ? Font.AllUppercase
                                                                          : Font.MixedCase
                                }

                                SignalBars {
                                    visible: !!rowCard.row && rowCard.row.kind === "network"
                                    opacity: rowReveal.lateProgress
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.right: parent.right
                                    anchors.rightMargin: (rowCard.row && rowCard.row.value !== "")
                                        ? Theme.sf(330) : Theme.sf(60)
                                    strength: rowCard.row && rowCard.row.signal !== undefined
                                              ? rowCard.row.signal : 0
                                    activeColor: rowCard.focused ? Theme.bone : Theme.khakiLight
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.right: parent.right
                                    anchors.rightMargin: Theme.sf(36)
                                    opacity: rowReveal.lateProgress
                                    visible: !!rowCard.row && rowCard.row.value !== ""
                                             && !rowCard.isHeader
                                             && !(root.section === "volume" && rowCard.index === 0)
                                    text: rowCard.row ? rowCard.row.value : ""
                                    color: (rowCard.row && (rowCard.row.value === "active"
                                                            || rowCard.row.value === "connected"
                                                            || rowCard.row.value === "on"))
                                        ? Theme.green
                                        : (rowCard.row && rowCard.row.value === "locked")
                                            ? Theme.boneDim
                                            : Theme.khakiLight
                                    font.family: Theme.fontUtil
                                    font.pixelSize: Theme.sf(38)
                                }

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
                                        font.family: Theme.fontUtil
                                        font.pixelSize: Theme.sf(38)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // ---- Wi-Fi password entry ----
    //
    // Modal, and drawn over BOTH columns rather than inside the panel: it needs
    // the full width for a keyboard, and while it is up nothing else on the
    // page is reachable anyway (handleKey routes every key into it).
    Rectangle {
        anchors.fill: parent
        visible: root.keyboardOpen
        // Darken what is behind rather than hide it, so it still reads as a
        // layer over the settings page and not as a different screen.
        color: Qt.rgba(0.016, 0.020, 0.018, 0.82)
    }

    Item {
        anchors.fill: parent
        visible: root.keyboardOpen

        Text {
            id: kbTitle
            anchors.horizontalCenter: parent.horizontalCenter
            y: root.contentTop
            text: root.kbMode === "wsAdd" ? "Name the new workspace"
                  : root.kbMode === "wsRename" ? ("Rename " + root.kbSubject)
                  : root.kbMode === "rename"   ? ("Rename " + root.kbSubject)
                                               : ("Join " + root.kbSubject)
            color: Theme.bone
            font.family: Theme.fontPrimary
            font.pixelSize: Theme.sf(52)
        }

        OnScreenKeyboard {
            id: keyboard
            anchors.horizontalCenter: parent.horizontalCenter
            y: kbTitle.y + Theme.sf(96)
            width: Math.min(parent.width - 2 * root.padX, Theme.sf(1900))
            prompt: root.kbMode === "wsAdd" ? "workspace name"
                    : (root.kbMode === "rename" || root.kbMode === "wsRename")
                      ? "new name" : "password"
            doneLabel: root.kbMode === "wsAdd" ? "create"
                       : (root.kbMode === "rename" || root.kbMode === "wsRename")
                         ? "rename" : "connect"

            onAccepted: (value) => {
                root.keyboardOpen = false
                if (value.length === 0) {
                    root.notice = (root.kbMode === "rename" || root.kbMode === "wsRename"
                                   || root.kbMode === "wsAdd")
                                  ? "No name entered" : "No password entered"
                    return
                }
                // Create, then walk straight into the new workspace's own page,
                // where Icon and "Add a program" are one press away. Creating a
                // page and dumping the user back at the list means they have to
                // find it again to do the two things they obviously came for.
                if (root.kbMode === "wsAdd") {
                    const id = root.addWorkspace(value)
                    if (id > 0) {
                        root.selectedItem = { kind: "workspace",
                                              label: value, arg: id }
                        root.itemReturnPage = ""
                        root.pushPage("item")
                    }
                    return
                }
                // A workspace rename is local — it never touches settings.sh,
                // and it must NOT pop the page: the user is standing in the
                // workspace's own menu and expects to still be there.
                if (root.kbMode === "wsRename") {
                    root.renameWorkspace(Number(root.kbTarget), value)
                    return
                }
                // Both of these carry a SECOND argument to the backend, which
                // reads it as VALUE2 — never as "${5:-}" inside a function,
                // where the positional parameters are the function's own and
                // always empty. That bug made connect-with-password unreachable
                // once already; see settings.sh's comment on VALUE2.
                if (root.kbMode === "rename") {
                    root.act("rename", root.kbTarget, value)
                } else {
                    root.act("connect-with-password", root.kbTarget, value)
                }
                root.popPage()
            }

            onCancelled: {
                root.keyboardOpen = false
            }
        }
    }
}
