# NUC TV Shell — Tickets

Open and partial tickets only. **Read `CLAUDE.md` first** (hard rules, file map)
and **`STATE.md` second** (where the project actually is right now).

- Completed tickets, with their verification notes: `docs/TICKETS-ARCHIVE.md`
- Deferred / separate-project work: `docs/BACKLOG.md`

## Ticket Management

Each ticket has a status marker. Update this file as you work:
- `[ ]` — not started
- `[~]` — in progress
- `[x]` — complete
- `[-]` — not doing (superseded or dropped — say what replaced it)
- `[U]` — built, awaiting UAT (the user's own acceptance test on the TV)
- `[!]` — blocked (note the reason)

**Git workflow**: branch per ticket (`git checkout -b t-053-pc-dock-mouse`),
commit when the acceptance criteria pass, merge to main.

⚠ **Ticket numbers have been reused** across informal renumbering passes. Always
resolve a `T-0XX` against a **title in this file**, never a bare number from an
older doc or from memory. See `STATE.md`'s "Ticket-number hazard".

### T-022 .. T-027 — done, see `docs/TICKETS-ARCHIVE.md`

Closed 2026-08-16. Three of them were already satisfied by work done under
other tickets and had simply never been marked; the summary and the reason each
one closed is in the archive:

| Ticket | Outcome |
|---|---|
| T-022 liquid bleed focus | **Shipped as `Mercury.qml` + `mercury.frag`**, not as the `FocusIndicator.qml`/`metaball.frag` the ticket named. |
| T-023 smoke dissolve | **Not doing.** Superseded by the liquid-glass language. |
| T-024 selector bar polish | Done, minus the VPN dot — **the user rejected the dot on sight**. |
| T-025 app windows liquid-glass in | Built and hardware-verified. |
| T-026 tile styling & icons | Done. Tile labels stay off — a design decision, not a gap. |
| T-027 background & ambient | Done — Option B, `animated_background.frag`. |


## Phase 6: System Hardening

### [ ] T-028: Boot-to-shell pipeline

> **2026-08-20, the user: *"28 not done yet."*** Confirmed still open in both
> UAT passes that day — the earlier verdict was "isn't there yet". Not started
> against, not partially accepted: treat the acceptance criteria below as all
> outstanding.

> **UAT: a real cold boot.** The greetd autologin change (below) is written out
> exactly and needs root, so it is the user's to apply. The shell half — landing
> on Media — is built and verified by restarting Quickshell (T-049), but the
> boot path itself differs and is unverified.

> ## ⚠ The autologin step below is written against the wrong mechanism
>
> Step 2 says "`getty@tty1` auto-logs in the user". **That is not how this box
> boots.** Checked 2026-08-16: there is no `getty@tty1.service.d` override at
> all, and the login prompt is **greetd**, which is `enabled` and running, with
> the session type reported by `loginctl` as `Service=greetd, Type=wayland`.
> Chasing a getty override would have found nothing to fix.
>
> **The user's requirement, 2026-08-16: "we don't want to login at boot — just
> straight to the media tile."** The shell half of that is done (T-049 lands on
> Media). This is the other half.
>
> **The change — needs root, so it is the user's to apply.** greetd's
> `initial_session` is exactly an autologin: it runs once at boot, and
> `default_session` (the greeter) still takes over on logout, so there is a way
> back in rather than a one-way door.
>
> `/etc/greetd/config.toml` currently reads:
>
> ```toml
> [terminal]
> vt = 1
>
> [default_session]
> command = "/usr/bin/noctalia-greeter-session"
> user = "greeter"
> ```
>
> Add an `initial_session` block, leaving the rest alone:
>
> ```toml
> [terminal]
> vt = 1
>
> [initial_session]
> command = "/usr/bin/start-hyprland"
> user = "camelandpigeon"
>
> [default_session]
> command = "/usr/bin/noctalia-greeter-session"
> user = "greeter"
> ```
>
> `/usr/bin/start-hyprland` is not a guess — it is the `Exec=` line in
> `/usr/share/wayland-sessions/hyprland.desktop` and it matches the live
> process tree (`start-hyprland` is Hyprland's parent, pid 910).
>
> ```bash
> sudoedit /etc/greetd/config.toml     # or: sudo nano /etc/greetd/config.toml
> sudo systemctl restart greetd        # ⚠ ends the current graphical session
> ```
>
> **Verify after the next boot**: no login prompt, and `loginctl` shows the
> session owned by `camelandpigeon` rather than `greeter`.
>
> Keep a way to recover before doing this — a bad `command` here means the box
> boots to nothing. `Ctrl+Alt+F2` for a TTY still works, and the config is
> plain text.

**Description**: Complete boot-to-TV-shell pipeline. Power on the NUC -> CachyOS boots -> auto-login -> Hyprland starts -> Quickshell starts -> VPN is connected -> TV shell is usable. No manual steps.

**What to do**:
- Verify the full chain:
  1. systemd boots, `nordvpnd.service` starts
  2. `getty@tty1` auto-logs in the user
  3. `.zprofile` launches Hyprland
  4. Hyprland `exec-once` starts Quickshell
  5. Quickshell renders the TV shell
  6. `nord-monitor.service` is running, VPN is connected
- Fix any gaps in the chain
- Measure boot time (power button to usable TV shell)
- Consider: add a splash/loading screen if boot takes > 15s to TV shell

**Acceptance criteria**:
- [ ] Cold boot (power off -> power on) reaches TV shell with zero manual interaction
- [ ] VPN is connected by the time the TV shell is visible
- [ ] `nordvpn status` shows "Connected" to UK
- [ ] Quickshell is responsive (can navigate with arrow keys)
- [ ] All 6 workspaces accessible
- [ ] Boot to usable shell in < 30s (stretch: < 15s)
- [ ] Tested with 3 consecutive reboots — all successful

**Tests**:
```bash
# Full reboot test (run 3 times):
sudo reboot

# After boot, immediately run:
echo "Boot test at $(date)"
nordvpn status | grep "Status"
pgrep quickshell && echo "Quickshell: running" || echo "Quickshell: NOT RUNNING"
hyprctl monitors | head -5
cat /tmp/vpn-status.json | python3 -c "import json,sys; d=json.load(sys.stdin); print(f'VPN: {d[\"connected\"]}, Server: {d[\"server\"]}')"

# Measure boot time:
systemd-analyze
systemd-analyze blame | head -10
# Identify slowest services
```

**Dependencies**: T-002, T-003, T-009

---

### [ ] T-029: Error handling & resilience

**Description**: Make the system resilient to crashes. If any component dies, it should auto-recover without manual intervention.

**What to do**:
- **Quickshell crash recovery**:
  - Add a Hyprland `exec` (not `exec-once`) with a restart wrapper, OR
  - Create a systemd user service for Quickshell with `Restart=always`
  - Test: `killall quickshell` -> should restart within 2-3s
- **Hyprland crash recovery**:
  - `.zprofile` should have a loop: if Hyprland exits, restart it (with a max retry count)
- **VPN monitor crash recovery**:
  - Already handled by systemd `Restart=always` in T-004
  - Verify NordVPN kill switch stays active independent of the monitor daemon
- **Hung app recovery**:
  - In Quickshell, if Escape is pressed in APP_RUNNING and the app doesn't die within 5s:
    - Send SIGKILL
    - Show a brief "Force closing..." message
  - Add a global panic key (e.g., `Super+Escape`) that:
    - Kills all non-shell apps
    - Returns to selector bar on workspace 1
    - Acts as a "home button" reset

**Acceptance criteria**:
- [ ] `killall quickshell` -> Quickshell restarts within 5s, UI reappears
- [ ] Kill switch stays active when VPN monitor is killed
- [ ] Hung app (simulate with `sleep infinity`) can be force-closed
- [ ] `Super+Escape` returns to a clean state from anywhere
- [ ] After crash recovery, navigation works normally (no stuck state)
- [ ] No crash loops (if Quickshell fails 5 times in 30s, stop retrying and log)

**Tests**:
```bash
# Quickshell recovery
killall quickshell
sleep 5
pgrep quickshell && echo "OK: recovered" || echo "FAIL: not running"
# Verify UI is functional after recovery

# VPN monitor recovery
sudo systemctl kill nord-monitor
sleep 10
systemctl is-active nord-monitor
# Should be "active"

# Kill switch independence
sudo systemctl stop nord-monitor
nordvpn disconnect
timeout 5 curl -s ifconfig.me && echo "FAIL: leaked" || echo "OK: kill switch held"
nordvpn connect uk

# Hung app test
sleep infinity &
HUNG_PID=$!
# Enter the tile that launched it (or simulate APP_RUNNING state)
# Press Escape
# Wait 5s
# App should be force-killed
kill -0 $HUNG_PID 2>/dev/null && echo "FAIL: still running" || echo "OK: killed"

# Panic key test
# Launch several apps across workspaces
# Press Super+Escape
# Should return to Media workspace selector with no apps running
hyprctl clients -j | jq 'length'
# Should be 0 (or only persistent items like terminals on ws5)
```

**Dependencies**: T-020

---

### [ ] T-030: Performance audit

**Description**: Profile the complete system and optimize for consistent 60fps on the Intel Iris Plus 640 at 1080p.

**What to do**:
- Measure frame times during:
  - Idle (TV shell visible, no interaction)
  - Tile navigation (rapid arrow key presses)
  - Workspace transitions (smoke dissolve)
  - App launch/close animations
  - Util workspace (sliders being adjusted)
- Profile GPU load: `intel_gpu_top` during each scenario
- Profile CPU load: `htop` during each scenario
- If any scenario drops below 60fps:
  - Reduce shader complexity (fewer blur taps, simpler noise)
  - Reduce animation duration
  - Pre-compute expensive textures
  - Disable ribbed glass distortion if too costly
- Memory leak check: run the shell for 24h, measure RSS over time
- Document final performance numbers

**Acceptance criteria**:
- [ ] All animations: consistent 60fps (no drops below 55fps)
- [ ] Idle GPU usage: < 10%
- [ ] Idle CPU usage: < 5%
- [ ] Peak GPU usage (during smoke transition): < 80%
- [ ] Memory (Quickshell RSS) after 1hr: < 200MB
- [ ] Memory (Quickshell RSS) after 24hr: < 250MB (no significant growth)
- [ ] No visible stutter or jank in any interaction

**Tests**:
```bash
# GPU profiling
intel_gpu_top -o gpu-idle.log &
sleep 60  # idle for 1 minute
kill %1
echo "Idle GPU:" && head -5 gpu-idle.log

intel_gpu_top -o gpu-nav.log &
# Navigate tiles rapidly for 30s
kill %1
echo "Nav GPU:" && head -5 gpu-nav.log

intel_gpu_top -o gpu-transition.log &
# Switch workspaces 20 times
kill %1
echo "Transition GPU:" && head -5 gpu-transition.log

# Memory leak test
RSS_START=$(ps -o rss= -p $(pgrep quickshell))
echo "RSS at start: ${RSS_START}KB"
# Wait 1 hour (or use a script)
sleep 3600
RSS_1HR=$(ps -o rss= -p $(pgrep quickshell))
echo "RSS after 1hr: ${RSS_1HR}KB"
GROWTH=$(( (RSS_1HR - RSS_START) ))
echo "Growth: ${GROWTH}KB"
[ "$GROWTH" -lt 51200 ] && echo "OK: < 50MB growth" || echo "WARN: significant growth"

# 24hr test
# Leave running overnight, check in the morning:
RSS_24HR=$(ps -o rss= -p $(pgrep quickshell))
echo "RSS after 24hr: ${RSS_24HR}KB"
```

**Dependencies**: T-025, T-027

---



## Phase 6: Util Menu

Raised by the user 2026-08-16: "the utils menu just doesn't really work that
well, and it isn't really hooked up that well, and the activate isn't that
good." Split into three so they can go in one at a time — **T-045 first**, it is
the one where things are actually broken. All three touch
`quickshell/workspaces/UtilWorkspace.qml` and `system/settings.sh`, so don't run
them in parallel sessions.

**What was verified on 2026-08-16, so it doesn't get re-investigated:** every
`settings.sh get <section>` returns correct live JSON — audio, network,
bluetooth, vpn, display, system, power and wallpaper all exercised from a
terminal, all exit 0 with sane data. **The reads are fine. The problems are in
the writes and in the QML.**

---

### [~] T-048: Network and Bluetooth as usable lists

> **REOPENED 2026-08-20 — the user's UAT: "48 let's come back to", and the
> bluetooth half drew fresh complaints in the same pass:**
>
> - *"selecting bluetooth devices is difficult and feedback isn't good. It
>   should be intuitive to use."*
>
> So the drill-down lists shipped under this ticket did not land. Before
> rebuilding anything, sit with the user or get specifics — "difficult" and
> "feedback isn't good" are two different faults (one is navigation, the other is
> the page not saying what it did) and the second overlaps T-047 heavily.
> **The Network half was not complained about** and may be fine; scope this to
> bluetooth unless the user says otherwise.
>
> The connection popup is split out as **T-057** — it is a separate surface.
>
> ⚠ Unchanged and still true: when testing Network, read `nav dump`'s
> `util.focusedRow` before pressing Enter. The Wi-Fi toggle is row 0 and this box
> has already dropped the user's own connection twice that way.


> **UAT.** Drill-down lists with per-item submenus are built and shipped
> (`6f6c0e9`), along with a separate scanning page and the Loading flash fix.
> Whether the result is actually usable from the sofa is the test.
>
> ⚠ When testing Network, read `nav dump`'s `util.focusedRow` before pressing
> Enter. The Wi-Fi on/off toggle is row 0 of that section and this box has
> already dropped the user's own connection twice that way.

**Description**: The user's call, 2026-08-16, asked which part of Wi-Fi and
Bluetooth was the problem: **"the list is unusable"** — networks and devices
dumped as flat identical rows, mixed in with the on/off toggle, no signal
strength, no icons, no separation of saved from new.

**What to do**:
- **Group the list.** Sections within the panel: the radio toggle on its own,
  then *Connected*, then *Saved*, then *Available*. Right now a connected
  network, a saved one and a stranger are three identical rows.
- **Signal as a graphic, not "97%".** Bars or an arc, readable across a room.
  `Blob.qml` and the existing marker vocabulary are the house style; do not
  introduce a new one.
- **Get the destructive toggle out of the firing line.** Wi-Fi off already
  takes a confirm (T-045), but it is still row 0 — the row a mis-aimed press
  lands on. Consider moving the radio toggle to the top action row (T-046) or
  to the end of the list.
- **Bluetooth needs the same treatment**, plus a real pairing flow: *Scan* is
  currently a row that blocks for 8s with one word of feedback.
- Same for the states: connecting, pairing, and failing all need to show.
  Half of this is T-047's feedback work — do them together if they collide.

**Not in scope**: an on-screen keyboard for Wi-Fi passwords. T-045 makes an
unjoinable network *say so* rather than silently failing; actually typing a
password is a bigger piece of work and is not what the user asked for here.

**Acceptance criteria**:
- [x] Connected / saved / available are visually distinct groups
- [x] Signal strength is a graphic, legible from the couch
- [x] The Wi-Fi radio toggle cannot be hit by a mis-aimed press — it moved to
      its own "Controls" group behind a drill-down, and still confirms
- [x] Selecting a device opens its actions instead of acting
- [x] Wi-Fi passwords can be typed (`OnScreenKeyboard.qml`)
- [x] Audio Output got the same treatment
- [ ] Bluetooth's scan shows progress and its result — it says
      "Scanning…  (up to 30s)" and cannot be killed by the poll any more, but
      there is no progress indication beyond the word. Finish with T-047.
- [ ] Reviewed at TV viewing distance by the user, not just in a screenshot

**Built 2026-08-16** (commit `6f6c0e9`) — the panel is a three-level page
stack (root / list / item), Left pops one level at any depth, headers are inert
and the cursor steps over them. Row and category slots became measured tables
because headers are shorter than rows and the old `i * (h + gap)` overflowed
the panel once a section had several groups.

**Still open here**: nothing pairs a NEW bluetooth device — scan finds them and
they appear under Paired, but `bluetoothctl pair` needs an agent for anything
that asks for a PIN. Out of scope until something actually needs it.

**Dependencies**: T-045. Overlaps T-047 — coordinate, they touch the same rows.
Spawned T-050 (WiiM Plus as an audio output).

---

### [U] T-047: Util menu — activation model and feedback

> **2026-08-20: the user could not give a verdict — *"47 I do not remember"*.**
> That is not a pass and not a fail; the ticket is abstract enough ("activation
> model and feedback") that it cannot be tested cold from the sofa. It needs a
> guided walkthrough — sit on the specific rows below (a toggle, a cycle, a
> one-shot action, the volume slider) and ask whether each one tells you what it
> will do and whether it did it. Do that before building anything more here.
>
> **UAT, and unblocked.** Its visual pass was deliberately held until hyprglass
> was live; it is now. Worth re-reading before starting — this was scoped when
> the complaint was "the activate isn't that good", and a good part of that was
> fixed under T-045. Try it first and see what is actually still wrong.

**Description**: The remaining half of the user's complaint — "the activate
isn't that good". Nothing here is broken, it is that the page never tells you
what a row will do or whether it did it.

**What to do**:
- **Right means two different things.** In the category column it steps into the
  controls; in the controls it *activates the row* — except on the volume row,
  where it nudges the volume. Same key, three behaviours, no indication which.
  Settle on: Right/Enter = activate, Left = back, and give slider-type rows a
  visible ◀ ▶ affordance so it is obvious they are the exception.
- **Rows do not say what type they are.** A toggle, a cycle, a one-shot action
  and an inert read-only row all render identically. Give each a marker in the
  existing vocabulary (the `Blob` markers the category column already uses).
- **No feedback that an action fired.** `busy` is set but only ever surfaces on
  the bluetooth scan row. Every action should show in-flight state, and settle
  into its new value or an error — several actions currently look identical
  whether they worked or failed silently.
- **Entering the page lands wherever you left off**, including deep in the
  controls column — screenshotted 2026-08-16 arriving on System ▸ Reload shell
  with the category mercury dimmed. Reset to the category column on entry, or at
  minimum always land in column 0.
- **Layout**: the controls panel is very wide with values pinned to the far
  right edge — nearly 1500px of empty space between a label and its value at
  1440p. Tighten the panel to the content, or move values in.
- `SoundManager` has focus/activate sounds the grid uses; the util page is
  silent. Hook them up.

**Acceptance criteria**:
- [ ] One consistent activate key across the whole page; the volume exception is
      visually obvious
- [ ] Every row type is distinguishable at a glance from the couch
- [ ] Every action shows in-flight and settled state
- [ ] Entering the util workspace always lands in a predictable place
- [ ] Label and value are readable as a pair, not as two separate columns
- [ ] Navigation sounds match the rest of the shell
- [ ] Screenshot before/after at 1440p, reviewed at TV viewing distance

**Dependencies**: T-045, T-046

---


## Phase 7: Couch findings, 2026-08-20

Raised by the user in one pass after a week of real use, and ordered roughly by
how much they get in the way. Everything here is a from-the-sofa report; the
diagnosis under each is a **lead** unless it says "verified" or "confirmed".

---

### [ ] T-054: Apps launched from the PC workspace sometimes open elsewhere

"Sometimes opening apps from the pc tab opens them in other spaces."

> ⚠ **The lead below is partly stale as of T-064 (2026-08-20).** It was written
> when three terminal panes lived on ws5, and ws5 no longer exists — the one
> terminal is now ws6. The *mechanism* (the grab drops, the compositor must hand
> focus to some real window, a window mapping during that blip lands wherever
> the compositor currently is) is unchanged, but **which** workspace it wanders
> to has changed. Re-observe the blip before fixing it; do not port the old
> workspace number into a rule.

**Lead, and a strong one.** `STATE.md`'s launch-flash investigation found that
`launching` drops the keyboard grab before the app starts, Hyprland must then
hand focus to some real window, and the only ones alive are the terminals — so
**the compositor genuinely wandered to workspace 5 during a launch**. That was
fixed for the *display* (`syncWorkspace()` ignores workspace events while
`launching` or `revealingWindow` is set) but the compositor still blips. A window
mapping during the blip with no rule pinning it lands wherever the compositor
currently is. "Sometimes" fits — it only reproduces when a window already exists
on another workspace.

**What to do**:
- Get the app list from the user. If it is only apps launched through the PC
  workspace's own launcher (`system/app-launcher.sh` / rofi) rather than through
  tiles, that is a different code path — and that script hardcodes the PC
  workspace number.
- Prefer a **window rule** pinning the app over a timing fix
  (`hyprland/config/windowrules.lua`). ⚠ An unknown window-rule key fails
  **silently** on this build (CLAUDE.md rule 7), and `STATE.md` already flags the
  existing rules as "derived from docs, not captured from live `hyprctl
  clients`" — so capture the real class rather than deriving the regex.
- Or spawn with an explicit `[workspace N silent]` prefix, which
  `terminal-layout.sh` already does via `spawn_silent`.

**Acceptance**: launch each PC-workspace app ten times with windows already open
elsewhere; every one lands on the PC workspace.

---

### [ ] T-055: The bar doesn't take control back after rofi exits — **CRITICAL**

> ## REOPENED 2026-08-20 — the user's UAT: *"55 still an issue. Critical bug."*
>
> **The T-053 side-effect theory is DISPROVEN.** Moving the grab from
> `barWindow` to `taskbarWindow` (`f9b5441`) did not fix it on the real remote,
> however well it measured on the virtual keyboard. That measurement is exactly
> the failure mode the warnings below describe: a virtual keypress on the
> libinput path is still not the physical Rii, and passing there proved nothing.
>
> **Deferred by the user's own call** — "let's come back to it" — so it is not
> in progress. But it is the highest-severity open item on the board: it strands
> the user in a dead shell needing a mouse, on a box whose whole premise is that
> there is no mouse on the sofa. Start here when work resumes.
>
> **Where to pick it up**: the grab-owner change is ruled out, so the next
> suspects are (a) nothing re-asserts the grab on rofi's *exit* at all — the
> handover is still click-driven, and `f9b5441` only changed which surface holds
> it, or (b) rofi's exit leaves the seat's keyboard focus on a dead surface.
> Instrument the exit path before changing anything, and settle it with
> `RII-KEY-DETECTED` from a real keypress or hand it to the user to press.


"needing to click on waybar to control it again after exiting rofi."

("waybar" here means the **selector bar** — there is no Waybar on this box. The
name survives from the user's own 2026-08-15 note, quoted in `shell.qml:328`.)

**This is a keyboard-grab handover bug — the project's classic trap.** Quickshell
holds an exclusive grab in SELECTOR/GRID state and releases it in `app_running`.
rofi takes the keyboard while up; when it exits, nothing tells the shell to take
the grab back, so arrows go nowhere until a click re-focuses the surface.

**What to do**:
- Find where rofi is launched (`system/app-launcher.sh`; `NavigationController`
  also guards a `pkill -x rofi` to the PC workspace) and re-assert the grab on
  its exit rather than on a click.
- ⚠ **`hyprctl activewindow` is not a grab probe.** It reports the last-focused
  *window*, which is orthogonal to whether a layer surface holds the keyboard.
  It has already produced two wrong conclusions on this project.
- ⚠ **Verify with the physical remote, not with `nav key` IPC.** The IPC bypasses
  the Wayland grab entirely and will pass while the remote does nothing. The only
  proof is `RII-KEY-DETECTED` in the qslog. If it can't be settled from the
  session, hand it to the user to press a key — don't claim it works.

**Acceptance**: open rofi, escape out, and drive the bar with the physical remote
with no click in between, confirmed by `RII-KEY-DETECTED`.

---

### [ ] T-060: Polish pass — the PC workspace and the util menu

"Overall polish is lacking a little especially in the PC space and also in the
utils menu."

Deliberately vague, and left that way — this is the user's overall impression,
not a defect list.

**Do not start it until its blockers are done.** Those fix real faults on both
of these surfaces, and a good part of "lacks polish" is usually frustration with
things that don't work. Re-ask afterwards and see what is left.

**Blocker status, 2026-08-20**: T-053 and T-057 are **closed**, so what remains
is **T-048** (bluetooth, reopened) and now **T-066** — if every app on the PC
workspace is rendering too small to read from the couch, that is most of "polish
is lacking" on its own, and no amount of styling fixes it.

When it does start, the two surfaces to measure against are the selector bar and
the content grid — finished, and the user likes them. `docs/DESIGN.md` holds the
palette and animation spec, `docs/GLASS.md` the material.

⚠ **Two additions to finished surfaces were built and rejected on sight** — the
VPN dot on the bar (T-024) and the util action row (T-046). Both worked. On this
project, adding an element to a surface the user considers done has a poor track
record. Ask before adding; polishing what is there is the safer read of this
request.

**Dependencies**: T-053, T-048, T-057.

---

### [U] T-065: Disconnect idle controllers

> **BUILT 2026-08-20.** `system/controller-idle.py`, started from
> `autostart.lua`. The three behaviours were verified end to end against a
> VIRTUAL gamepad created over `/dev/uinput` with the threshold cut to 2s —
> real events, real fds, real `select()`, only `disconnect()` and the
> gaming-app check stubbed. Waiting out 22 minutes per assertion was never
> going to happen, and the virtual pad exercises the same code path: the kernel
> gives it `H: Handlers=event13 js0`, which is exactly what the parser keys on.
>
> ⚠ **Not yet run against the real controller.** The user's DualShock sleeps
> after a disconnect and needs its PS button pressed to come back, so the
> MAC-from-`U: Uniq=` mapping is the one step still unproven on hardware — it
> is verified only against a doctored copy of a real `/proc/bus/input/devices`
> block. Check `controller-idle: watching <name> (<MAC>)` appears in the log
> once a pad is connected; if it does, that mapping is good.
>
> Note on retries: if `bluetoothctl disconnect` reports success but the pad
> stays connected, the daemon re-watches it and tries again one full idle
> window later. That is deliberate, not a loop.

User, 2026-08-20: *"also lets auto disconnect controllers if gaming apps are not
open and no inputs for 22 minutes"*

A DualShock left connected sits there draining its battery, and this box has two
paired. Disconnect them when nothing is using them.

**Both conditions must hold**, per the request:
1. No gaming app has a window open, and
2. no controller input for 22 minutes.

**Why this cannot be done from QML, or from the compositor's idle timer.**
`libinput` does not handle joysticks, so a gamepad is not a seat input device
and the compositor never sees it. `hyprctl devices` on this box lists the Rii
keyboard and the ACPI buttons and **nothing else, even with a controller
connected**. So `ext-idle-notify-v1` — the obvious tool, and one Quickshell
exposes — would report the seat as idle through an entire gaming session and
disconnect the controller out from under the player. The only real source of
"has this pad been touched" is the pad's own `/dev/input/eventN`.

**No sudo needed**, which is worth stating because it looks like it should be:
`/usr/lib/udev/rules.d/70-uaccess.rules` carries
`SUBSYSTEM=="input", ENV{ID_INPUT_JOYSTICK}=="?*", TAG+="uaccess"`, so logind
puts a POSIX ACL on the joystick's device node for the active session user. The
user is NOT in the `input` group and cannot read `/dev/input/event*` in general
— but they can read a *connected controller's* node specifically. This is the
same mechanism that lets Steam read a gamepad without privileges.

**Shape**: `system/controller-idle.py`, a long-running daemon started from
`autostart.lua` next to `nord-monitor.sh`. It maps MAC → `eventN` out of
`/proc/bus/input/devices` (Bluetooth devices put their MAC in `U: Uniq=`), holds
the fds open, and `select()`s on them. Any event is activity. It never issues
`EVIOCGRAB` — grabbing would take the pad away from the game.

**Fail safe, not fail quiet**: if a controller is connected but its node cannot
be read, the daemon logs and leaves that device alone rather than disconnecting
something it cannot observe.

**Acceptance criteria**:
- [x] A connected, untouched controller disconnects after 22 minutes with no
      gaming app open — proven at a 2s threshold on a virtual pad
- [x] It does NOT disconnect while a gaming app has a window open, however long
      the pad is untouched
- [x] Pressing a button resets the clock — verified against a shortened timeout,
      not by waiting 22 minutes
- [x] Closing a game starts a fresh 22 minutes rather than disconnecting at once
- [x] The daemon survives a controller connecting and disconnecting repeatedly
      without leaking fds — the pad was destroyed underneath it mid-run and it
      closed the node and reported it rather than dying
- [ ] Run against the REAL controller (needs a PS-button press)
- [ ] Reviewed by the user

**Dependencies**: none. Related to T-057 only in that both touch bluetooth.

---

### [U] T-066: Everything that isn't the shell renders too small on the TV

> ## The user's verdict, 2026-08-20: *"Dolphin emu and Dolphin files are fine.
> ## GeForce and Chrome need scaling up more."*
>
> **The global fix landed.** 1080p was enough for the system apps and for both
> Dolphins, which is the majority of what was reported. The two that still need
> more are **not** a failure of the mode change — they are the two that draw
> their own UI rather than taking the toolkit's, and they are **T-067**, which
> is now built and waiting on the same remote.
>
> Left at `[U]` rather than closed for ONE unverified consequence, below.
>
> ### ⚠ The kiosk launchers were already scaled for a screen that no longer exists
>
> `launch-youtube.sh`, `launch-mubi.sh` and `launch-channel4.sh` all pass
> **`--force-device-scale-factor=2`**, and `launch-youtube.sh`'s comment says
> why in as many words: *"The leanback UI targets a 1920x1080 TV; rendered 1:1
> on a 3840x2160 screen every element is half the intended physical size."*
> That reasoning was written for **4K**. The box left 4K on 2026-08-14 and left
> 1440p today, so those three now lay out at **960x540 logical** where the flag
> was chosen to produce 1920x1080.
>
> Nobody has looked at them since the mode change, and the user did not name
> them in either report. **Check YouTube, Mubi and Channel 4 before closing
> this.** If they are now too big, the fix is one number in each file — but do
> not pre-emptively change it, because a leanback UI at 960x540 may well be
> exactly right on a 43" panel at 2.5m, and that is the user's eye to judge.

> ## Step 1 is LIVE and committed — 2026-08-20: the display now runs 1920x1080
>
> `hyprland/config/monitors.lua` is on `1920x1080@60` instead of `2560x1440`.
> Every foreign app is 1.33x bigger, and the Iris Plus 640 is pushing 2.07M
> pixels/frame instead of 3.69M — another 44% off, 4x lighter than native 4K.
>
> **Verified on hardware, not just edited**: the mode is committed
> (`hyprctl monitors` reads 1920x1080@60.00000), `hyprctl configerrors` is
> clean, the config survives a `hyprctl reload`, Quickshell stayed up, and all
> six layer surfaces remapped at the new size.
>
> **The shell rescaled itself** — which until now was only a claim in
> `monitors.lua`'s comments and had never been tested at a non-default mode.
> The bar's reserved strip moved 244px -> 173px in the same beat, holding its
> physical size on the TV. ⚠ Immediately after a reload the reserved zone reads
> `0 0 0 0` for a moment while the compositor re-arranges layers; it settles
> back. Don't chase that.
>
> **⚠ `hyprctl keyword monitor` does not work on this box.** It answers
> *"keyword can't work with non-legacy parsers. Use eval."* — the config is
> native Lua. The live-change incantation is
> `hyprctl eval 'hl.monitor({ output = "DP-1", mode = "...", position = "auto",
> scale = "auto" })'`. This is the second time this project has been bitten by
> assuming Hyprlang syntax on a Lua config.
>
> **Still open — this is why the ticket is `[~]` and not `[x]`:**
> 1. **The user has not judged it yet.** 1.33x may not be enough for "wayyy too
>    small". Only their eyes close this.
> 2. If it is not enough, the next lever is a compositor **`scale`** (1.25 gives
>    a 1536x864 logical space) — with the XWayland-blur caveat below. Do NOT
>    reach for toolkit env vars first.
> 3. **T-067 is untouched.** The Flatpak'd GeForce NOW may not follow the mode
>    change the way a native client does.

