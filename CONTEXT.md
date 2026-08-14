# NUC TV Shell — Context & Handoff Document (Opus overnight run)

---

## ✅ RESOLVED 2026-08-14 ~12:50 — the black screen was Quickshell, not Kodi

**Root cause: Quickshell survived the HDMI cable move as a live process with no layer surfaces.** Its own log:

```
Received event: "monitorremoved>>FALLBACK"
Got removal for monitor "FALLBACK" which was not previously tracked.
There are no outputs - creating placeholder screen
```

It never re-binds to the real output when the monitor returns. The process keeps running and keeps handling Hyprland IPC events — perfectly healthy to `pgrep` — but never maps a bar or grid again. So **nothing was drawing at all**, which is why the entire screen was black and why Kodi *and* the bar appeared to vanish together. Confirmed by `hyprctl layers` showing **no** `nuc-tv-shell-*` namespaces at all while `pgrep quickshell` reported a live pid. `pkill -x quickshell` + relaunch restored everything immediately.

**Fixed by T-043** — `system/quickshell-watchdog.sh`, wired into `autostart.lua` and running live. See that ticket for the detection logic and why it's scoped the way it is.

**Two diagnostic lessons worth keeping:**
1. **`pgrep` is not a health check for Quickshell.** A live pid proves nothing — check `hyprctl layers | grep nuc-tv-shell-bar` instead. That surface is mapped unconditionally in every nav state, so its absence is unambiguous breakage.
2. The scanout theory below was **wrong** — `grim` was reporting the screen accurately the whole time. It really was black. Don't spend time on `no_direct_scanout` next time; check the layer surfaces first, it's one command.

The original notes are kept below for the record, with the incorrect parts marked.

---

## ⚠ (SUPERSEDED — see resolution above) 2026-08-14 ~01:20

**Symptom: launching Kodi now gives a completely black screen. It worked earlier the same evening (user watched BBC iPlayer through it for a long stretch with no trouble).**

**What is NOT the cause — already ruled out, don't re-litigate:**
- **Not the Python segfault.** Kodi is *running*, not crashed — `pgrep` showed live `kodi.bin` (pid 58056), and `coredumpctl` shows **no** coredump since 00:58:05, well before this started. Its log reaches the home screen normally.
- **Not the Quickshell backdrop bug** fixed in `e5e8df6`. `hyprctl layers` showed only `nuc-tv-shell-bar` mapped, with `nuc-tv-shell-grid` correctly absent — i.e. the shell was properly in `app_running` and was *not* painting its opaque `#0A0A0A` backdrop over Kodi.
- **Not a driver/mesa update.** The user installed `flatpak` at 01:16:26, immediately before this appeared. `/var/log/pacman.log` shows that transaction as **installs only, zero upgrades**: `flatpak 1:1.18.1-1.1`, `ostree`, `composefs`, `libmalcontent`, `xdg-dbus-proxy`. Nothing GPU-related, no partial upgrade.
- **No Kodi flatpak is installed** — `flatpak list --app` is empty. The migration was never started. The running Kodi is still the native `extra/kodi 21.3-5`.

**The strongest clue, and where to start:** the screenshot is black *everywhere*, **including the Quickshell bar**, which had been rendering correctly minutes before and whose surface is still mapped at `0 0 3840 300`. Two independent surfaces going black at once points at **compositing/output**, not at Kodi. Note also `hyprctl layers` reported the bar layer with `a: 0` in this state, where it read `a: 1` when visibly rendering earlier — worth understanding what that field actually means.

**~~Caveat worth checking first — the screenshot may be lying.~~ WRONG, this theory was a dead end.** It proposed that Hyprland's direct scanout on a fullscreen window made `grim` capture black while the TV looked fine. It did not: `grim` was accurate, the screen really was black, and the cause was Quickshell having no output to draw to. Recorded here as a wrong turn so it isn't repeated.

