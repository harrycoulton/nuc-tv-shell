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

### [U] T-028: Boot-to-shell pipeline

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

### [U] T-050: Play to a WiiM Plus from the Audio Output list
> ## The blocker cleared, and a NEW one was found — 2026-08-16
>
> `pipewire-zeroconf` is installed (1:1.6.8-1), both raop modules are present,
> and **the WiiM is discovered**: it appears in `settings.sh get audio` as
> **"Camel & Pigeon HiFi"** with a clean label, so the util menu lists it with
> no QML change, exactly as this ticket predicted. **Audio genuinely plays to
> it** — `pw-play --target <id>` took the stream and the sink moved
> SUSPENDED -> IDLE.
>
> **But selecting it from the menu does not work.** It makes the *DualShock 4*
> the active output instead. Reproduced every time, through the shell's own
> `settings.sh do audio set`, through `pactl set-default-sink`, and through
> `wpctl set-default`. All three return success and none of them apply.
>
> ### Root cause: a backslash in the sink's name
>
> The device is called **"Camel & Pigeon HiFi"**, and PipeWire escapes the `&`
> when it builds the node name:
>
> ```
> raop_sink.Camel-\038-Pigeon-HiFi.local.192.168.178.183.7000
> ```
>
> WirePlumber persists the chosen default **by name**, into an INI-style state
> file at `~/.local/state/wireplumber/default-nodes`. That name never
> round-trips, so no entry is ever written and WirePlumber falls back to the
> next-priority device.
>
> Proven rather than inferred, by comparing against the OTHER AirPlay receiver
> on the network:
>
> | sink | name contains `\` | `wpctl set-default` |
> |---|---|---|
> | `raop_sink.Parisas-MacBook-Air...` | no | **works** |
> | `raop_sink.Camel-\038-Pigeon-HiFi...` | yes | **fails** |
> | `alsa_output...hdmi-stereo` | no | works |
>
> and by reading the state file after selecting each: HDMI and the MacBook both
> persisted an entry, the WiiM never wrote one at all despite being selected
> three times. So it is **not** "RAOP sinks cannot be default" — it is this
> name.
>
> ### The fix is a rename, and it is the user's
>
> **Rename the WiiM in the WiiM Home app to drop the `&`** — e.g.
> **"Camel and Pigeon HiFi"**. That removes the escape from the node name and
> the ordinary selection path should work. Nothing in this repo can fix it:
> the name comes from the device's own mDNS advert, and rewriting `node.name`
> for a module-created node is fragile.
>
> ### ⚠ Restarting Pipewire takes Quickshell down with it
>
> Found the hard way on 2026-08-16 while testing this ticket. Quickshell holds
> Pipewire sockets (`Quickshell.Services.Pipewire`, for the volume widget), so
> `systemctl --user restart pipewire pipewire-pulse wireplumber` pulls them out
> from under it. Its log fills with
>
> ```
> QSocketNotifier: Invalid socket 44 and type 'Read', disabling...
> ```
>
> — the same signature as the util prefetch fd-exhaustion bug — and the process
> dies, leaving the TV blank. `system/quickshell-watchdog.sh` is meant to catch
> exactly this (it polls for the bar surface every 20s and restarts after two
> consecutive misses), but do not sit and wait for it: after restarting
> Pipewire, restart the shell yourself with `system/reload-shell.sh`, or check
> `hyprctl layers | grep nuc-tv-shell-bar` and start it if it is missing.
>
> After renaming, re-run the acceptance test:
> ```bash
> systemctl --user restart pipewire pipewire-pulse wireplumber
> ./system/reload-shell.sh                  # ^ the above kills the shell
> ./system/settings.sh get audio          # the new name, no backslash
> ./system/settings.sh do audio set <name>   # check it becomes active
> ```
>
> ### Two other things found while testing
>
> - **The sink is transient.** It vanished from PipeWire entirely at one point
>   while avahi still advertised it fine, and a
>   `systemctl --user restart pipewire pipewire-pulse wireplumber` brought it
>   back. Its node ID also changes when it suspends, so anything addressing it
>   by ID will go stale — always resolve by name.
> - **`nordvpn set lan-discovery on` is currently ON** and must stay on, or the
>   kill switch drops local-subnet traffic and discovery returns nothing at all.
>
> ### Still open after the rename
>
> Latency. AirPlay buffers ~1-2s — fine for Mixxx practice or background
> listening, useless for Kodi video. Decide whether to hide this sink on the
> Media workspace.

**Description**: The user wants the NUC to be able to send audio to a **WiiM
Plus** network streamer (raised 2026-08-16, as a subtask of the Audio Output
rework in T-048). Today the Audio Output section lists only local PipeWire
sinks — the HDMI output and whatever USB device is plugged in — so a network
renderer cannot be selected at all.

**The approach, and why**: do NOT write a WiiM integration. The WiiM Plus
speaks **AirPlay 2**, Chromecast, DLNA/UPnP and Spotify Connect, and PipeWire
can already publish a discovered AirPlay receiver as an ordinary sink via
`libpipewire-module-raop-discover`. If that module is loaded, the WiiM shows up
in `pactl list sinks` on its own — which means it appears in the util menu's
Audio Output list with **no QML change at all**, and the existing "Use this
output" action (which also moves already-playing streams) does the right thing.

Getting the discovery right is the whole ticket; the UI is already built.

**Progress 2026-08-16 — blocked on one package install, everything else done.**

- **The device is a WiiM *Pro*, not a Plus**, and it is on the network as
  **"Camel & Pigeon HiFi"** at `192.168.178.183`. It advertises `_raop._tcp`
  (AirTunes) on port 7000, `model=WiiM Pro Receiver`, Linkplay. It also offers
  Chromecast, Spotify Connect, Tidal Connect and Qobuz Connect, so there are
  fallbacks if AirPlay disappoints.
- **The NordVPN killswitch WAS the blocker, as predicted.** `LAN Discovery` was
  `disabled`, and with the killswitch on that drops local-subnet traffic
  entirely — `avahi-browse -atp` returned **nothing at all**, not merely no
  WiiM. Set with `nordvpn set lan-discovery on`; every LAN service appeared
  immediately. **Revert with `nordvpn set lan-discovery off`.**
- **The config drop-in is written and symlinked**:
  `system/pipewire/50-raop-discover.conf` ->
  `~/.config/pipewire/pipewire.conf.d/`. It will take effect the moment the
  module exists.

**BLOCKED — needs the user, hyprpm-style** (pacman needs sudo):

```bash
sudo pacman -S pipewire-zeroconf
systemctl --user restart pipewire pipewire-pulse wireplumber
```

`libpipewire-module-raop-discover` lives in `pipewire-zeroconf`, which is not
installed. Arch splits it out of the main package and — confirmed against the
package's own file list — it ships **only the `.so` files, no config**, which
is exactly why the drop-in above had to be written by hand.

**Then verify, in this order**:
```bash
ls /usr/lib/pipewire-0.3/ | grep raop     # module is there
pactl list short sinks | grep -i raop     # a sink appeared
./system/settings.sh get audio            # the shell can see it
```
- Verify the sink appears: `./system/settings.sh get audio` must list it. That
  is the real acceptance test and it needs no screen.
- Then check the util page shows it under **Available** and that selecting it
  moves playback.
- **Latency is the thing that will bite.** AirPlay buffers heavily — expect
  ~1-2s. Fine for Mixxx practice or background listening, useless for Kodi
  video, where it would put lip-sync badly out. Decide whether to mark the
  sink as unsuitable for the Media workspace, or just document it.
- If RAOP discovery turns out not to work, the fallback is UPnP/DLNA push
  (the WiiM is a renderer), which is a genuinely bigger piece of work — a
  control point, not a sink. Reassess rather than pressing on.

**Acceptance criteria**:
- [ ] `avahi-browse -rt _raop._tcp` finds the WiiM from the NUC
- [ ] The WiiM appears in `./system/settings.sh get audio`
- [ ] It is listed under **Available** in Audio Output and selecting it moves
      currently-playing audio, not just the next stream
- [ ] It survives a reboot (config drop-in, not a runtime module load)
- [ ] Measured latency written down, and a note on whether it is usable for
      video
- [ ] No regression: HDMI is still the default sink on boot

**Dependencies**: T-048 (the Audio Output list it plugs into — already built)

---

### [U] T-047: Util menu — activation model and feedback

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

### [U] T-052: Terminal workspaces corrupt the upper quarter on arrival

> **FIXED 2026-08-20, awaiting your look.** The user pinned the symptom down:
> switching in renders "the bottom three quarters, but the top quarter doesn't
> appear for a split second."
>
> **Cause: Physical vs Logical pixel scale mismatch (DPR = 1.7).** `hyprctl`
> reports window geometry in physical output pixels (e.g. 2560x1440), while the
> Qt Quick scene renders in logical units (`Screen.devicePixelRatio` = 1.7,
> resulting in a 1506x847 scene). Using `hyprctl` rects directly meant every
> reveal hole was drawn 1.7x too large and shifted down, keeping the top band
> under the bar covered during the entire reveal.
>
> **Fix**: `NavigationController.toLogicalRects()` converts `hyprctl` physical
> rects and Hyprland rounding at the point of drawing (`TerminalWorkspace.qml`
> and `ContentGrid.qml`).
>
> **Also fixed on the way (`ae950bc`)**: the reveal led with a PREDICTED pane
> shape on every arrival, not just the first as its comment claimed. Logged
> `FALLBACK x21 y165 w719 h661` against a real `x21 y265 w1246 h564` — about 0.6
> scale, because it mixed the item's coordinate space with raw-output-pixel
> gaps. It now holds the cover shut until live rects land, with an 800ms
> watchdog that fails open.
>
> **Ruled out by measurement — do not re-check these:**
> - **Re-tiling.** Panes move from y=21 to y=265 at t=334ms; the workspace only
>   becomes visible at t=515ms. shell.qml's early-reserve design works.
> - **Stale rect cache** — `nav dump`'s panes match `hyprctl clients` exactly.
> - **The app-window reveal** — different WindowReveal instance, `reveal.rects`
>   empty throughout a pane transition.
> - **A droplet seed** — `seedX`/`seedY` default to -1 and are never set here.
>
> **Method worth reusing**: stretch `Theme.revealIn` to 2500ms and capture
> mid-transition. `grim` needs ~350ms per frame, so it cannot catch a 280ms
> animation at all — every earlier attempt to eyeball this was doomed.

### [-] T-063: Workspace 5 comes up in the wrong shape, and nothing says so

> **NOT DOING — superseded by T-064 (2026-08-20).** There is no workspace 5 to
> come up wrong. The findings about `dwindle.split_width_multiplier` are kept
> in `STATE.md` under the ws5 layout section, flagged as history, because they
> are the only record of what that lever actually controls on this box.

> Split out of T-052 on 2026-08-20. The user's call: this is NOT what they were
> reporting ("the layout is fine once settled"), so it is filed separately
> rather than folded in. It is still objectively wrong.

`terminal-layout.sh`'s own contract is that the main pane is the **full-height
left half**, with the other two stacked on the right. Right now workspace 5
violates it: the main pane is 564px tall at x=21 against a 1154px sibling that
also starts at x=21. `check_layout` exists precisely to catch this and would
have logged "WARNING: layout is MIRRORED or otherwise wrong."

**Nobody has ever seen that warning.** `log()` echoed to stdout and the script
runs from Hyprland's autostart through `hl.dsp.exec_cmd`, whose stdout is
discarded — fixed in `fd7c399`, which sends diagnostics to
`/tmp/terminal-layout.log` as well. That is very likely why this has been
"fixed" three times without sticking: there was never any evidence to work from.

**What to do**: rebuild ws5 (`./system/terminal-layout.sh` — it only touches
workspace 5, but it restarts whatever is in those panes) and read the new log.
Either the corrective togglesplit never ran, or it ran and did not take. Do NOT
retune `dwindle.split_width_multiplier` — STATE.md records that lever being
tried at 0.75, 1.0 and 1.1 with identical wrong results.

**Related**: this is also why T-052 was so visible. A wrong layout makes the
predicted fallback shape wrong in an obvious way.

---

### [ ] T-054: Apps launched from the PC workspace sometimes open elsewhere

"Sometimes opening apps from the pc tab opens them in other spaces."

**Lead, and a strong one.** `STATE.md`'s launch-flash investigation found that
`launching` drops the keyboard grab before the app starts, Hyprland must then
hand focus to some real window, and the only ones alive are the terminals — so
**the compositor genuinely wanders to workspace 5 during a launch**. That was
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

### [U] T-055: The bar doesn't take control back after rofi exits

> **Probably fixed as a side effect of T-053 (`f9b5441`) — needs your remote to
> confirm.** The keyboard was dead after rofi exited while the grab lived on
> `barWindow`; with the grab moved to `taskbarWindow` it comes back on its own.
> Measured with a virtual keyboard on the real libinput path: click LAUNCH APP,
> real Escape, then arrows move the shell again with no click in between.
>
> Left at `[U]` rather than closed because the original report is about the
> physical remote, and the only proof of that is RII-KEY-DETECTED from a real
> keypress — see the warning below, which still stands.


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

### [U] T-057: The bluetooth connection popup is hard to dismiss and off-style

> **BUILT 2026-08-20.** The ticket's first instruction — "find out what draws it
> first" — was the whole ticket. **It was not ours.**
>
> `blueman-applet` (from `/etc/xdg/autostart/blueman.desktop`) loads a
> `ConnectionNotifier` plugin. That plugin calls blueman's `Notification()`
> helper, which asks `org.freedesktop.Notifications` for its capabilities —
> and **nothing on this box owns that name**. No mako, no dunst, no swaync; the
> TV shell is the desktop and never needed one. Getting no capabilities back,
> blueman falls back to `_NotificationDialog`, which is a plain
> `Gtk.MessageDialog`. That class accepts a `_timeout` argument and **ignores
> it** — the leading underscore is load-bearing.
>
> So: an unstyled GTK dialog that never dismisses itself. "Hard to remove" and
> "off-style" were one cause, not two, and styling it was never possible — it
> is another process's window.
>
> **Suppressed, not killed.** `system/bluetooth-notify.sh` disables that one
> plugin via `gsettings set org.blueman.general plugin-list "['!ConnectionNotifier']"`.
> blueman-applet keeps running deliberately, because it is also this box's
> bluetooth **AuthAgent** — the thing that answers a PIN prompt during pairing.
> Killing the applet to stop a toast would quietly remove the only pairing
> agent on the machine (see this ticket's dependency, T-048's closing note).
> gsettings is per-user and needs no sudo, unlike the root-owned .desktop file.
>
> **Ours is `components/BluetoothNotifier.qml`**, raising text through the
> SAME `Notice` instance the VPN uses (`shellNotice` in `shell.qml`, renamed
> from `vpnNotice` now that it has two callers). No polling and no
> `bluetoothctl`: `Quickshell.Bluetooth` is a live DBus view of BlueZ.
>
> ⚠ **The gotcha worth keeping.** A disconnect fires `onConnectedChanged`; a
> RECONNECT fired nothing at all. The device genuinely reconnected and no
> handler ran — most likely BlueZ replaces the device object, the Instantiator
> rebuilds the delegate, and the new one is born already connected so there is
> no change to signal. "Most likely" because **the qslog dedupes identical
> lines**, so the rebuild's trace was byte-identical to startup's and left no
> new line to see. The component now announces on the change AND on
> arrival-already-connected, with a 1.5s per-address debounce so the two paths
> cannot double-toast.

"When a bluetooth device is connected, there's a popup which is hard to remove.
This should a) disappear after a few seconds, and b) match the liquid glass
styling and animations found elsewhere."

**Find out what draws it first.** It may not be ours — a system bluetooth agent
or a notification daemon would explain both "hard to remove" and the mismatched
styling in one go. If it is external, the fix is to suppress it and raise our
own; if it is ours, it is a styling and timer job.

**Build it as a `Notice`.** `components/Notice.qml` already exists — the glass
toast added under T-051 for the VPN drop/restore transition, on the shared
`GlassReveal` material. That is exactly this shape: transient, informational, no
input. Reuse it rather than writing a second toast.

**Acceptance**: connect a bluetooth device; a glass toast appears in the same
language as the VPN notice and is gone on its own within a few seconds, with no
keypress needed.

- [x] The blueman dialog no longer appears — verified by absence of any new
      window in `hyprctl clients` across a disconnect and a connect, not by
      trusting the gsettings write
- [x] Disconnect raises the glass toast ("Wireless Controller — disconnected"),
      screenshotted below the bar in the VPN notice's own style
- [x] It clears itself — gone at +4.5s with no keypress
- [x] Connect raises it too — **confirmed by the user on the TV** ("llloks like
      it works tbh") after waking the controller with its PS button
- [ ] A second look at whether the toast is big enough from the couch. It is
      the same `Notice` the VPN uses, which the user twice asked to be made
      BIGGER; it was not resized here, and this ticket is not the place to
      change a surface they already signed off.

**Dependencies**: T-048.

---

### [U] T-058: Volume keys and the volume popup

> **FIXED 2026-08-20, awaiting UAT.** Sizing, layout, and containment updated in
> `VolumePopup.qml` and `shell.qml`:
> - Pill widened to `Theme.sf(150)` and height to `Theme.sf(520)`.
> - Text moved inside the top dome with `Theme.sf(34)` top margin, sized to
>   `Theme.sf(Theme.fsMetaSmall)` (42px authored) with `Font.Bold`.
> - Track anchored below text with `Theme.sf(20)` top margin and `Theme.sf(34)`
>   bottom margin.
> - Verified at 0%, 50%, 75%, 100% and muted ("M" + amber fill) via screenshots;
>   readout is cleanly contained and legible from couch distance.

**Acceptance criteria**:
- [x] Volume keys work across workspaces and while apps run (`binds.lua` locked)
- [x] Volume number is contained within the glass capsule at 0%..100%
- [x] Volume number is sized for 10-foot UI legibility (`Theme.fsMetaSmall`)
- [x] Mute state renders clearly with amber indicator and collapsed fill
- [ ] Confirmed on TV from the sofa by user

---

### [-] T-059: The AI terminal pane asks to trust the folder every time

> **NOT DOING — superseded by T-064 (2026-08-20).** That pane was ws5's
> `nuc-main-terminal`, and ws5 no longer exists. The remaining terminal
> workspace runs a plain kitty with no `-e $CLAUDE_BIN`, which is what this
> ticket was going to do anyway. If the trust prompt ever reappears on the new
> terminal, raise it fresh — it will be a different cause.

> **BUILT 2026-08-20 — UAT is a real workspace-5 rebuild.** The pane spawns as
> a plain terminal now (`-e claude` and the pointless `--hold` are gone), and
> it is renamed `nuc-ai-terminal` -> `nuc-main-terminal` across the shape
> assertion and NavigationController's two focus dispatches.
>
> Verified WITHOUT rebuilding ws5, so no live session was touched: the exact
> new spawn line was run into workspace 7 and the resulting kitty's only child
> is `/bin/fish` — no claude, no trust prompt.
>
> ⚠ **The real rebuild is yours to run**, since it restarts whatever is in that
> pane: `./system/terminal-layout.sh`. It only touches workspace 5.


"The terminal that opens to claude always asks me if I trust the folder. Let's
stop opening it to claude and it can be an empty terminal."

**Cause, confirmed**: `system/terminal-layout.sh:132` spawns the left pane as
`kitty ... --hold -e $CLAUDE_BIN`, so Claude Code starts cold in `$HOME` on every
layout build and shows its trust prompt.

**The fix the user asked for** is a plain terminal. Pane 3 at line 190 already is
one (`kitty --config $KITTY_CONF --title nuc-user-terminal-2`, no `-e`) — follow
it. Drop `-e $CLAUDE_BIN` and rename the title away from `nuc-ai-terminal`.

⚠ **Check what keys off that title before renaming it.** `terminal-layout.sh`'s
own shape assertion requires "the AI pane must be both the tallest and the
leftmost", and `windowrules.lua` may match on it too.

⚠ **A live Claude Code session may be running on the Terminal workspace right
now** (CLAUDE.md rule 2). Re-running `terminal-layout.sh` for real to test this
can kill it — flag it before running.

**Keep the comment block at lines 44-55.** It records why `-e claude` needed an
absolute path (`hl.dsp.exec_cmd` runs with the compositor's environment, which
has no `~/.local/bin`, so kitty silently fell back to a plain shell and the pane
looked fine while not running Claude at all). That trap will bite again the next
time anything is spawned this way.

---

### [ ] T-060: Polish pass — the PC workspace and the util menu

"Overall polish is lacking a little especially in the PC space and also in the
utils menu."

Deliberately vague, and left that way — this is the user's overall impression,
not a defect list.

**Do not start it until T-053 and T-048/T-057 are done.** Those fix real faults
on both of these surfaces, and a good part of "lacks polish" is usually
frustration with things that don't work. Re-ask afterwards and see what is left.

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

### [x] T-061: Caer typography integration & dynamic font selector

User: *"i just doenloaded a font called caer. i want to use itforall popups=and the time and vpn on workspaces, as well as the uil please. Letssssss trial it out and add a util allowing to select font for these things in util menu please. font is zipped in downloads"*

**Work Done**:
1. Extracted and installed Caer OTF files (`Caer-SpreadStyle-None.otf`, `Caer-SpreadStyle-025.otf`, `Caer-SpreadStyle-050.otf`) into `~/.local/share/fonts/caer/` and `quickshell/fonts/`, ran `fc-cache -f`.
2. Loaded fonts via `FontLoader` in `shell.qml` and wired reactive font family properties (`fontPrimary`, `fontPopups`, `fontClock`, `fontVpn`, `fontUtil`, `fontMono`) in `Theme.qml` and `NavigationController.qml`.
3. Applied Caer font across:
   - All popups: `VolumePopup.qml`, `Notice.qml`
   - Time and Date display: `ContentGrid.qml` (clock, timezone, date), `PCTaskbar.qml`
   - VPN indicators: `VpnStatusIndicator.qml`, `ContentGrid.qml`
   - Util menu: `UtilWorkspace.qml` category cards, headers, control rows, notices, and values.
4. Added **Typography** section to Util menu (`UtilWorkspace.qml`) allowing instant on-screen cycling / selection of fonts for "All UI Typography", "Popups & OSD", "Clock & Date", "VPN Indicator", "Util Menu", and "Primary / Labels".
5. Extended `system/settings.sh` with `get_typography` and `do_typography` for CLI and automated control.
6. Verified live rendering with screenshots.

---

### [U] T-064: Drop the 3-pane terminal workspace and reorder to six

> **BUILT 2026-08-20, awaiting the user's own look at the TV.** Everything
> below is done and was verified live rather than assumed — see the acceptance
> list. The one thing NOT verified is a game launch: nothing was launched, so
> "a game launches with no freeze of anything but Chrome" is reasoned from
> `FREEZE_PATTERNS` having one entry, not observed.

User, 2026-08-20: *"Let's actually remove workspace 5 for now, the 3 terminal
workspace. Let's also reorder — remove terminal workspace, and have: visual
media, audio, gaming, UTIL, PC, and this terminal window at the end."*

**The new order.** Six workspaces, contiguous, no scratch:

| id | key | label | type |
|---|---|---|---|
| 1 | `media` | Media | grid |
| 2 | `audio` | Audio | grid |
| 3 | `gaming` | Gaming | grid |
| 4 | `util` | Util | widgets |
| 5 | `pc` | PC | app-launcher |
| 6 | `terminal` | Terminal | terminal-layout, `single-terminal` |

Two workspaces collapse into one here. The old `terminal` (ws5, the 3-pane
`left-half-ai-terminal_right-quarters-user-terminals` layout) is **gone**, and
the old `dev` scratch (ws7, a single kitty) takes the `terminal` key and moves
to the end. `dev` as a key stops existing — nothing may branch on it.

**Why this is more than renumbering.** Removing ws5 takes three other things
with it, and they are the point of the ticket as much as the order is:

- **The blinking eye.** `system/blinking-eye/eye-loop.sh` ran in ws5's
  top-right pane and was measured (2026-08-17) at a meaningful share of a
  2-core box's CPU — enough that `apps/freeze-background.sh` SIGSTOPs it around
  every game launch. **This is the "process that breaks when opening a gaming
  app" the user reported.** No ws5, no eye, no freeze. Drop `blinking-eye` from
  `FREEZE_PATTERNS`; Chrome stays, it is still a real hog on the media
  workspaces.
- **T-063** (*Workspace 5 comes up in the wrong shape, and nothing says so*) is
  **superseded** — there is no ws5 to come up wrong.
- **T-059** (*The AI terminal pane asks to trust the folder every time*) is
  **superseded** — that pane was ws5's `nuc-main-terminal`.

**Where the ids live** (CLAUDE.md's rule — these three move together, and ids
must stay contiguous and in array order):
- `quickshell/config.json` — the `workspaces` array
- `hyprland/config/variables.lua` — `WORKSPACE_NAMES`, `NUM_WPM`
- `hyprland/config/windowrules.lua` — PC 4→5, Util 6→4; Media/Audio/Gaming unmoved

Plus, because ws7 is being retired rather than renumbered:
- `hyprland/config/workspaces.lua` — drop the ws7 rule; the terminal-padding
  loop becomes `{"6"}`
- `hyprland/config/autostart.lua` — spawn the terminal on ws6, drop the
  `terminal-layout.sh` call
- `hyprland/config/binds.lua` — `Super+7` → `Super+6`
- `quickshell/components/NavigationController.qml` — the sync guard's
  `wsId <= 7` → `<= 6`
- `quickshell/Theme.qml` — drop the `dev` entry from `selectorIcon`

**QML must not need changing beyond that.** It branches on the stable `key`
(`nav.isPCWorkspace`, `isUtilWorkspace`, `isTerminalWorkspace` via
`type === "terminal-layout"`), which is exactly what this reorder is testing.
If a QML file turns out to hardcode an id, that is a bug in that file — fix it
to branch on the key, don't special-case the number.

**Kept, not deleted** — the user said "remove workspace 5 **for now**":
`system/terminal-layout.sh` and `system/blinking-eye/` stay in the tree,
unreferenced. Restoring the 3-pane workspace should be a config change, not an
archaeology exercise. Say so in `STATE.md` so nobody deletes them as dead code.

**Acceptance criteria**:
- [x] Selector bar shows exactly six bubbles, in the order above
- [x] Left/Right walks all six and clamps at both ends — no gap, no ws7
      (8x Left lands on `media`, 8x Right on `terminal`)
- [ ] Kodi lands on 1, Mixxx on 2, Steam/PCSX2/Dolphin on 3, apps from the PC
      workspace on 5 (verify with `hyprctl clients`, not by looking)
- [x] The Util page and the PC dock still work after the swap — they are the
      two that moved (screenshotted on ids 4 and 5)
- [ ] `Super+6` reaches the terminal workspace when the shell is broken
- [x] The blinking eye is gone from `pgrep -af blinking-eye` and from
      `FREEZE_PATTERNS`
- [ ] A game launches with no freeze/thaw of anything but Chrome
- [ ] Reviewed on the TV by the user

**Dependencies**: supersedes T-059 and T-063. Touches the same Hyprland config
as T-052 — check that ticket's findings before blaming a new pane geometry bug
on this change.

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
