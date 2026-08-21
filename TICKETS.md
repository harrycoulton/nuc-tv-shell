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

### [~] T-054: Apps launched from the PC workspace sometimes open elsewhere

> **2026-08-21 — one real cause found and fixed, under the T-055 branch.**
> `beginAppLaunch()` dispatched `hl.dsp.focus({workspace = 6})` — a literal from
> the order in which **6 meant PC**. After two reorders it means Terminal, so
> opening the launcher genuinely moved the compositor onto the terminal
> workspace and focused the kitty there. Observed in the compositor's own event
> stream: `Workspace 6 activated on "DP-1"` then
> `activewindow>>kitty,nuc-terminal`. The only reason this was not a constant
> failure is that `app-launcher.sh` dispatches back to the PC workspace before
> exec'ing rofi — a compensating dispatch racing the wrong one, which is a very
> good fit for "**sometimes**".
>
> Two more stale literals went with it: the `openwindow` handler retired rofi on
> `wsName === "6"` (so on the PC workspace it never retired it at all), and the
> `pendingAppLaunch` match still named `"5"`/`"6"` from the old order. All three
> now ask `workspaceIdForKey("pc")`.
>
> **Left open deliberately.** Four consecutive launches through the dock landed
> on ws5 with a window open on another workspace, but the ticket's acceptance is
> ten launches of *each* PC-workspace app, and the app list is still the user's
> to give. Re-ask before closing.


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

### [U] T-055: The bar doesn't take control back after rofi exits — **CRITICAL**