**Suggested first experiments, cheapest first:**
1. Ask the user what the TV physically shows. This is free and may end the investigation.
2. `pkill -x quickshell`, then look at Kodi alone. Isolates shell vs. compositor vs. app in one step.
3. Launch Kodi with the shell dead *and* on a workspace with nothing else, then `grim`. If still black, try `hyprctl keyword misc:no_direct_scanout true` and re-capture to settle the scanout question.
4. Compare against a known-good client — put a kitty window fullscreen on ws1 and capture. If that is also black, it is definitively compositor-side and nothing to do with Kodi.

**Context on the Flatpak plan (was in progress when this appeared):** the user asked "do we need to do this?" and the honest answer was *probably not yet*. The Flathub app is `tv.kodi.Kodi` (**not** `org.xbmc.Kodi`), it does **not** bundle its own Python — it runs on `org.freedesktop.Platform` **24.08**, i.e. **Python 3.12** rather than the system's 3.14. That is a real risk reduction but not a guaranteed fix: upstream [xbmc/xbmc#27437](https://github.com/xbmc/xbmc/issues/27437) shows Kodi 22 crashing the same way on Python 3.13 with no fix available, and there are older reports of 3.12 segfaults on Arch. `flatpak` is now installed either way, so the option remains open at zero further cost.