> **Raised by the user 2026-08-20**, in the same pass that closed T-064/57/58:
> *"GeForce NOW, all system apps incl. Chrome, and Dolphin are all wayyy too
> small."*

**Description**: This is a 10-foot UI, and every foreign app on the box is
drawing a 2-foot one. The shell itself is not affected and that is the clue to
the cause, not a coincidence: per `hyprland/config/monitors.lua`, the Quickshell
interface derives its sizes from a fraction of screen height against a 2160px
reference, so it keeps its physical size on the TV at any mode. Nothing else on
the box does — Chrome, GTK/Qt apps, Dolphin and the GeForce NOW client all
render at 1:1 logical pixels.

**Measured on the box, 2026-08-20** (not derived from docs):

- `hyprctl monitors`: **DP-1 at 2560x1440@59.95, `scale: 1`**, EDID physical
  size 950x540mm — a 43" panel, viewed from roughly 2.5m.
- **There is no scaling environment anywhere in the Hyprland config.** No
  `GDK_SCALE`, no `QT_SCALE_FACTOR`, no `--force-device-scale-factor`, in any of
  `hyprland/config/*.lua` or the launchers. Nothing has ever been set.

So at 1440p with scale 1 a 16px UI font is ~16 physical px on a 43" panel at
2.5m. It is not a per-app bug; it is one missing global decision.