> ## STILL FAILING after the first fix — second cause found 2026-08-21
>
> The user, on the real remote: *"55 not complete, issue still persists."* The
> first fix below is real and verified, and it was not the whole bug.
>
> **Second cause: `state = "selector"` re-asserts nothing when the state is
> already `"selector"`.** `WlrLayershell.keyboardFocus` is a BINDING, and
> Quickshell sends the layer surface's keyboard-interactivity request when that
> binding's VALUE changes. A shell already in `selector` is already `Exclusive`,
> so nothing re-evaluates and nothing is sent. rofi took the keyboard; Hyprland
> has no reason to give it back to a surface that never asked.
>
> That is what "nothing re-asserts the grab" has literally meant all along — and
> it is why the first fix worked on the paths that happened to pass through
> `app_running` (where the state genuinely changes) and did nothing whatever on
> the paths that did not.
>
> **The path it could never reach**: `Super + D` in `binds.lua` execs
> `system/app-launcher.sh` **directly**. `launchAppLauncher()` never runs,
> `appLauncherProcess` never runs, and its `onExited` — where the entire first
> fix lived — never fires. If that is how the user opens the launcher, the first
> fix was inert for them.
>
> **Now fixed at the compositor's own signal.** `closelayer>>rofi` arrives from
> Hyprland regardless of who started rofi, so it covers all three entry points
> (dock button, Down, Super+D). It calls `regrabKeyboard()`, which forces the
> binding to change value — `None` for one tick, then back to `Exclusive` — so a
> real request goes out. It is a no-op in `app_running`, where an app legitimately
> owns the keyboard.
>
> **Verified through libinput on all three paths**, with a *sequence-numbered*
> log line (`regrab #N`) because the qslog dedupes identical lines and a bare
> message would be invisible from the second occurrence on:
>
> | path | result |
> |---|---|
> | `app-launcher.sh` direct (= Super+D) -> Esc -> Left | `regrab #1`, `RII-KEY-DETECTED`, ws changed |
> | dock button -> Esc -> Left | `regrab #2/#3`, ws 5 -> 4 |
> | dock button -> Enter (launch) | Chrome opens on ws5, survives, no bounce |
>
> **The user's paths, asked and answered 2026-08-21**: *Down on the PC
> workspace* and *clicking + LAUNCH APP*. **Not Super+D** — so the entry-point
> gap above is real but is NOT what is biting them.
>
> **Their recovery is the most useful fact on this ticket**: *"Nothing works —
> only click launch app, open an app, then close or minimise the app."* Note
> what that rules out. **Clicking the bar does not fix it**, which contradicts
> the original report and means the workaround in the ticket title is stale.
> What does fix it is a full app open-then-close cycle — a state change lasting
> many frames that moves a real window in and out of the compositor's focus
> stack.
>
> **That killed the first version of `regrabKeyboard()`**, which pulsed on a
> **1ms** timer. QML property writes inside one frame are coalesced and
> Quickshell commits layer-surface state at frame boundaries, so `None` -> back
> to `Exclusive` inside a single ~16ms frame can be committed as no net change
> and the compositor is never told anything. **A pulse the compositor cannot
> observe is not a re-assert.** Now 90ms, ~5 frames, so the two states are
> certainly two commits.
>
> ⚠ **The honest limit: `vinput.py` does not reproduce their failure on either
> of their paths.** Both passed for me before this fix and after it. So the
> evidence for the timing flaw is their workaround, not a local repro — and this
> is the third mechanism proposed for this ticket.
>
> **A diagnostic went in with it** so the next failure is readable from the
> sofa. The bar's debug readout now shows `grab:Y|n` (the live value of the
> taskbar's `keyboardFocus` binding) and `rg:N` (the re-assert count).
> **A photo of the dead bar settles it**: `grab:Y` with `rg` having gone up
> means the shell asked for the keyboard and Hyprland refused — and the suspect
> is then the POINTER, not the grab (`follow_mouse` is unset, Hyprland defaults
> to 1, and the Rii has a touchpad). `rg` unchanged means it never asked.
>
> ⚠ **Still `[U]`.** Three mechanisms have now been proposed on this ticket and
> the user has disproved two of them — and if it still
> fails, the next suspect is the pointer, not the grab: `follow_mouse` is
> unset (Hyprland default 1) and the Rii has a touchpad, so a cursor sitting
> over a window could be re-taking focus after the layer surface asks for it.
>
> ⚠ Noticed while testing, NOT this ticket: dismissing rofi on an empty PC
> workspace leaves the shell on the **Terminal** workspace (5 -> 6), because
> Hyprland hands focus to the only real window on the box. Same family as T-054.
>
> ---
>
> ## First fix, 2026-08-21 — real, verified, and insufficient on its own
>
> **It was suspect (a) — nothing asked for the grab back.** Not the grab owner,
> not a dead seat focus. `appLauncherProcess.onExited` decided whether to
> restore the bar with
>
> ```qml
> if (liveWindowCountOnActiveWorkspace() === 0 && state !== "selector")
> ```
>
> "Is this workspace empty?" answers "did the launcher start something?" **only
> when the launcher was opened over an empty workspace.** Open it the ordinary
> way — `PCTaskbar`'s `+ LAUNCH APP` button, with an app already up — and the
> count is non-zero whichever thing happened, so the shell stayed in
> `app_running`, `keyboardFocus` stayed `None`, and every arrow key went nowhere
> until the user clicked. That is why `f9b5441` could not fix it: no surface was
> asking for the grab, so it did not matter which surface would have held it.
>
> **Why every previous measurement passed.** The old tests drove Down on an
> EMPTY PC workspace, which is the one path where the count really is 0 and the
> old condition really did restore the bar. The bug needs a window already open,
> and Down with a window open focuses that window instead of opening rofi — so
> the only way to reach the broken path is the dock's mouse button, which no
> automated test had ever clicked.
>
> **The fix**: `beginAppLaunch()` records `windowCountAtLaunch`, and the exit
> handler compares against it — "did a window appear while rofi was up" instead
> of "is the workspace empty". On dismissal it does the *light* demote
> (`state = "selector"` + `requestBarFocus()`), **not** `returnToBar()`, which
> closes every app on the workspace; dismissing a launcher must not kill what
> was already running. If the call is wrong because the launched window is
> merely late, the `openwindow` handler promotes straight back to `app_running`.
>
> **Verified through libinput** (`vinput.py`, the same path as the Rii), both
> branches, before and after:
>
> | | before | after |
> |---|---|---|
> | dock button -> Esc -> Left | dead, `app_running`, no `RII-KEY-DETECTED` | ws 5 -> 4, `RII-KEY-DETECTED` logged |
> | dock button -> Enter (launch) | — | app opens on ws5, the app already running is **not** closed, no bounce to the bar |
>
> ⚠ **Still `[U]`, not `[x]`.** vinput is the libinput path but it is not the
> physical Rii, and that distinction is exactly what disproved the last theory.
> The user needs to press the key. **Ask them to: open an app on the PC
> workspace, click `+ LAUNCH APP`, press Escape, then press Left on the remote
> with no click in between.**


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

