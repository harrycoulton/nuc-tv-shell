# NUC TV Shell — Tickets

All tickets reference `CLAUDE.md` for the design spec.

**Status corrected 2026-08-13 evening** — checkboxes below were badly stale (most of Phase 2-4 was actually built and partly hardware-verified but still showed `[ ]`). See `CONTEXT.md` §2 for the full reasoning/evidence behind each status change, §3 for a ticket-numbering hazard (numbers have been informally reused across renumbering passes — always match by title, not bare number), and §6 for tonight's prioritized task list. **Read `CONTEXT.md` before starting any ticket.**

## Ticket Management

Each ticket has a status marker. Update this file as you work:
- `[ ]` — not started
- `[~]` — in progress
- `[x]` — complete
- `[-]` — not doing (superseded or dropped — say what replaced it)
- `[U]` — built, awaiting UAT (the user's own acceptance test on the TV)
- `[!]` — blocked (note the reason)

**Git workflow**: Branch per ticket (`git checkout -b t-001-repo-skeleton`), commit when acceptance criteria and tests pass, merge to main. Tag after each phase.

**Running a ticket with Claude Code**:
```
cd ~/nuc-tv-shell
claude

> Read CLAUDE.md for the project spec and TICKETS.md for the task list.
> I'm working on ticket T-XXX.
```

**AI**: Use Claude Code for all tickets.

**Parallelisable groups** (can run in separate sessions simultaneously):
- T-003/T-004 (VPN) alongside T-006/T-007/T-008 (Hyprland)
- T-021 (glass shader) alongside T-014-T-019 (workspace implementations)
- T-027 (background) alongside T-022-T-026 (visual polish)

---

> Completed tickets live in `docs/TICKETS-ARCHIVE.md`. This file is only
> what is still open (`[ ]`) or partially done (`[~]`).

> Completed tickets: `docs/TICKETS-ARCHIVE.md`
> Future / separate-project tickets (T-031..T-042): `docs/BACKLOG.md`
> This file is only what is open (`[ ]`) or partial (`[~]`) on the TV shell itself.


## Phase 0: Project & System Foundation

### [-] T-002: CachyOS base install script

> **DROPPED 2026-08-16, user's call.** The script is written but has never been
> run end to end, and the only way to test it is to rebuild the box — which is
> not going to happen for a machine that is now in daily use. Keeping it open as
> "verify by reinstalling" was a task that would never be picked up. The script
> stays in the repo as a record of how the box was built; it is just not a
> tracked deliverable any more.

**Description**: Write `system/setup.sh` — an idempotent install script that takes a fresh CachyOS install to a fully-packaged system ready for configuration. Must be safe to run multiple times (re-running doesn't break anything).

**What to do**:
- Read packages from `packages.txt`, install via `pacman -S --needed` (official) and `yay -S --needed` (AUR)
- Enable systemd services: `pipewire.service`, `wireplumber.service`, `NetworkManager.service`, `nordvpnd.service`
- Create symlinks from repo config dirs to `~/.config/` (hyprland, quickshell)
- Set up autologin: override getty@tty1 to auto-login the current user
- Set up `.zprofile` (or `.bash_profile`) to launch Hyprland when logging in on tty1
- All operations idempotent (check before acting, use `--needed`, etc.)
- Script logs each step to stdout

**Acceptance criteria**:
- [ ] Script runs without error on fresh CachyOS — **written, NOT yet run.** Claude Code doesn't have passwordless sudo in this session, so the script is authored and idempotent-by-design but unverified end-to-end. Run it yourself: `bash ~/nuc-tv-shell/system/setup.sh`.
- [ ] All packages from `packages.txt` are installed
- [ ] `systemctl is-enabled pipewire wireplumber NetworkManager nordvpnd` all show "enabled"
- [ ] `~/.config/hyprland` symlinks to repo's `hyprland/` dir — **path corrected to `~/.config/hypr`**, the real path this Hyprland install reads (see T-001 note). The script also backs up any existing real config before symlinking rather than clobbering it, since `~/.config/hypr` currently holds live working config, not a placeholder.
- [ ] `~/.config/quickshell` symlinks to repo's `quickshell/` dir
- [ ] Autologin configured for tty1
- [ ] `.zprofile` contains Hyprland launch on tty1
- [ ] Running the script a second time produces no errors or changes

**Status 2026-08-13**: script content complete at `system/setup.sh`, sourcing `system/packages.txt` and `system/autologin.conf`. Left at `[~]` until you've actually run it and the acceptance criteria above are re-checked.

**Update, after you ran the raw commands by hand**: caught two real bugs by checking the live system —
- `pipewire`/`wireplumber`/`pipewire-pulse` are **user** systemd services (`systemctl --user`), not system ones. `sudo systemctl enable pipewire` silently no-ops ("not-found"). Fixed in `setup.sh`.
- `hyprglass` and `hyprfx` **are not AUR packages** — `yay -Ss` returns nothing for either. They're Hyprland plugins installed via `hyprpm add <git-url>`, Hyprland's own plugin manager. Removed from `packages.txt`, added `system/setup-hyprpm.sh`. `hyprpm list` needs a privileged first-run to create its state store — hasn't been tried yet (needs sudo).
- `hyprglaze` and `hyprshade` *did* install fine from AUR as-is.
- `nordvpnd` wasn't enabled and the user wasn't in the `nordvpn` group yet — expected, that's the manual login step from T-003.

**Tests**:
```bash
# Run the script
bash system/setup.sh

# Check all packages installed
while read pkg; do
  pacman -Q "$pkg" 2>/dev/null || yay -Q "$pkg" 2>/dev/null || echo "MISSING: $pkg"
done < system/packages.txt

# Check services
systemctl is-enabled pipewire wireplumber NetworkManager nordvpnd

# Check symlinks (note: real path is ~/.config/hypr, not ~/.config/hyprland)
ls -la ~/.config/hypr ~/.config/quickshell

# Check autologin
cat /etc/systemd/system/getty@tty1.service.d/autologin.conf

# Check zprofile
grep -q "Hyprland" ~/.zprofile && echo "OK" || echo "MISSING"

# Idempotency: run again
bash system/setup.sh
echo "Exit code: $?"
```

**Dependencies**: T-001

---



## Phase 1: VPN & Network

### [U] T-004: VPN quality monitoring & auto-rotate daemon

> **Marked for UAT 2026-08-16 — and specifically because its measurement was
> rewritten today, so it needs a real-world look rather than my word for it.**
>
> Working: the daemon runs, the tunnel is up, the kill switch holds, BBC-blocked
> exits rotate automatically (with the Kodi-playing and back-off rails), and the
> latency reading is now correct — it had been reporting ~10x reality, which
> pinned the meter at one bar. It now reports 31-36ms against a measured
> 30.7-40.9ms.
>
> Two sub-items from the original ticket are still genuinely absent, and both
> are judgement calls rather than bugs:
> - **No systemd unit.** It is started from Hyprland's autostart, so it lives
>   and dies with the graphical session. On an appliance that is only useful
>   while the shell is up, that is arguably correct — but it does mean no VPN
>   monitoring at a TTY.
> - **No latency-based rotation.** Rotation is BBC-driven only. Nothing has
>   asked for latency-driven rotation in practice.
>
> If both of those are fine as they are, this is DONE rather than UAT.

**Description**: NordVPN doesn't auto-rotate when connection quality degrades. Build a lightweight monitoring daemon that checks latency/packet loss every 30s and triggers a server rotation if quality drops. Writes connection status to a JSON file that Quickshell reads for the UI.

**What to do**:
- Write `vpn/nord-monitor.sh`:
  - Loop every 30s
  - Ping a reliable target (e.g., `1.1.1.1`) 5 times, capture avg latency and packet loss
  - If avg latency > 150ms OR packet loss > 5% for 3 consecutive checks: trigger rotation
  - Rotation: `nordvpn disconnect && sleep 2 && nordvpn connect uk` (NordVPN picks best available)
  - Parse `nordvpn status` output into structured data
  - Write `/tmp/vpn-status.json` atomically (write to temp file, then `mv`)
  - Log events to journald (via `logger` or stdout with systemd)
- Write `vpn/nord-monitor.service` (systemd unit):
  - `Type=simple`, `Restart=always`, `RestartSec=5`
  - `After=nordvpnd.service`
- Add service enablement to `system/setup.sh`

**Status JSON format**:
```json
{
  "connected": true,
  "server": "uk1234.nordvpn.com",
  "city": "London",
  "ip": "185.x.x.x",
  "technology": "NordLynx",
  "latency_ms": 42,
  "packet_loss_pct": 0,
  "consecutive_failures": 0,
  "last_rotate": null,
  "timestamp": "2026-08-11T14:30:00Z"
}
```

**Acceptance criteria**:
- [ ] `nord-monitor.service` runs and stays running
- [ ] `/tmp/vpn-status.json` exists, updates every ~30s, and is valid JSON
- [ ] Status JSON correctly reflects `nordvpn status` output (server, city, IP match)
- [ ] Latency measurement is accurate (within ~10ms of manual ping)
- [ ] Rotation triggers when quality degrades (testable by throttling)
- [ ] After rotation, status JSON updates with new server info
- [ ] Service auto-restarts if killed

**Tests**:
```bash
# Verify service running
systemctl is-active nord-monitor

# Verify JSON output
cat /tmp/vpn-status.json | python3 -c "
import sys, json
d = json.load(sys.stdin)
assert 'connected' in d, 'missing connected field'
assert 'server' in d, 'missing server field'
assert 'latency_ms' in d, 'missing latency_ms field'
assert isinstance(d['latency_ms'], (int, float)), 'latency not a number'
print('JSON schema OK')
print(json.dumps(d, indent=2))
"

# Verify updates (watch for timestamp changes)
watch -n5 'cat /tmp/vpn-status.json | python3 -m json.tool | head -3'

# Verify latency accuracy
MONITOR_LATENCY=$(python3 -c "import json; print(json.load(open('/tmp/vpn-status.json'))['latency_ms'])")
ACTUAL_LATENCY=$(ping -c 5 1.1.1.1 | tail -1 | awk -F'/' '{print $5}')
echo "Monitor: ${MONITOR_LATENCY}ms, Actual: ${ACTUAL_LATENCY}ms"

# Test resilience
sudo systemctl kill nord-monitor
sleep 10
systemctl is-active nord-monitor
# Should show "active" (auto-restarted)

# Test rotation (simulate by adding latency with tc, or just verify the logic)
# Manual: nordvpn connect uk, note server name, then check after forced rotation
```

**Dependencies**: T-003

---



## Phase 2: Hyprland Base Config

### [U] T-021: Glass material via hyprglass + ambient background via hyprglaze

> **UAT: does hyprglass survive a reboot?** Everything else on this ticket is
> settled — the plugin is loaded and tuned right now, `system/load-hyprglass.sh`
> runs from `hyprland.start` to put it back, and the hyprglaze half is dropped.
> The one unproven claim is persistence. After the next boot:
> `hyprctl plugin list` must name hyprglass.

> ## ⚠ It was live, and then it was not — read this first (2026-08-16)
>
> **hyprglass does not survive a Hyprland restart, and for several hours this
> ticket said it was live while `hyprctl plugin list` reported "no plugins
> loaded".** The install is real and `hyprpm`'s own state.toml still says
> `enabled = true` — but nothing ACTS on that record at compositor start. The
> plugin was only ever in the compositor because someone ran `hyprpm reload` in
> that session, and a restart quietly took it away again.
>
> This is the same manager-says-yes / compositor-says-no failure this ticket was
> already written about, in a new form. `hyprpm list` is not evidence.
> **`hyprctl plugin list` is.**
>
> **Fixed** by `system/load-hyprglass.sh`, called from `hyprland.start` in
> `config/autostart.lua`. It uses `hyprctl plugin load` on the .so hyprpm
> already built — NOT `hyprpm`, which needs sudo and must never be run from an
> agent session (CLAUDE.md hard rule 1). Then `hyprctl reload`, because
> `hyprglass.lua` returns at its own nil-guard when the plugin is absent, so
> without re-evaluating the config the plugin runs on its stock `clear` preset
> and looks loaded while doing almost nothing.
>
> **Still to verify: that it actually comes back after a real restart.** Proving
> that needs a Hyprland restart, which can kill a live Claude session on the
> terminal workspace, so it was deliberately left to the user. The load path
> itself IS verified — the plugin was loaded from an agent session this way, with
> no sudo, and the tuned preset applied (`hyprctl configerrors` clean).
>
> **hyprglaze: dropped.** The other half of this ticket is not being done. The
> ambient background it would provide has been a Quickshell shader
> (`animated_background.frag`) the whole time and is already the shell's biggest
> GPU cost — installing a second plugin to do a job that is already done, on an
> Iris Plus 640, is a straight loss. See T-027.
>
> ---
>
> **hyprglass is LIVE as of 2026-08-16.** The user installed it by hand; the
> compositor confirms it:
>
> ```
> $ hyprctl plugin list
> Plugin hyprglass by Hyprnux:
>         Version: 1.0.0
>         Description: Apple-style Liquid Glass effect
> ```
>
> First impression from the user: the terminal panes "instantly looked better
> and glassier". `hyprland/config/hyprglass.lua` needed no edit — it was already
> written and guarded, and started applying the moment the plugin loaded.
>
> **What this ticket still owes**: hyprglaze (the ambient background) is not
> installed and may not be needed at all — the animated background is a
> Quickshell shader and has been the whole time. Decide whether to drop that
> half of the ticket rather than installing a second plugin to do a job that is
> already done. The performance criteria below are also unmeasured now that the
> plugin is actually running; blur is the #1 cost lever on this iGPU.
>
> **Before this**: `hyprctl plugin list` returned "no plugins loaded" and
> `~/.local/share/hyprpm` did not exist, so the whole of `hyprglass.lua` had
> been returning at its own nil-guard since it was written on 2026-08-15 — the
> guard doing its job, with nothing in the repo saying so. Every glass surface
> on screen was, and inside the grid still is, Quickshell-side.

**How it was installed — hyprpm needs sudo, so this is a user-run sequence**
(verified against the plugin's README, <https://github.com/hyprnux/hyprglass>):

```bash
hyprpm update                                        # headers for the RUNNING Hyprland
hyprpm add https://github.com/hyprnux/hyprglass
hyprpm enable hyprglass
hyprpm reload
```

**Then verify it actually loaded** — this is the whole point, and the step that
was missed last time. Note the two different tools: `hyprpm` is the plugin
*manager* and does the install, `hyprctl` asks the *running compositor* what it
actually has. `hyprpm list` only reports the manager's own bookkeeping, and the
two disagreeing is exactly the failure mode this ticket recorded:

```bash
hyprctl plugin list     # must name hyprglass; "no plugins loaded" means it did not
```

Notes, in the order they are likely to bite:

- **Each hyprglass release targets one Hyprland API version.** This box is
  **0.56.2**. If the build or load complains about a version/hash mismatch, the
  documented escape is `HYPRGLASS_SKIP_VERSION_CHECK=1` — but it has to be in
  **Hyprland's own environment**, not the shell you type in, so it goes in the
  compositor's env, not in front of the command.
- **`hyprland/config/hyprglass.lua` is already written and already guarded**
  (`if not hl.plugin or not hl.plugin.hyprglass then return end`, which matches
  the pattern the plugin's README asks for). Nothing needs editing — the moment
  the plugin loads, that file starts applying. A `hyprctl reload` after is
  enough.
- **Wind the blur back if the shell drops frames.** That file sets
  `blur_strength = 3.0` with `blur_iterations = 3`, above the plugin's own
  2.0/3 defaults, on an Iris Plus 640 driving 1440p. The two multiply into the
  real cost and blur is the #1 lever in CLAUDE.md's optimisation order.
- **It will not glass the util menu's rows**, and that is not a fault to chase.
  hyprglass works per SURFACE; the whole util page lives inside the single
  `nuc-tv-shell-grid` layer surface, which `hyprglass.lua` deliberately
  excludes (glassing it would frost the entire screen). What it *will* glass:
  the selector bar's pill, the ws4 dock, Rofi, the terminal panes, and app
  windows — which is what T-025 benefits from.

**Description**: Install and configure the Hyprland plugin stack for the visual identity. The glass material is handled by **hyprglass** (compositor-level blur/refraction/diffraction on transparent windows) and the animated background by **hyprglaze**. This replaces custom QML shaders for these effects — the compositor handles it, Quickshell just needs transparent surfaces.

**What to do**:
- Install **hyprglass** (`https://github.com/hyprnux/hyprglass`):
  - Follow repo install instructions (likely Hyprland plugin or AUR)
  - Configure: blur radius, refraction strength, diffraction/ribbed effect
  - Ensure it applies to Quickshell's layer-shell surfaces (tiles, selector bar)
  - Quickshell surfaces must be transparent (semi-transparent backgrounds) so hyprglass can apply blur/refraction to what's behind them
  - Tune for the aesthetic: dark tint, subtle ribbed distortion, soft edges
- Install **hyprglaze** (`https://github.com/slastra/hyprglaze`):
  - Write a simple ambient background shader: slow-drifting noise in dark khaki/green tones on near-black
  - This replaces a static wallpaper — the background is alive with faint smoke/fog movement
  - Configure live reload so you can tweak without restarting
  - Keep the shader SIMPLE for performance (slow noise drift, no particles, no multi-pass)
- Install **hypr-shader-preview** (`https://github.com/h-banii/hypr-shader-preview`):
  - Use this to test shaders in a browser before deploying to the NUC
- Update Quickshell surfaces:
  - Tiles: semi-transparent dark background (rgba, not solid) so hyprglass blur shows through
  - Selector bar: same treatment
  - The "glass" look comes from hyprglass processing these transparent surfaces, not from QML shaders
- Profile the combination: hyprglass + hyprglaze + Quickshell overlay running simultaneously

**Acceptance criteria**:
- [ ] Tiles have visible frosted glass effect (blur/refraction of background visible through them)
- [ ] Ribbed/diffraction distortion is subtle but noticeable
- [ ] Selector bar has the same glass treatment
- [ ] Animated background shows slow-drifting dark smoke/fog
- [ ] Glass effect tinted correctly with palette colors
- [ ] All three layers (background + glass + Quickshell) running simultaneously at 60fps
- [ ] Idle GPU usage with full stack: < 20%
- [ ] hyprglass parameters (blur, refraction) are tunable without rebuild

**Tests**:
```bash
# Verify plugins loaded
hyprctl plugins list
# Should show hyprglass

# Verify glass effect (manual):
# Quickshell tiles should show blurred/refracted background through them
# Move content behind tiles — blur should be visible

# Verify animated background
# Background should show subtle slow movement (not static)

# Performance — idle
intel_gpu_top &
sleep 30
kill %1
# GPU usage should be < 20%

# Performance — navigation
intel_gpu_top &
# Navigate tiles rapidly for 30s
kill %1
# GPU usage should stay reasonable, no frame drops

# Performance — all layers stacked
# hyprglass + hyprglaze + Quickshell visible
# Should maintain 60fps
```

**Dependencies**: T-012

---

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

### [U] T-045: Util menu — make every action actually work

> **UAT.** The known-broken things were fixed: every `settings.sh get` returns
> live JSON, `hyprctl keyword` was replaced with `hyprctl eval` (the former
> answers "keyword can't work with non-legacy parsers" and exits 0, so every
> System and Display write had silently never applied), and the two-press
> arm/confirm gate works — exercised directly on 2026-08-16. What is left is
> the couch test: sit down and try each section.

**Description**: Several util actions are dead or double-fire. Fix them, and
prove each one from a terminal before believing the UI.

**Built and hardware-verified 2026-08-16** (commit `3d10322`). All eight bugs
below are fixed, plus a ninth found on the way that was bigger than any of
them: **`hyprctl keyword` does not work on this build** — it answers "keyword
can't work with non-legacy parsers. Use eval." and exits 0, so the entire
System section and all of Display had never applied anything. Now
`hyprctl eval 'hl.config({...})'`, each verified against `hyprctl getoption`.

**Still open, and only the user can close it**: `reboot`, `poweroff` and
`logout` are deliberately untested — the user is verifying those by hand.
`logout` was corrected to `hl.dsp.exit()`; the `hyprctl dispatch exit` form
provably does nothing (it evaluates as `hl.dispatch(nil)`).

**The bugs, in severity order**:

1. **The confirm gate can never be satisfied — the whole Power section is
   dead.** `handleKey()` starts with `armed = ""` on *every* keypress, then
   calls `activateRow()`, which arms on `armed !== r.action`. So the second
   Enter clears the arm before re-checking it and just re-arms. Reboot, Shut
   down and Log out can be pressed forever and never fire. Fix by clearing
   `armed` on *navigation* keys only, never on the activate key, and give the
   armed state a timeout so it does not stay hot indefinitely.

2. **"Reload shell" is a documented no-op.** `do_system reload-shell` runs
   `touch .../shell.qml`, and `CLAUDE.md` records that touch does **not** reload
   Quickshell — it logs "Ignoring file change with unchanged content". Replace
   it with the IPC call (`nav reload` was added to `shell.qml`'s IPC handler on
   2026-08-16, currently uncommitted) or a real restart, and see T-046 which
   needs the same primitive.

3. **Wallpaper actions apply twice.** `act()` cycles the value in QML *and*
   calls `nav.saveConfig()`, then falls through and runs
   `settings.sh do wallpaper <action>`, whose python cycles the same value again
   and rewrites `config.json`. The reply is then fed back through
   `nav.setBackground()`. So one press of "Plate / Pattern" advances two steps,
   and `saveConfig()` + the script both write the file while `FileView`
   `watchChanges` is watching it. **Pick one owner.** The QML path is the live
   one (it updates the shader instantly), so make the wallpaper section skip the
   backend `do` entirely and let `saveConfig()` be the only writer.

4. **One shared `Process` means a background refresh kills an in-flight
   action.** `getProc` serves both `get` and `do`, and the 5-second refresh
   `Timer` sets `getProc.running = false` to restart it. A bluetooth scan blocks
   for 8s (`bluetoothctl --timeout 8 scan on`), so the timer reliably kills it
   mid-scan and the row sits on "scanning…" until something else answers. Use a
   separate `Process` for actions, and suspend the poll while one is in flight.

5. **First press of "Corner rounding" jumps to 0.** Steps are `[0, 8, 16, 24]`
   and the live value is `18` (from `decorations.lua`), so `indexOf` returns -1
   and the cycle starts from the beginning. Snap to the nearest step first, the
   way the wallpaper cycles already do.

6. **"Window gaps" shows the raw hyprland css string** — `0 0 0 0`. Format it.

7. **`logout` is unverified.** `do_power logout` was changed (uncommitted) from
   `hyprctl dispatch "hl.dsp.exit()"` to `hyprctl dispatch exit`. `CLAUDE.md`
   rule 7 says the string dispatch form silently no-ops on this Lua build, but
   that was established for `workspace N`, not for `exit`. **Verify which form
   actually exits, and do it last** — it kills the session, terminals included.

8. **Wi-Fi cannot connect to an unsaved secured network.** `do_network connect`
   falls through to `nmcli device wifi connect <ssid>` with no password, which
   fails silently; `connect-with-password` exists but reads `${5:-}` while
   `act()` only ever passes four arguments, so it is unreachable. Either wire up
   an on-screen keyboard or make the row say plainly that the network must be
   saved first — a button that silently does nothing is worse than an absent one.

**Acceptance criteria**:
- [ ] Every row in every section either performs its action or is visibly inert
- [ ] Power: two presses of Reboot reboots; one press does not
- [ ] "Reload shell" visibly reloads Quickshell (bar and grid re-materialise)
- [ ] One press of any wallpaper cycle advances exactly **one** step
- [ ] A bluetooth scan completes and lists devices; the 5s poll does not kill it
- [ ] Corner rounding cycles 18 → 24 → 0 → 8 → 16, not 18 → 0
- [ ] Window gaps renders as a number
- [ ] `logout` is either confirmed working or removed, not left ambiguous
- [ ] No `config.json` write races — the file is only ever written by one path

**Tests**:
```bash
# Backend, from a terminal, before touching the UI:
for s in audio network bluetooth vpn display system power wallpaper; do
  echo "--- $s"; ./system/settings.sh get $s; done

# Wallpaper single-step: read, act once, read again
./system/settings.sh get wallpaper | python3 -c "import json,sys;print(json.load(sys.stdin)['variant'])"

# Then drive the real page — arrow keys via IPC, per CLAUDE.md, and screenshot.
# Do NOT trust the IPC alone: it bypasses the keyboard grab entirely, so a
# passing IPC run does not prove the remote works. Ask the user to press a key.
```

**Dependencies**: none

---

### [-] T-046: Util menu — Power / Reboot / Reload Quickshell action row

> **NOT DOING — built 2026-08-16 and rejected on sight.** The user's words, on
> seeing it running: "these buttons aren't cool i don't like them, remove and
> continue". Reverted the same minute; nothing of it remains in the tree.
>
> It was built to the spec below and worked — three glass pills on the shared
> reveal curve, `column = -1` as a third nav position, arrow navigation in and
> back out to the bar, the two-press arm/confirm with the armed state changing
> HUE rather than brightness, and the cursor published through `nav.utilCursor`
> so a headless check could see which destructive row was focused. The
> navigation was verified by IPC (arrows only, never an activate key). So the
> objection is to the IDEA of a button strip up there, not to an implementation
> detail — do not rebuild it in a different style hoping that lands better.
>
> **The Power section in the category list is unaffected** and is still the way
> to reboot or shut down. `system/reload-shell.sh` already existed and is still
> wired to the System section's "Reload shell" row; it was never part of this.
>
> Second UI element the user has rejected in one session (the T-024 VPN dot was
> the other). Both were additions to a surface that was already finished. Worth
> taking as a signal before adding a third.


**Description**: The user's request, 2026-08-16: a row of **Power, Reboot and
Reload Quickshell** buttons along the top of the util page. These are the three
things wanted most often from the couch and they are currently buried nine rows
down a category list (and Power is dead — T-045).

**What to do**:
- A horizontal row of three glass pills across the top of the util content area,
  above the category column and the controls panel, on `Theme.contentTopPx()`.
- Same material language as everything else: `LiquidGlass` pills over the shared
  backdrop, `Mercury` as the selection body, `GlassReveal` droplet materialise
  with the row staggered *before* the categories. Do not invent a new focus
  treatment — a hard ring competing with the mercury is exactly what was removed
  from the bar (see `STATE.md`).
- Navigation: the row is a third column position. Up from the top of the
  category column enters the action row; Up from the action row hands back to
  the selector bar (currently that is what the category column does). Left/Right
  move along the row.
- **Every one of these is destructive**, so all three take the same
  two-press arm/confirm as the Power section, and the arm must actually work —
  land T-045 first or fix the arm here.
- Reboot and Shut down reuse `settings.sh do power`. "Reload Quickshell" needs a
  real reload, not `touch` — the `nav reload` IPC handler, or
  `pkill -x quickshell; setsid quickshell &`. Note that a config reload does
  **not** re-apply layer-surface creation properties; only a restart does.
- The Power section in the category list stays. This is a shortcut, not a move.

**Acceptance criteria**:
- [ ] Three pills across the top, in the shell's glass language, materialising
      on the shared reveal curve
- [ ] Arrow navigation reaches them and hands back to the bar above
- [ ] Each requires two presses and shows an armed state
- [ ] Reboot reboots; Power shuts down; Reload Quickshell brings the shell back
      with its layer surfaces mapped (`hyprctl layers | grep nuc-tv-shell-bar`)
- [ ] They do not overlap the terminal panes' top edge on other workspaces
- [ ] **Verified from the physical remote**, not only over IPC — grep the
      quickshell log for `RII-KEY-DETECTED`

**Dependencies**: T-045 (the arm/confirm fix)

---

### [U] T-048: Network and Bluetooth as usable lists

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

## Phase 7: Stretch Goals (Future)