**What to do** — cheapest experiment first, and it is already written down:

1. **Drop the mode to 1920x1080.** `monitors.lua`'s own comment flags this as a
   one-line experiment worth running: everything grows 1.33x, 1080p→2160p is
   clean integer scaling where 1440p is not (so it may look *sharper*), and it
   costs the Iris Plus 640 2.25x fewer pixels per frame. If this alone is
   enough, the ticket is one line and the GPU wins too.
2. If it isn't enough, **set a compositor scale** (`scale = 1.25` / `1.5` in the
   same `hl.monitor` call). Wayland-native clients re-render crisp at the new
   scale; this is the correct fix rather than a toolkit hack.
   ⚠ **Fractional scale blurs XWayland clients** unless `xwayland:force_zero_scaling`
   is set — and Steam, the emulators and possibly the GFN client are the likely
   XWayland tenants. Check `hyprctl clients` for `xwayland: 1` per app before
   assuming, and re-check each one after the change.
3. **Toolkit env vars are the fallback, not the plan** — they only reach GTK/Qt
   and they miss Chromium and anything Flatpak'd. If they are needed, note that
   this box runs **native Lua Hyprland config (0.56.2), not Hyprlang**, so the
   env API must be checked against the live build — and per CLAUDE.md rule 7, an
   unknown key fails **silently** here, so verify with `hyprctl getoption` /
   the app's own reported scale rather than assuming it took.