**Cheaper Kodi fix that was agreed but never carried out** — do this before any migration: Umbrella's Trakt is **not** authorised (its `trakt.isauthed=false`; the standalone `script.trakt` is separately authed and that does **not** cover Umbrella). The Arctic Horizon 2 home screen therefore carries a *"Similar to Recently Watched (Trakt)"* widget that 404s and **retries roughly every 20 seconds, forever** — confirmed again in tonight's log at 01:17:33. Each retry is a Python script invocation that runs and tears down, which is exactly the code path that segfaults. Removing that widget (or authorising/disabling Umbrella's Trakt) is a five-minute, no-sudo, fully reversible change that should sharply cut the crash exposure. It is a real bug regardless of whether it fixes the crashes.

---

Prepared 2026-08-13 evening. This is the entry point for Claude Opus picking this project up unattended overnight. **Read this fully before touching anything**, then read `CLAUDE.md` (architecture/visual spec) and `TICKETS.md` (task breakdown). Two other repos exist alongside this one — see §5 — don't confuse them.

---

## 0. Hard rules — read first, these are not optional

1. **NEVER run `sudo`, directly or indirectly** (this includes tools that shell out to it internally, e.g. `hyprpm list`/`update`/`add`). This machine (`camelpigeonmaschine`) has a `pam_faillock` deny=3/600s lockout that has already bitten twice, once badly enough to block the user's own login. If a step needs a privileged command, **write it out and stop — hand it to the user to run themselves**, don't attempt `sudo -n` speculatively unless you've confirmed `sudo -n true` succeeds first. Full detail in memory `no-sudo-on-nuc`.
2. **Assume a live Claude Code / terminal session may be running physically on workspace 5 (Terminal) of this machine right now.** Killing/relaunching workspace 5's terminals (re-running `system/terminal-layout.sh` for real, or restarting Quickshell/Hyprland) can kill that session outright. If a task requires this, **don't do it unattended** — either skip it and leave a clear note, or if truly unattended overnight with nobody at the TV, it's probably fine (the risk is to *this* session specifically) — but flag it in your summary either way.
3. **Quickshell's `PanelWindow` grabs exclusive keyboard input system-wide** while in SELECTOR/GRID nav state (`WlrKeyboardFocus.Exclusive`). Any ad-hoc test run of Quickshell (`quickshell -p ...`) will freeze all keyboard input on the physical TV. Always background it, cap the run to a few seconds, and `pkill -x quickshell` immediately after. Don't leave a second Quickshell instance running alongside the real autostarted one.
   - **To escape a stuck grab, use `Super+Shift+Escape`, not `pkill`.** That bind (`quickshell:release`) hands the grab back to Hyprland while leaving the shell, its state and its surfaces intact; any focusbar bind (Super+Space/Escape/H/BackSpace) takes it back. `pkill` was the *only* documented route for a long time, which was wrong — it throws away the whole shell to solve a focus problem, and on this machine restarting Quickshell is not free (see T-043).
   - `pkill -x quickshell` is still correct for a **genuinely hung** process, since a hung event loop can't handle the shortcut either — and still correct for cleaning up an ad-hoc test instance.
   - Note that **Hyprland's own keybinds keep firing during the grab** — that's why `Super+Return` can always get you a terminal. The compositor is never the thing that's stuck.
4. **One ticket at a time, per `CLAUDE.md` rule 1.** Don't improvise architecture (rule 2) — where this doc flags an architecture deviation from `CLAUDE.md`, that deviation is already decided and intentional; follow the deviation, don't "fix" it back to the literal spec text.
5. Never trust your own internal/console logging as proof something worked — verify the *external* effect (`hyprctl` state, an actual file, `nordvpn status`, etc). This project has already shipped two "verified working" claims that were wrong for exactly this reason (Hyprland dispatch silently WARN-failing; `hl.dsp.window.close` silently no-op'ing on non-focused windows). See §4.

---

## 1. System Architecture & Environment (current, verified)

- **Hardware**: Intel NUC7i5BNK (Core i5-7260U, Iris Plus 640, ~7.6GB RAM per `free -h` — PREFLIGHT.md's assumed 16GB is **unconfirmed/likely wrong**, nobody has resolved this), 238GB NVMe SSD.
  - No hardware AV1 decode. `extensions/force-h264` (ported verbatim from the old `tellybox` repo) is loaded into Chromium kiosk launches to block VP9/AV1 fallback.
- **OS**: CachyOS, Hyprland 0.56.2 (Wayland-only, Lua-based config — NOT the old `.conf` hyprlang format PREFLIGHT/CLAUDE.md examples show).
- **Display**: TV confirmed on DP-1, native 4K (3840x2160), NOT the 1080p the spec assumes. **RESOLVED 2026-08-14 — now running 3840x2160@60.** It was never the "HDMI UHD Color" toggle (that theory was wrong and was recorded as fact for days; the toggle doesn't exist in this TV's menus). The cable was in the TV's **HDMI 3**, which is a genuinely HDMI-1.4-only input: its EDID reported max TMDS 300 MHz, no 4K@60/50 modes, and no HDMI Forum data block at all. The `3840x2160@60` in `availableModes` was a kernel-synthesised phantom, which is why Hyprland accepted `@60` and silently committed `@30`. Moving the cable to the TV's **HDMI 1** fixed it — that port advertises HDMI Forum VSDB, 600 MHz TMDS, SCDC, VIC 97/96. **Lesson: `availableModes` is not a capability list — decode the EDID (`edid-decode /sys/class/drm/card1-DP-1/edid`) before theorising.** See `hyprland/config/monitors.lua` for the full write-up.
- **Compositor config**: `hyprland/config/*.lua`, symlinked live at `~/.config/hypr` → this repo's `hyprland/` dir (done, see T-006 below).
- **Shell UI**: Quickshell (Qt 6.8+ QML layer-shell), `quickshell/shell.qml` entry point, autostarted via `exec-once` in `autostart.lua` (not a systemd service — a plain kill via `pkill quickshell` is always safe/stable, it won't auto-relaunch until next Hyprland restart).

### Workspace map — ⚠️ THREE different orderings exist across the docs, this needs resolving (see new ticket T-020a below)
| Source | 1 | 2 | 3 | 4 | 5 | 6 | 7 |
|---|---|---|---|---|---|---|---|
| `CLAUDE.md` static spec (both copies, stale) | Media | DJ | Gaming | Util | Terminal | Apps/PC | — |
| **Live/actual** (`config.json`, `hyprland/config/workspaces.lua`, this doc) | Media | DJ | **Util** | **Gaming** | Terminal | PC | Dev (temp scratch, see §4) |
| User's confirmed-but-unbuilt target (2026-08-13 checkpoint, icon SVGs pending from user) | Media | **Audio** (renamed from DJ) | Gaming | Terminal | **Computer** (renamed from PC) | **Utilities** (renamed from Util, moved to end) | n/a |

**The live/actual column is what's currently running and safe to treat as ground truth for anything NOT touching workspace order.** The third column is a confirmed user decision that has never been implemented — don't implement it speculatively without re-confirming (it needs the user's own icon SVGs, which were promised but not yet delivered as of the last checkpoint). Treat T-020a below as the ticket that resolves this, not ad-hoc edits elsewhere.

- Key routing: `NavigationController.qml` drives a 3-state machine (SELECTOR → GRID → APP_RUNNING) per `CLAUDE.md`. Confirmed working on hardware for the Media workspace at minimum.
- **Real dispatch gotchas** (already found, already fixed where they show up, but relevant if writing NEW dispatch calls): `hyprctl dispatch <name> <args>` / Quickshell's `Hyprland.dispatch()` need the Lua dispatcher expression form (`hl.dsp.focus({workspace = N})`), not the classic `"workspace N"` string — the old format fails silently (WARN in the Hyprland IPC log, no exception). `hl.dsp.window.close({address = "..."})` silently only closes the *focused* window regardless of the address passed — use `kill <pid>` (from `hyprctl clients -j`) to close a specific non-focused window instead.

---

## 2. Actual ticket status vs. `TICKETS.md` checkboxes (now corrected in that file, this is the narrative)

`TICKETS.md`'s checkboxes were badly stale before this pass — real work via git history/on-hardware testing was far ahead of what the file showed (most of Phase 2-4 was marked `[ ]` despite being built, committed, and partly live-verified). Checkboxes have now been corrected in `TICKETS.md` directly; this section is the reasoning, with evidence, so Opus doesn't have to re-derive it:

**Done, verified on real hardware:**
- **T-001** Repo skeleton — done.
- **T-006** Hyprland base config — done, live-symlinked, `hyprctl configerrors` clean, user manually confirmed keyboard/touchpad/workspace-switch/terminal-launch/close-window all work.
- **T-008 / T-018** (terminal workspace 3-pane layout) — done. `system/terminal-layout.sh`, idempotent, wired into `NavigationController`. Left pane = Claude Code (`kitty --hold -e claude`), top-right = Asciiquarium auto-loop (`system/asciiquarium-loop.sh` — **package not confirmed installed, needs `sudo pacman -S asciiquarium` handed to the user**), bottom-right = blank terminal. `dwindle.force_split=2`/`preserve_split=true` fix applied so the layout is deterministic.
- **T-009** Quickshell entry point/layer-shell surface — done.
- **T-010 / T-011 / T-012** Nav state machine, selector bar, content grid — done, built together. **Architecture deviation from `CLAUDE.md` (intentional, keep it)**: `SelectorBar`/`ContentGrid` are embedded regions inside `shell.qml`'s single `PanelWindow`, not separate `PanelWindow`s as the literal spec text says — avoids each wanting its own keyboard grab. `ContentGrid.qml` is config-driven off `config.json`'s `workspaces[].tiles`, NOT via the per-workspace files the original file tree in `CLAUDE.md` describes.
- **T-013 / T-019** Real app launching + PC/taskbar workspace — done. Workspace 6 has a working taskbar (open-app pills, click-to-focus, close button, minimize/restore was tried and reverted per user request — don't reintroduce).

**Done in code, functionally real but not fully hardware-verified / has known gaps — flagged `[~]` not `[x]`:**
- **T-002** CachyOS install script — written, idempotent-by-design, never actually run end-to-end (no passwordless sudo in that session). Hand to user to run if picked up again; don't attempt yourself (rule 0.1).
- **T-003** NordVPN setup — the *script* is unverified, but the **real NordVPN login is fully done and live** (separately, manually, per memory): NordLynx, kill switch on, DNS set, autoconnect UK, logged in as hfcoulton93@gmail.com, sub active until Sep 10 2026. Don't redo login. If re-verifying, just check `nordvpn status`/`nordvpn account` — don't touch login flow.
- **T-004** VPN monitor daemon — `vpn/nord-monitor.sh` exists and matches spec (polls `nordvpn status`, writes `/tmp/vpn-status.json` every 10s, measures latency). **Gap vs ticket**: no auto-rotation on poor quality (the "if latency > 150ms, disconnect+reconnect" logic from `CLAUDE.md`/the ticket is not implemented, it only reports). Not yet wired as a systemd unit (`nord-monitor.service` in the acceptance criteria doesn't exist).
- **T-007** Window rules — real `hyprland/config/windowrules.lua` written with actual class regexes (Kodi, Mixxx/Nicotine+, Steam, Chromium kiosk classes) rather than the placeholder that earlier memory notes describe — but these class names were **derived from package documentation, not confirmed via a live `hyprctl clients` capture of each app actually running**. Treat as "should work, spot-check the ones you touch tonight, don't assume perfect."
- **T-016** Util workspace controls — `UtilWorkspace.qml` (374 lines) has volume + VPN status live and working. **Audio output switching (PipeWire sink toggle via `wpctl status`/`wpctl set-default`) is NOT implemented** — this is explicitly the single item CONTEXT.md's previous "Next Steps" section called out. Good self-contained overnight task, doesn't touch anything live/risky.

**Not started (real gaps, prioritized list is in §6):**
- T-014 (Media workspace polish — tiles/icons exist and work per the deviation above, but re-check against T-014's specific acceptance criteria, e.g. "no Chromium toolbar visible", "VPN active during streaming" verification), T-015 (DJ workspace — `DJWorkspace.qml` is a 5-line dead stub, functionality doesn't exist through `ContentGrid`/`config.json` either beyond 2 tiles — the 3rd "RekordBox alternative" tile was never decided, still open per `CLAUDE.md`), T-017 (Gaming — same dead-stub situation, `GamingWorkspace.qml` is empty, though `config.json` has a Steam tile and windowrules.lua has Steam classes, so it may partly work through the generic grid path — untested), T-020 (remove dev keybinds — **blocked/needs rework**, see §4), T-021 through T-030 (all Phase 5 visual polish: hyprglass/hyprfx/hyprglaze, liquid-bleed shader, smoke transitions, boot pipeline, error handling, perf audit), T-031-035 (nice-to-have future), T-036-042 (separate `crate-dig`/Vibesort/Autodig music-tooling project, entirely unstarted, lower priority than finishing the TV shell itself).

**Known dead code to clean up, not urgent**: `quickshell/workspaces/MediaWorkspace.qml`, `DJWorkspace.qml`, `GamingWorkspace.qml` are all empty placeholder stubs (`// placeholder, implemented in a later ticket`) left over from the pre-deviation file tree in `CLAUDE.md`. They're not imported/used — `ContentGrid.qml` + `config.json` replaced them. Either delete them or update `CLAUDE.md`'s file tree to stop listing them as if they're where the logic lives — either way, don't add real code to them, that would just create two competing implementations.

---

## 3. Ticket-number hazard

Ticket numbers in this project have been **reused for different things at least twice** across renumbering passes that happened informally in chat/memory rather than in the file:
- An earlier version of this doc's own "Next Steps" section called something "T-014 Audio Sink Output Switcher" — in the *current* `TICKETS.md`, T-014 is "Media workspace" and the audio-switcher work is actually part of **T-016**'s acceptance criteria.
- Session memory elsewhere refers to a "T-018 blinking eye" ticket (built, then fully reverted per user request — don't reintroduce it) — in the *current* `TICKETS.md`, T-018 is "Terminal workspace" (Phase 4), a completely different, unrelated ticket that also happens to be done.

**Always resolve a "T-0XX" reference against the current `TICKETS.md` ticket *titles*, never trust a bare number from an older doc or memory without cross-checking.** This doc's own numbering below is checked against the live `TICKETS.md` as of 2026-08-13.

---

## 4. Loose ends needing a decision or cleanup before Phase 5 polish work

1. **Workspace reorder/rename (Media/Audio/Gaming/Terminal/Computer/Utilities)**: confirmed by the user, not implemented — blocked on the user supplying their own icon SVGs (a first-pass reconstruction was rejected as "close but far"). **Do not attempt to draw/guess the icons yourself tonight** — that was already tried and explicitly rejected. If the SVGs still haven't arrived, skip the visual part but it's safe to prep the **non-visual** plumbing (config.json field renames, Hyprland workspace ID renumbering in `binds.lua`/`windowrules.lua`/`workspaces.lua`/`terminal-layout.sh`'s hardcoded `WS=5`) as long as you treat it as a live-compositor change needing a live-swap the same as T-006 was — i.e. build and verify syntactically, but don't force-swap it into the live symlinked config unattended if there's any chance someone's using the TV. New ticket **T-020a** below tracks this explicitly since nothing in `TICKETS.md` currently does.
2. **Workspace 7 ("dev") is live scaffolding that was explicitly meant to be temporary** — git commit `7178b95`: "Add temp ws7 'dev' scratch workspace with a terminal, remove when project's done." It's in `config.json`, `workspaces.lua`, and the selector bar. **T-020 ("Remove dev keybinds") as currently written doesn't cover this** — it's about removing `Super+1..6` keybinds, not about ws7. Don't close T-020 as satisfying ws7 removal; they're different things. Leave ws7 in place unless explicitly asked to remove it — it may still be in active use.
3. **`hyprpm`/`hyprglass`/`hyprfx` install status**: still blocked. `hyprpm` unconditionally attempts an internal `sudo` bootstrap on *every* invocation, not just first run, so it can never be driven without a human at an interactive terminal (rule 0.1). This gates all of Phase 5 (T-021 needs hyprglass, T-025/T-026 lean on hyprfx). If Phase 5 work is attempted tonight, the realistic ceiling is "write the config/shader files and document exactly what commands the user needs to run themselves" — not "get it running live."
4. **Asciiquarium package**: confirmed NOT installed (`pacman -Qi asciiquarium` fails). It's in Arch's official `extra` repo (`sudo pacman -S asciiquarium`), not AUR. Hand this exact command to the user; don't try to install it yourself.
5. **`packages.txt` / `system/setup.sh`**: not run end-to-end (see T-002 above). If any package need surfaces tonight, check whether it's already installed (`pacman -Qi <pkg>`) before assuming it needs installing, and if it genuinely needs installing, that's another "hand it to the user" item, not something to `sudo pacman -S` yourself.

---

## 5. Related repos — don't confuse these three

| Path | What it is | Status |
|---|---|---|
| `~/nuc-tv-shell` (this repo) | **The live, working implementation.** Symlinked into `~/.config/hypr` and (partially) `~/.config/quickshell`. This is what you edit. | Active |
| `~/Projects/kodisetup` | The original spec source — `CLAUDE.md`, `TICKETS.md`, `PREFLIGHT.md` live here too, byte-identical to this repo's copies as of last check. Historically the two `TICKETS.md`/`CLAUDE.md` copies have drifted before (see memory) because edits only landed in one. | **Treat as read-only reference now that `~/nuc-tv-shell` exists** — edit `~/nuc-tv-shell`'s copies going forward, and if you edit one, mirror the change to `~/Projects/kodisetup`'s copy too, exactly as this handoff pass did, so they don't silently diverge again. |
| `~/Projects/tellybox` | **The OLD system** — this is the "telebox/tallybox" repo referenced in chat. Full working Linux Mint XFCE / X11 setup: Chrome kiosk web hub (4 skinnable themes) as the home hub, talking to a Python `server.py` backend on port 7788, launching Kodi/Channel4/Mubi via shell scripts, with NordVPN killswitch automation and a custom `force-h264` Chrome extension for hardware video decode. Its own `oldKodi/MEDIA_CENTER_ARCH_HYPRLAND_GUIDE.md` is literally an earlier draft of the Arch+Hyprland+Quickshell migration plan that became this project. | **Archival/reference only** — the Chrome-kiosk-hub architecture it describes is fully superseded by Quickshell here; don't resurrect it. See §5a below for what's still worth reusing from it. |

### 5a. What's genuinely reusable from `tellybox` (old Mint setup) vs. already ported vs. superseded

**Already ported (don't re-port, just verify if touching the area):**
- `extensions/force-h264/` — copied verbatim into this repo, already wired into the Chromium kiosk launchers.
- 16+ vector SVG icons — already imported into `quickshell/icons/`.
- The four `apps/launch-*.sh` kiosk scripts here are this project's equivalent of `tellybox/oldKodi/apps/{channel4,kodi,mubi}.sh`, already rewritten for Wayland/Ozone per the migration guide's own recommendations.

**Real, unclaimed reuse opportunities — good candidates for tonight, all low-risk (pure scripting, nothing touches the live compositor):**
- `oldKodi/apps/poweroff.sh` / `reboot.sh` — trivial (`systemctl poweroff`/`reboot`), not yet present anywhere in this repo. Workspace 6 (PC) or the Util/Utilities workspace is the natural home per `CLAUDE.md`'s widget list — currently neither exists here. Small, self-contained, worth adding as part of T-016 or a new small ticket.
- `oldKodi/apps/enforce_vpn_killswitch.sh` + `oldKodi/apps/nordvpn-uk.sh` — real, tested killswitch-enforcement logic (poll `nordvpn status`, force-connect a random UK city, verify killswitch setting, retry loop with timeout) that **T-004's "auto-rotate on poor quality" gap** (see §2) doesn't have an equivalent for. Worth adapting into `vpn/nord-monitor.sh` rather than writing that logic from scratch.
- `oldKodi/kodi/backup_media_center.sh` + `restore_kodi_backup.sh` — real, working Kodi userdata + skinshortcuts backup/restore pipeline (handles the Arctic Horizon 2 skin-shortcuts-cache-hash wipe issue on restore). Nothing equivalent exists in this repo despite Kodi/Arctic Horizon 2 now being fully installed and configured here (`CONTEXT.md` §2A of the old version, now folded into this doc). Given how fiddly the Arctic Horizon 2 skin setup was to get working (see git log `2f2f8fc` and the skin-shortcuts XML fixes), **this is probably worth porting soon** — not urgent tonight, but flagging since nothing tracks it as a ticket. Consider proposing it as a new ticket rather than building it speculatively (rule 8 — don't add unspecced features without asking).

**Superseded, do not resurrect:**
- The entire Chrome-kiosk `dashboard/` web hub (`index.html`/`app.js`/`styles.css`, port-7788 `server.py`, the 4 UI themes) — replaced wholesale by Quickshell. Its `styles.css` theme definitions (Frutiger Aero, Amber HUD, CRT Cyber Matrix) may be worth a glance purely as *color/mood* reference for Phase 5 shader work, but the code itself is dead weight for this stack.
- `rii_volume_daemon.py` (`xinput` → `pactl` volume daemon) — superseded by native Hyprland `wpctl` keybinds (`hyprland/config/binds.lua`), already working, no Python daemon needed under Wayland.
- `detect_keys.py` — was a debugging utility for figuring out Rii i8 key codes under X11/`xinput`. Might still have *diagnostic value* if the unresolved "how does the user switch focus between workspace-5's 3 terminal panes without a modifier key eating into apps" question (still open per `CLAUDE.md`'s own Workspace 5 section) needs raw keycode investigation — but under Wayland/libinput the equivalent tool would be different (`wev`/`libinput debug-events`), not a direct port.
- `set_tv_display.sh` (xrandr-based 1080p/60Hz enforcer) — superseded by Hyprland's own `monitors.lua`, already handling the 4K/60Hz situation (see §1's display note) via native Hyprland monitor config, not xrandr.

---

## 6. Prioritized task list for tonight

Ordered by (a) risk-free-ness given rule 0.2/0.3, (b) actually unblocked (no missing account/hardware dependency), (c) value. Pick from the top; stop and leave notes rather than guessing past a genuine blocker (rule 8: don't invent).

1. **T-016 completion**: PipeWire audio-output switching (`wpctl status`/`wpctl set-default`) in `UtilWorkspace.qml`. Self-contained QML+shell work, no live-compositor risk beyond normal iteration. Consider folding in `poweroff.sh`/`reboot.sh` from tellybox per §5a if there's a sensible slot for them in the widget list.
2. **T-004 gap**: add the missing latency-threshold auto-rotate logic to `vpn/nord-monitor.sh`, adapting `tellybox/oldKodi/apps/enforce_vpn_killswitch.sh` + `nordvpn-uk.sh`'s retry/verify pattern. Pure scripting, testable without touching the live compositor (`bash -n`, dry-run against `nordvpn status` output).
3. **T-020a (new)**: prep the non-visual plumbing for the Media/Audio/Gaming/Terminal/Computer/Utilities reorder (config.json renames + workspace ID renumbering across `binds.lua`/`windowrules.lua`/`workspaces.lua`/`terminal-layout.sh`) as a branch, verified with `luac -p`/`quickshell -p -n` load tests, but **do not live-swap it into the symlinked config** without the user present — see §4.1.
4. **T-015 / T-017 real content**: DJ workspace 3rd tile decision is still open (flag it, don't invent an answer) but the 2-tile Mixxx/Nicotine+ grid can be verified end-to-end against T-015's acceptance criteria. Gaming workspace's Steam tile likely already routes correctly through the generic grid + windowrules.lua — verify against T-017's criteria rather than assuming.
5. **Dead stub cleanup**: delete or repurpose `MediaWorkspace.qml`/`DJWorkspace.qml`/`GamingWorkspace.qml` per §2, and correct `CLAUDE.md`'s file-tree section so it stops describing an unused structure.
6. **T-007 spot-check**: where you touch any app (Mixxx, Nicotine+, Steam, Kodi) tonight, capture its real `hyprctl clients` class and confirm it matches `windowrules.lua`'s regex — fix any mismatch found, but don't go hunting for this exhaustively as a standalone task (needs each app actually launched live, which is exactly the kind of "maybe someone's watching the TV" risk in rule 0.2 — do it opportunistically alongside other work, not as its own live-testing spree).
7. **Phase 5 (T-021+) prep-only**: given hyprpm is blocked (§4.3), the honest ceiling tonight is writing/reviewing shader files and hyprglass/hyprfx config that can't actually be loaded and tested — lower priority than the above, but fine as filler if everything above is done or blocked.

**Explicitly out of scope tonight** (need the user directly): NordVPN/Steam/Mubi/Channel4/Spotify/Soulseek account logins (PREFLIGHT.md), RAM verification (7.6GB vs spec'd 16GB), Caer font purchase, populating `inspo/reference/`, anything requiring `sudo`. (The Samsung TV display item was here too — **done 2026-08-14**, resolved by moving the cable to HDMI 1, see Display above.)
