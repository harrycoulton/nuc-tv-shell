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

### [ ] T-073: Background music doesn't fade out when an app plays sound

> **Raised by the user 2026-08-21**: *"background music doesn't fade out when
> apps play sound. When playing YouTube for example through either our yt app
> or YouTube on Chrome, the bg music should fade out."*

**The mechanism is already there and the CONDITION is wrong.** `SoundManager`
has `fadeIn()` / `fadeOut()` and a `wantsRandomOnResume` flag for exactly this.
What decides is `shouldAmbientPlay()`:

```qml
if (nav.state === "app_running") {
    // Terminals and the PC desktop are ambient-friendly.
    if (nav.isTerminalWorkspace || nav.isPCWorkspace) return true
    // Kodi / YouTube / Mixxx / Steam own the audio, so we get out of the way.
    return false
}
```

That is a **workspace** test standing in for an **audio** question, and it is
wrong the moment anything on the PC workspace makes a sound — which is exactly
the user's Chrome/YouTube case. `isPCWorkspace` is true, so ambient keeps
playing over the top of it.

**What to do**:
- **Key off actual audio, not workspace identity.** Quickshell's Pipewire
  service is already in this tree (`VolumePopup.qml` and `UtilWorkspace.qml`
  both `import Quickshell.Services.Pipewire`), so the shell can see other
  clients' streams. "Is any sink input other than ours playing?" is the real
  question, and it answers Chrome, the kiosks, Kodi, Steam and anything future
  without a per-app list.
- Keep the workspace rule only as a fallback if the stream check is unavailable,
  and say so in place — a silent fallback that reinstates the bug is worse than
  none.
- ⚠ **The shell's own ambient stream must be excluded** from that check or it
  will fade itself out and then, once faded, decide it can come back. Watch for
  an oscillation there; that is the obvious first bug in this design.
- ⚠ **Check the yt-app case separately.** The kiosk launches on the Media
  workspace, where `shouldAmbientPlay()` already returns false in `app_running`,
  so on paper that half should already work. The user reported both, so either
  it does not, or something else keeps ambient alive there. **Reproduce before
  assuming which.**
- UI sound effects (nav ticks, back) are a separate path and are not in scope.

**Acceptance**: start YouTube in Chrome on the PC workspace — ambient fades out
within a beat. Stop it / close it — ambient fades back in. Same for the YouTube
kiosk tile and for Kodi. No oscillation while an app is playing.

**Dependencies**: none.

---