⚠ **Check the shell after any of these.** The claim that Quickshell rescales
automatically is a comment in `monitors.lua`, not something anyone has tested at
a non-default mode or a non-1 scale. If the bar or the tiles change physical
size, that is a regression this ticket caused.

**Acceptance**: from the couch at the normal viewing distance, the user can read
Chrome's UI and a file listing without leaning in — the user's eye is the test,
not a px measurement. The shell's own bar and tiles are unchanged in physical
size. No app that worked before is now blurry.

**Dependencies**: none. **Spawns T-067** for whatever the global fix cannot
reach. Related to T-060 (polish) — do this first, since "too small" is most of
what makes a page look unpolished.

---

### [U] T-067: Per-app scaling for the apps a global scale can't reach

> ## BUILT 2026-08-20 — needs your remote
>
> T-066 went first, as this ticket said it should, and it settled the question:
> the user's verdict was *"Dolphin emu and Dolphin files are fine, GeForce and
> Chrome need scaling up more"*. So **Dolphin is dropped from this ticket
> entirely** — the ambiguity about which of the two programs was meant is moot,
> because both are fine at 1080p. What shipped is the other two:
>
> - **Chrome** — `system/chrome-flags.conf`, symlinked to
>   `~/.config/chrome-flags.conf`, carrying `--force-device-scale-factor=1.5`.
>   It is a config file rather than a launcher because **nothing in this repo
>   launches Chrome**: it comes off rofi's drun list, which runs the system
>   .desktop entry, which execs `/usr/bin/google-chrome-stable` — a wrapper
>   script that greps exactly this file and splices the result into the real
>   binary's argv. **Verified**: the wrapper reads the symlink and the flag
>   comes back out of it.
> - **GeForce NOW** — `--force-device-scale-factor=1.5` appended to the
>   `flatpak run` line in `apps/launch-geforcenow.sh`. The client is **CEF**
>   (there is a `cef/` tree in the flatpak), so Chromium switches are the right
>   family, and args after the app id go to the app rather than to flatpak.
>
> **What has NOT been proven, and is the actual test**: whether NVIDIA's host
> forwards that switch to CEF instead of filtering its argv, and whether 1.5 is
> enough for either app. **Launch both from their tiles** — GeForce NOW in
> particular must go through the tile, because that is the only path that runs
> the VPN exception around it.
>
> **The knob is one number in each file**, and they are cross-referenced to each
> other. 1.5 -> 1.75 -> 2. Say which way and it is a one-line change.