### [U] T-072: The PC dock isn't made of glass

> **Raised by the user 2026-08-21**: *"the app dock isn't liquid glass like
> everything else"* — **built the same day, awaiting their look at it.**

**The dock had glass all along and was painting over it.** `nuc-tv-shell-taskbar`
has been registered with hyprglass since 2026-08-15 (`hyprglass.lua`,
`mask_threshold = 0.02`), exactly as `nuc-tv-shell-bar` is, so the compositor was
refracting behind that surface the whole time. `dockPill` then painted
`Qt.rgba(0.043, 0.051, 0.043, 0.94)` — 94% opaque — on top and threw all of it
away. One surface in the shell looked flat, and it was the only one with an
opaque plate.

The fix is to get out of the way: `dockPill` now wears the same translucent
gradient as `SelectorBar`'s `pillBody`, in its focused values.

**The wrong fix, built first and reverted — worth the space, because it is the
obvious one.** A QML `LiquidGlass` on `dockPill`, fed by its own quarter-scale
`Backdrop` + `GlassBackdrop` in `shell.qml`. It worked, and it was wrong twice:

- **`LiquidGlass` samples the shell's own copy of the WALLPAPER**, never what is
  actually on screen — a Wayland client cannot read what the compositor drew
  behind it. Over a running app, which is most of what the PC workspace is for,
  it refracted a wallpaper that was not there and read as a dark slab again.
  Every other `LiquidGlass` caller gets away with this because they all unmap in
  `app_running`. The dock does not.
- It put a second full-surface blur and a `ShaderEffect` on an Iris 640 to
  duplicate something the compositor was already doing for free.

⚠ **`SelectorBar` is not a `LiquidGlass` caller either**, and its own comment
says so: the pill is "a translucent gradient that reads correctly against the
near-black backdrop but genuinely does not refract anything behind it". It
refracts on screen because **hyprglass** does it. Reading the QML alone and
concluding the bar is made of `LiquidGlass` is how the wrong fix got built —
check `hyprglass.lua` before adding a shader to any layer surface.

The offset trap the ticket warned about was real, for what it is worth: the QML
version needed the backdrop shifted by `winTop` on a bottom-anchored surface,
and `offsetY: 0` — what every other caller passes — provably sampled the top of
the screen (correlation +0.549 against the top band, −0.336 against the strip
actually behind the dock, on a frozen background). None of that is in the tree
any more; it is recorded so nobody re-derives it.

**Verified**: refraction visible through the plate over both a dark and a bright
region of the wallpaper, and over a running Chrome window where the reverted
version failed. Bar and dock photograph as the same material in one frame.

⚠ **`config.json` is NOT hot-watched.** Editing it does nothing until the next
QML reload. Two rounds of screenshot comparison were invalid before this was
noticed — the "frozen" background was still moving. Force a reload after
touching it.

**Left alone deliberately**: the `+ LAUNCH APP` button and the app pills keep
their solid treatment, reading as controls **on** the glass rather than as glass
— which is the selector bar's own arrangement. The bar's amber/violet edge
hairline was not copied over either; both are additions to a surface rather than
a material change, and this project's record on those is T-024 and T-046. Ask
first.

**Acceptance**: the user says it reads as the same material as the bar.

**Dependencies**: none. Overlaps T-068 (same file, same surface, but that one is
about the input region, not the paint) and feeds T-060.

---