**Description**: Three of the apps the user named are sandboxed or draw their
own UI, so a compositor scale or a toolkit env var may not reach them. Each
needs its own mechanism, and each launcher in `apps/` is where it goes.

**Per app**:

- **GeForce NOW** — it is **not Chrome any more**; `apps/launch-geforcenow.sh`
  runs the Flatpak `com.nvidia.geforcenow`. A Flatpak does not inherit the
  session's environment, so scaling env has to be passed explicitly with
  `flatpak run --env=…`. **The precedent is already in that file** — it passes
  `--env=LD_PRELOAD=/usr/lib/libgamemodeauto.so` the same way.
- **Chrome / Chromium tiles** — `--force-device-scale-factor=N` on the command
  line. `apps/launch-channel4.sh` already shows the `--app=` + `--user-data-dir`
  launcher shape these follow, so the flag goes in the same place for each.
- **Dolphin** — ⚠ **resolve which Dolphin the user means before building.** Both
  are installed: KDE's *file manager* (`dolphin`) and the *GC/Wii emulator*
  (`dolphin-emu`). The tile in `config.json` launches the **emulator** via
  `apps/launch-dolphin.sh`, but the user listed it among "system apps", which
  points at the file manager. The emulator takes `-C` settings keys (the
  launcher already uses `-C Dolphin.Display.Fullscreen=True`, itself marked
  UNVERIFIED there); the file manager is a plain Qt app and takes
  `QT_SCALE_FACTOR`.

**Acceptance**: each named app is readable from the couch, launched from its own
tile — not from a terminal, since the launcher is the thing being changed.
Nothing here regresses fullscreen behaviour or GameMode.

**Dependencies**: T-066.

---

### [ ] T-068: The PC dock eats clicks across the whole bottom strip

> **Raised by the user 2026-08-20**: *"I can't click on apps where the UI is
> same height as app dock. Looks like app dock owns full width or smth."*

**The user's guess is exactly right, and it is visible in the source.**
`shell.qml`'s `taskbarWindow` is anchored `bottom + left + right` — full screen
width — and its height is the whole dock strip (~187px). Its input region is:

```qml
Region {
    id: taskbarInputRegion
    width:  nav.isPCWorkspace ? taskbarWindow.width  : 0
    height: nav.isPCWorkspace ? taskbarWindow.height : 0
}
```

So on the PC workspace the surface claims pointer input across **the entire
width of the screen and the entire height of the strip**, while the thing the
user can actually click is much smaller: `PCTaskbar.qml`'s dock plate is
`horizontalCenter`-anchored with `width: Math.min(parent.width - s(120),
contentRow.implicitWidth + s(80))` and sits inside `s(40)` margins. Everything
to the left and right of that plate — and the bands above and below it — is
transparent, hit-testable, and belongs to the shell. Any app UI that happens to
sit in that strip is unreachable.

**What to do**:
- **Size the region to the dock's painted bounds, not the surface's.** Bind the
  Region's `x`/`y`/`width`/`height` to the dock plate's geometry mapped into the
  window, so the click target is the plate and nothing else.
- **Empty the region while an app is running**, not just while off the PC
  workspace. `PCTaskbar` is already `visible: nav.isPCWorkspace`, but the region
  only tests the workspace — so with an app up on the PC workspace the strip
  still swallows input for a dock that may not be the thing the user is aiming
  at. Decide deliberately whether the dock should stay clickable over a running
  app; if yes, the region should still be plate-sized.
- ⚠ **Keep ONE Region for the surface's lifetime and resize it — never assign
  `mask: null`.** This is T-053's hard-won finding, documented in place at
  `shell.qml`: Quickshell applies an input region at creation and when a Region
  is assigned, but assigning `null` later does **not** clear a region already
  applied. That bug cost the dock every pointer event it should have had.
- ⚠ **Check the keyboard grab separately.** `taskbarWindow` holds the shell's
  exclusive grab (T-053), and on Hyprland 0.56.2 an exclusive layer surface
  captures **pointer** input as well as keyboard. In `app_running` the grab is
  released (`keyboardFocus: None`), so the input region is the live suspect for
  the user's report — but confirm which of the two is eating the click before
  changing either, and do not "fix" the grab: one surface owns it, always.

**Acceptance**: with an app open on the PC workspace whose own UI reaches into
the bottom strip, every part of that UI outside the dock plate is clickable, and
the dock's pills / minimise / close still work where the plate actually is.

**Dependencies**: none, but read T-053 in `docs/TICKETS-ARCHIVE.md` first — it is
the same surface and the same class of bug.

---

### [~] T-069: The Terminal and Util pages take ~200ms longer to settle than the budget allows

> ## 2026-08-21: the user re-felt it at 1080p — *"terminal feels a touch delayed"*
>
> **Util is no longer reported as slow.** T-066's mode change took 44% off the
> GPU's pixel load and that appears to have been most of it, which is exactly
> why the constants were not tuned first. The 14-index stagger cap below is
> still a real mismatch, but it is no longer something the user can feel — leave
> it unless it comes back.
>
> ### ⚠ Correction: the terminal's delay is NOT `WindowReveal`
>
> The first write-up of this ticket blamed `windowRevealEndTimer` (~426ms).
> **That is wrong** — `NavigationController.beginWindowReveal()` returns early
> for terminal workspaces ("the terminal workspaces run their own reveal off the
> page transition"), so that timer never runs for them. Anyone reading the
> original diagnosis would have gone to the wrong file.
>
> ### What it actually is: a hard stall with nothing on screen moving
>
> `TerminalWorkspace` refuses to guess pane geometry — deliberately, and it is
> right to, because guessing is what caused T-052 three times over. Its
> `paneRects` stays **empty** until the live rects arrive, and an empty rect list
> means the backdrop cover stays fully closed. So arrival looks like this:
>
> | | ms |
> |---|---|
> | page transition, out phase | 194 |
> | `paneGeomSettleTimer` — waits for the new exclusive zone to apply | 60 |
> | `window-manager.sh list` shell-out | **55** |
> | droplets finally start, `revealIn` | 280 |
>
> The 115ms in the middle is not a slow animation, it is **nothing happening**,
> which reads far worse than a longer curve. That is "a touch delayed".
>
> ### Fixed: the shell-out is now 15ms instead of 55ms
>
> Measured: `hyprctl clients -j` itself was only **6ms** of that 55. The rest was
> **python3 starting up**. `window-manager.sh`'s `list` action is now jq, and the
> stall is 75ms instead of 115ms. The same call is on the app-window reveal
> (T-025) and the PC dock's refresh, so all three got it.
>
> Both implementations were diffed field-for-field first — against the live
> compositor and against synthetic input covering an address with no `0x`, an
> empty title falling back to class, an empty title AND class falling back to
> "App", a floating window, a parked window, a window on another workspace, and
> two windows sharing an x so the sort tiebreaks on y. Identical in every case.
>
> ### What is left, and why it was not done
>
> - **The 60ms `paneGeomSettleTimer`** is the rest of the stall. It exists so the
>   rects are not read before the compositor applies the terminal page's
>   exclusive zone — read too early and it returns the panes at their released,
>   full-screen size. 60ms is ~3.6 frames; two frames may be enough. **Not
>   changed without being able to watch the screen** — this is T-052's exact
>   region.
> - **Caching the last known-good rects** would remove the stall entirely on
>   every visit after the first. It is the obvious fix and it is deliberately NOT
>   taken: it means revealing against geometry that was true a minute ago, and
>   "do not lead with a guess" is the invariant that closed T-052. If the
>   remaining 75ms still reads as delayed, this is the next lever and it is the
>   user's call to accept the risk.
>

> **Raised by the user 2026-08-20**: *"check animation on terminal and utils,
> it's kinda slow."* Checked — **they are right, and it is measurable in the
> source rather than a matter of taste.** These two pages are precisely the two
> that start a SECOND stagger queue after the shared page transition has already
> spent its budget.

**The shared transition, from `NavigationController.qml`'s `pageTransition`:**

| phase | sum | ms |
|---|---|---|
| out | `revealOut 130 + 4 x revealOutStagger 16` | 194 |
| in | `revealIn 280 + 4 x revealStagger 26` | 384 |
| | **total** | **578** |

`Theme.qml` sets its own budget in a comment right above these constants: *"Budget
the whole cycle under ~650ms so a fast scroll still completes between presses"*,
because a held arrow fires a workspace change every ~150ms. 578ms fits. **The two
pages the user named do not.**

**Util — 812ms from the keypress, 162ms over budget.** `UtilWorkspace.qml`'s
category cards each get `index: catCard.index`, the element's REAL index, with no
cap. The category list is **14 entries** (`UtilWorkspace.qml:75`), so the last
card starts at `13 x 26 = 338ms` and finishes at `338 + 280 = 618ms` after the
page swap — while the shared transition sized its in-phase for **4** slots, not
14. Add the 194ms out phase and the page is still assembling 812ms after the
press. **`NavigationController` caps its stagger queue at `revealSlots: 4` for
exactly this reason and the util column does not honour it.**

**Terminal — ~620ms, and it is a second animation, not a longer one.** After the
swap, `WindowReveal`'s droplet runs on `windowRevealEndTimer.interval =
revealIn + revealStagger x n + 120` = **426ms** for one window, plus
`paneGeomSettleTimer` at 60ms. That queue starts at the swap point, so it is
still running after the shared in-phase has finished.

**What to do**:
- **Cap the util column's stagger index** the way the page transition already
  does — `Math.min(index, Theme.revealSlots)`, or compress the stagger once the
  queue is longer than the budget. The tail of a 14-item column is barely moving
  by the time it lands anyway, which is the same argument `revealSlots` is built
  on.
- **Do not simply shorten `revealIn`/`revealStagger` globally.** They are shared
  by the bar, the tiles and every other page, all of which are inside budget.
  The fault is one page ignoring the cap, not the constants being wrong.
- ⚠ **Re-feel it at 1080p FIRST.** T-066 changed the display mode the same day
  and took 44% off the GPU's pixel load. "Slow" on an Iris Plus 640 is very
  often dropped frames rather than long durations, and if that was the cause
  these numbers do not need touching at all. Ask the user before tuning.

**Acceptance**: arriving at Util and at Terminal feels as immediate as arriving
at Media, and holding an arrow key across all six workspaces still completes a
transition between presses rather than restarting it.

**Dependencies**: none. Read `docs/GLASS.md` and the comment block above
`Theme.revealStagger` before changing any of these numbers.
