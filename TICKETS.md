# NUC TV Shell — Tickets

All tickets reference `CLAUDE.md` for the design spec.

**Status corrected 2026-08-13 evening** — checkboxes below were badly stale (most of Phase 2-4 was actually built and partly hardware-verified but still showed `[ ]`). See `CONTEXT.md` §2 for the full reasoning/evidence behind each status change, §3 for a ticket-numbering hazard (numbers have been informally reused across renumbering passes — always match by title, not bare number), and §6 for tonight's prioritized task list. **Read `CONTEXT.md` before starting any ticket.**

## Ticket Management

Each ticket has a status marker. Update this file as you work:
- `[ ]` — not started
- `[~]` — in progress
- `[x]` — complete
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

## Phase 0: Project & System Foundation

### [x] T-001: Repo & directory structure

**Description**: Initialise the git repo with the project skeleton. No functional code — just the directory tree, placeholder files, and config scaffolds so all future tickets have a home.

**What to do**:
- Create the repo at `~/nuc-tv-shell`
- Create the full directory tree per CLAUDE.md's Quickshell/QML Structure section
- Create `system/packages.txt` listing every package (hyprland, quickshell-git, kodi, mixxx, nicotine+, steam, chromium, foot, wofi, pipewire, wireplumber, brightnessctl, playerctl, nordvpn-bin)
- Create `system/setup.sh` as a stub that echoes install steps
- Create placeholder QML files (empty with a root `Item {}`)
- Create `quickshell/config.json` with the workspace/tile schema (names, icons, commands — values can be placeholders)
- Init git, make first commit

**Files created**:
```
nuc-tv-shell/
  CLAUDE.md                        # copy from kodisetup/CLAUDE.md
  hyprland/
    hyprland.conf                  # empty placeholder
  quickshell/
    shell.qml
    components/
      SelectorBar.qml
      ContentGrid.qml
      Tile.qml
      FocusIndicator.qml
      SmokeTransition.qml
      GlassSurface.qml
      LiquidSlider.qml
      AudioOutputSelector.qml
      NavigationController.qml
    workspaces/
      MediaWorkspace.qml
      DJWorkspace.qml
      UtilWorkspace.qml
      GamingWorkspace.qml
      TerminalWorkspace.qml
      PCWorkspace.qml
    shaders/
      smoke.frag
      metaball.frag
      glass.frag
      glow.frag
    config.json
  vpn/
    nord-monitor.sh
  system/
    packages.txt
    setup.sh
    terminal-layout.sh
    autologin.conf
```

**Acceptance criteria**:
- [x] Repo initialised with `.git`
- [x] All directories and placeholder files exist
- [x] `packages.txt` contains complete package list
- [x] `config.json` has valid JSON with workspace/tile schema
- [x] First commit made with message "T-001: project skeleton"

**Done 2026-08-13.** One deviation from the file list above: `hyprland/hyprland.conf` became `hyprland/hyprland.lua`, since the real Hyprland install on this machine (0.56.2) confirmed uses the Lua config format, not Hyprlang `.conf`.

**Tests**:
```bash
# Verify structure
find ~/nuc-tv-shell -type f | sort
# Should list all files above

# Verify packages list is complete
wc -l system/packages.txt
# Should be 15+ packages

# Verify config.json is valid
python3 -c "import json; json.load(open('quickshell/config.json'))"

# Verify git
git log --oneline
# Should show initial commit
```

**Dependencies**: None

---

### [~] T-002: CachyOS base install script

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

### [~] T-003: NordVPN setup & configuration

**Description**: Install and configure NordVPN so the NUC always connects to a UK VPN node on boot with a kill switch that blocks all traffic if the tunnel drops. NordVPN handles connection management, kill switch, and DNS natively via its CLI.

**Status 2026-08-13**: written as `vpn/setup-nordvpn.sh` (the separate-script option). Handles install/enable/group-add/config unattended; stops and prints instructions at `nordvpn login` since that's an interactive browser OAuth flow that can't be scripted. Not yet run — needs you present for the login step.

**What to do**:
- Add NordVPN setup commands to `system/setup.sh` (or a separate `vpn/setup-nordvpn.sh`)
- Install `nordvpn-bin` from AUR
- Enable `nordvpnd.service`
- Add current user to `nordvpn` group (`sudo usermod -aG nordvpn $USER`)
- Configure NordVPN:
  ```bash
  nordvpn set technology nordlynx
  nordvpn set autoconnect on uk
  nordvpn set killswitch on
  nordvpn set dns 103.86.96.100
  ```
- Note: `nordvpn login` requires interactive browser auth — document this as a manual step
- Document the manual login step clearly in script output

**Acceptance criteria**:
- [ ] `nordvpn` CLI is installed and `nordvpnd` service is running
- [ ] `nordvpn settings` shows: Technology=NordLynx, Auto-connect=enabled (United Kingdom), Kill Switch=enabled
- [ ] After reboot, `nordvpn status` shows "Connected" to a UK server within 30s of boot
- [ ] `curl -s ifconfig.me` returns a UK IP (verify with `curl -s ipinfo.io | jq .country` = "GB")
- [ ] Kill switch works: `nordvpn disconnect` then `curl -s --max-time 5 ifconfig.me` times out
- [ ] `nordvpn connect uk` restores connectivity

**Tests**:
```bash
# Verify installation
which nordvpn
systemctl is-active nordvpnd

# Verify settings
nordvpn settings | grep -E "Technology|Auto-connect|Kill Switch|DNS"
# Expected:
# Technology: NordLynx
# Auto-connect: enabled (United Kingdom)
# Kill Switch: enabled
# DNS: 103.86.96.100

# Verify connection
nordvpn status | grep "Status: Connected"
nordvpn status | grep "Country: United Kingdom"

# Verify UK IP
curl -s ipinfo.io | python3 -c "import sys,json; d=json.load(sys.stdin); assert d['country']=='GB', f'Not UK: {d[\"country\"]}'; print('OK: UK IP')"

# Test kill switch
nordvpn disconnect
timeout 5 curl -s ifconfig.me && echo "FAIL: traffic leaked" || echo "OK: kill switch active"
nordvpn connect uk
sleep 5
curl -s ifconfig.me && echo "OK: reconnected" || echo "FAIL: no connection"

# Reboot test (manual)
sudo reboot
# After boot:
nordvpn status | grep "Status: Connected"
```

**Dependencies**: T-002

---

### [~] T-004: VPN quality monitoring & auto-rotate daemon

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

### [x] T-006: Hyprland base configuration

**Description**: Create a minimal working Hyprland config for the NUC. This is the foundation that everything else builds on. Includes monitor setup, input configuration for the Rii i8, 6 workspaces, and temporary dev keybinds.

**IMPORTANT**: Hyprland may have moved to Lua-based config. The FIRST thing to do in this ticket is check `hyprland --version` and consult the current Hyprland docs/wiki to determine the correct config format. All examples in CLAUDE.md use the old Hyprlang format and may need rewriting.

**What to do**:
- Check Hyprland version and config format
- Write `hyprland/hyprland.conf` (or `.lua`):
  - Monitor: `monitor=,preferred,auto,1` (auto-detect, native res)
  - Input section: keyboard (UK layout if needed), touchpad sensitivity for Rii i8
  - Define 6 workspaces (named if supported: Media, DJ, Util, Gaming, Terminal, PC)
  - Temporary dev keybinds: `Super+1` through `Super+6` for workspace switching (removed in T-020)
  - `Super+Q` to close active window
  - `Super+Return` to open terminal (foot)
  - Autostart: `exec-once = quickshell` (commented out until T-009)
  - Gaps: 0 (fullscreen TV feel, no wasted pixels)
  - Borders: minimal
  - Animations: disable or minimal (Quickshell handles visual transitions)
- Update CLAUDE.md if config format has changed

**Acceptance criteria**:
- [x] Hyprland starts without errors on the NUC — `hyprctl configerrors` clean
      (re-confirmed 2026-08-14 after the display change)
- [x] TV displays at correct resolution (1080p or native) — **native 4K@60**.
      `hyprctl monitors` committed mode `3840x2160@60.00000` as of 2026-08-14.
      Sat at @30 for days; root cause was the TV's HDMI 3 being an
      HDMI-1.4-only input, fixed by moving the cable to HDMI 1. Full write-up
      in `hyprland/config/monitors.lua`.
- [x] Rii i8 keyboard input works (type in a terminal) — user-confirmed
      on-hardware; `hyprctl devices` shows it as `mini-keyboard`, `us` layout
- [x] Rii i8 touchpad moves the cursor — works; `sensitivity = 1.0` needed.
      NB: a later "touchpad dead" scare was traced to hardware (battery/RF),
      not config — see CONTEXT.md before chasing it again
- [x] Can switch between 6 workspaces with Super+1-6 — user-confirmed; all 6
      exist and are persistent per `hyprctl workspaces`
- [x] `Super+Return` opens a terminal — user-confirmed. NB: terminal is now
      **kitty**, not foot (switched during T-008); `$TERMINAL` in
      `variables.lua` is the single source of truth
- [x] `Super+Q` closes active window — user-confirmed
- [x] No visual glitches or rendering issues — user-confirmed at the TV

**Tests**:
```bash
# Verify Hyprland running
hyprctl version
hyprctl monitors
# Should show the TV at correct resolution

# Verify workspaces exist
hyprctl workspaces
# Should list workspaces 1-6

# Verify input
hyprctl devices
# Should list Rii i8 keyboard and touchpad

# Verify keybinds work (manual)
# Super+1 through Super+6 — workspace switches
# Super+Return — terminal opens
# Super+Q — terminal closes

# Check for errors in log
journalctl --user -u hyprland --no-pager | grep -i error
```

**Dependencies**: T-002

---

### [~] T-007: Hyprland window rules

**Description**: Add window rules that force specific apps to their designated workspaces and make them fullscreen. This ensures that when Quickshell launches an app, it appears in the right place.

**What to do**:
- Add window rules to Hyprland config (verify syntax against current Hyprland version):
  - Kodi (`class:kodi`) -> workspace 1, fullscreen
  - Mixxx (`class:mixxx`) -> workspace 2, fullscreen
  - Nicotine+ (`class:nicotine`) -> workspace 2, fullscreen
  - Steam (`class:steam`) -> workspace 4, fullscreen
  - Chromium kiosk windows -> workspace 1, fullscreen (match by title or `--app` class)
- Find the correct window class/title for each app:
  - Launch each app manually
  - Use `hyprctl clients` to get class and title
  - Write rules that match accurately
- Document the actual class/title values found in a comment in the config

**⚠ MAJOR FINDING — the "and make them fullscreen" half of this ticket cannot be
done with window rules at all on this build** (Hyprland 0.56.2, Lua config).
Tested on-hardware 2026-08-14 against throwaway kitty windows with distinct
titles. Eight spellings — `fullscreen_state` as `2` / `"2 2"` / `{2,2}` /
`{internal=2,client=2}`, plus `fullscreenstate`, `fullscreen = true`,
`maximize = true`, `state = "fullscreen"` — were **all silently ignored**, with
`hyprctl configerrors` clean every time. The autogenerated stub
`/usr/share/hypr/stubs/hl.meta.lua` documents only `enabled`/`match`/`name` on
`HL.WindowRuleSpec` and doesn't enumerate rule properties, so unknown keys are
accepted and dropped. `workspace`, `float` and `center` **do** work, so the rule
mechanism is fine — fullscreen specifically isn't wired up.

**This invalidates an earlier claim in this ticket.** Kodi's fullscreen was
credited to a `fullscreen_state = 2` rule; it was actually entirely due to
`kodi -fs`. The rule never did anything. All dead fullscreen properties have
been stripped from `windowrules.lua` and replaced with a header explaining why,
so they don't get re-added.

**App launch flags are NOT sufficient either — `--kiosk` does not fullscreen.**
Verified 2026-08-14: a `--kiosk` YouTube TV window came up **tiled at 3838x1858**
under the bar with `fullscreen: 0`, losing 300px of a 4K panel. The assumption
that `--kiosk` was enough was wrong.

**What actually works: the dispatcher.** Confirmed live on that same window —
`hl.dsp.window.fullscreen()` took it straight to `fullscreen: 2`, `3840x2160`.
So fullscreen is now applied imperatively in new `hyprland/config/fullscreen.lua`,
on the `window.open` event, matching `win.class` against a pattern list.

Two guards in that handler, both load-bearing:
- **Skip floating windows.** Nicotine+'s "Setup Assistant" and Mixxx's "Choose
  music library directory" share their parent's class; fullscreening a first-run
  dialog would strand the user with no way to complete it from the couch.
  Verified: Setup Assistant stayed floating at 720x450.
- **Skip already-fullscreen windows**, so `kodi -fs` winning the race isn't
  toggled back off.

| App | Mechanism | Status |
|---|---|---|
| Kodi | `kodi -fs` + handler as backstop | ✅ verified 3840x2160 on ws1 |
| Chromium kiosks | `fullscreen.lua` handler (`--kiosk` alone is NOT enough) | ✅ verified 3840x2160 on ws1 |
| Mixxx | `mixxx --full-screen` + handler | ⛔ blocked on first-run, see below |
| Steam | `steam -bigpicture` | unverified |

**Class discovery status** (2026-08-14):
- **Kodi — CONFIRMED live**: `class == initialClass == "Kodi"`, native Wayland
  (`xwayland: false`). Existing `^([Kk]odi.*)$` matches correctly.
- **Mixxx — CONFIRMED live, and it uses TWO classes.** Main window is
  `org.mixxx.Mixxx` (title `Mixxx`); its dialogs are lowercase **`mixxx`**
  (e.g. `Choose music library directory`). The existing alternation
  `^(org\.mixxx\.Mixxx|mixxx)$` happens to cover both — verified, not assumed.
  Workspace rule confirmed working (landed on ws2); the modal float rule also
  confirmed working (dialog came up `floating: true`).
- **Nicotine+ / Steam — still INFERRED**, from `org.nicotine_plus.Nicotine.desktop`
  and `steam.desktop`. Each needs one live launch + `hyprctl clients`.
- **Chromium kiosk — INFERRED.** `--app=URL` produces `chrome-<host>-Default`;
  patterns match that shape but are unverified on this build.

**⛔ BLOCKED ON THE USER — Mixxx has never completed first-run setup.** Every
launch comes up on the *"Choose music library directory"* wizard, and Mixxx will
not apply `--full-screen` until that's dismissed. `~/.mixxx/` exists but holds no
config. Someone needs to point Mixxx at a music directory once, interactively;
until then the Mixxx fullscreen criterion cannot be verified either way.

**Acceptance criteria**:
- [x] Kodi launched from any workspace appears on workspace 1 fullscreen —
      **VERIFIED on-hardware 2026-08-14.** Launched deliberately from workspace
      7; `hyprctl clients` reported `class=Kodi, workspace=1, fullscreen=2,
      size=[3840,2160], floating=False`. Checked via the external effect, not
      application logs. NB: the fullscreen comes from `kodi -fs`, not from a
      window rule — the earlier attribution to `fullscreen_state = 2` was wrong.
- [x] `chromium --kiosk --app=https://www.youtube.com/tv` appears on workspace 1
      fullscreen — **VERIFIED on-hardware 2026-08-14.** Class confirmed live as
      `chrome-www.youtube.com__tv-Default`, which the existing pattern matches.
      Launched fresh after wiring up `fullscreen.lua`: `ws=1, fullscreen=2,
      size=[3840,2160]`. Before the handler existed the same launch produced
      `fullscreen=0, size=[3838,1858]`, so this criterion was genuinely failing
      and is now genuinely passing.
- [x] Nicotine+ class confirmed live — `org.nicotine_plus.Nicotine`, matching the
      existing rule; lands on ws2. Its "Setup Assistant" dialog shares that class
      and correctly stays floating (720x450). NB: Nicotine+ has **also** never
      completed first-run setup. Deliberately NOT added to `fullscreen.lua`'s
      pattern list — it's a utility app, not a 10-foot one.
- [~] Mixxx appears on workspace 2 fullscreen — **workspace placement VERIFIED**
      (landed on ws2, both classes confirmed live). **Fullscreen BLOCKED**: Mixxx
      is stuck on its first-run library wizard and won't fullscreen until that's
      completed interactively. `apps/launch-mixxx.sh` with `--full-screen` is in
      place and ready to verify once first-run is done.
- [ ] Steam appears on workspace 4 fullscreen — workspace rule written, classes
      still unverified. Relies on `steam -bigpicture` self-fullscreening; the
      dead fullscreen rules have been removed.
- [ ] Apps stay fullscreen (no title bars, no gaps)
- [ ] Rules don't interfere with each other or catch wrong windows

**Tests**:
```bash
# For each app, launch and verify placement:

# Kodi
# NOTE: this build's Lua config needs the `hl.dsp.*` expression form.
# Plain `hyprctl dispatch workspace 3` returns "ok" and does NOTHING.
hyprctl dispatch "hl.dsp.focus({workspace = 3})"  # start on wrong workspace
kodi &
sleep 3
hyprctl clients | grep -A5 "kodi"
# Should show workspace: 1, fullscreen: 1

# YouTube kiosk
chromium --kiosk --app=https://www.youtube.com/tv &
sleep 5
hyprctl clients | grep -A5 -i "youtube"
# Should show workspace: 1, fullscreen: 1

# Mixxx
mixxx &
sleep 3
hyprctl clients | grep -A5 "mixxx"
# Should show workspace: 2, fullscreen: 1

# Steam
steam &
sleep 10
hyprctl clients | grep -A5 "steam"
# Should show workspace: 4, fullscreen: 1

# Clean up
killall kodi chromium mixxx steam 2>/dev/null
```

**Dependencies**: T-006

---

### [x] T-008: Terminal workspace layout (Hyprland)

**Description**: Create a script that spawns the 3-pane terminal layout on workspace 5: left half for AI (Claude Code), right top quarter and right bottom quarter for user terminals. Uses Hyprland's IPC to position windows.

**What to do**:
- Write `system/terminal-layout.sh`:
  - Switch to workspace 5
  - Launch foot (or kitty) — this becomes the left master pane
  - Launch a second foot — Hyprland tiles it to the right
  - Launch a third foot — Hyprland stacks it with the second, creating the quarter layout
  - Use `hyprctl dispatch` to ensure correct sizing if auto-tiling doesn't produce the right layout:
    - Left pane: 50% width, 100% height
    - Right top: 50% width, 50% height
    - Right bottom: 50% width, 50% height
  - Left terminal always launches Claude Code (decided 2026-08-13 — not optional, not a plain shell)
- Make the script idempotent: check if terminals already exist on ws5 before launching new ones

**Acceptance criteria**:
- [ ] Running the script creates exactly 3 terminal windows on workspace 5
- [ ] Layout is: left half | right top quarter / right bottom quarter
- [ ] Left terminal is visually larger (half screen)
- [ ] Running the script again when terminals exist does NOT create duplicates
- [ ] Closing one terminal and re-running the script restores the layout
- [ ] All three terminals are functional (can type commands)

**Tests**:
```bash
# Clean slate
hyprctl dispatch "hl.dsp.focus({workspace = 5})"
# Kill any existing terminals on ws5.
# NOTE: do NOT use `hyprctl dispatch closewindow address:$addr` here — on this
# build the address-targeted close silently closes only the FOCUSED window and
# returns "ok" regardless. Kill by pid instead.
for pid in $(hyprctl clients -j | jq -r '.[] | select(.workspace.id==5) | .pid'); do
  kill "$pid"
done

# Run the script
bash system/terminal-layout.sh

# Verify 3 windows on workspace 5
COUNT=$(hyprctl clients -j | jq '[.[] | select(.workspace.id==5)] | length')
echo "Windows on ws5: $COUNT"
[ "$COUNT" -eq 3 ] && echo "OK" || echo "FAIL: expected 3"

# Verify layout (check sizes)
hyprctl clients -j | jq '.[] | select(.workspace.id==5) | {class, size, at}'
# Left terminal should be ~960x1080 at 0,0
# Right top should be ~960x540 at 960,0
# Right bottom should be ~960x540 at 960,540

# Idempotency test
bash system/terminal-layout.sh
COUNT=$(hyprctl clients -j | jq '[.[] | select(.workspace.id==5)] | length')
echo "Windows after re-run: $COUNT"
[ "$COUNT" -eq 3 ] && echo "OK: idempotent" || echo "FAIL: duplicated"
```

**Dependencies**: T-006

---

## Phase 3: Quickshell Skeleton

### [x] T-009: Quickshell entry point & layer shell surface

**Description**: Get Quickshell running as a layer-shell surface on top of Hyprland. This is the "hello world" — a fullscreen dark surface that captures keyboard input. Proves the stack works before building any UI.

**What to do**:
- Write `quickshell/shell.qml`:
  - Import Quickshell modules (check Quickshell docs for current API)
  - Create a `PanelWindow` (or `LayerShellWindow` — verify against current Quickshell API)
  - Anchor to fill the entire screen
  - Set layer to `overlay` or `top` (must be above normal windows for workspaces 1-4)
  - Set background color to `#0A0A0A`
  - Enable keyboard interactivity (`keyboardFocus: true` or equivalent)
  - Add a `Keys.onPressed` handler that logs key events to console
- Uncomment the `exec-once = quickshell` line in Hyprland config
- Verify Quickshell starts automatically with Hyprland

**Acceptance criteria**:
- [ ] Quickshell launches automatically when Hyprland starts
- [ ] A dark (#0A0A0A) fullscreen surface covers the screen
- [ ] Pressing arrow keys logs events to Quickshell's stdout/journal
- [ ] Pressing other keys (letters, Enter, Escape) also logs
- [ ] The surface appears on top of any Hyprland windows
- [ ] Quickshell process stays running (no crash loops)

**Tests**:
```bash
# Verify Quickshell is running
pgrep -a quickshell

# Check for errors
journalctl --user -u quickshell --no-pager 2>/dev/null || \
  journalctl --user | grep -i quickshell | tail -20

# Verify layer shell surface exists
# (press keys and watch logs)
journalctl --user -f | grep -i "key"
# Press arrows, Enter, Escape — should see log output

# Verify it survives Hyprland reload
hyprctl reload
sleep 2
pgrep -a quickshell && echo "OK: still running" || echo "FAIL: crashed on reload"
```

**Dependencies**: T-006

---

### [x] T-010: Navigation state machine

**Description**: Implement the core three-state navigation model (SELECTOR / GRID / APP_RUNNING) that governs all keyboard input routing. No visual UI yet — this is pure logic with console logging. This is the brain of the entire TV interface.

**What to do**:
- Create `quickshell/components/NavigationController.qml` (or a JS module):
  - Property `state`: one of `"selector"`, `"grid"`, `"app_running"`
  - Property `activeWorkspace`: integer 1-6
  - Property `focusedTile`: integer (index within current workspace grid)
  - Property `gridColumns`: columns in current workspace grid (for row detection)
  - State transitions:
    - **SELECTOR**: Left/Right changes `activeWorkspace`, dispatches Hyprland workspace switch. Down -> GRID (set focusedTile to 0).
    - **GRID**: Left/Right/Up/Down navigates `focusedTile`. Up from top row (focusedTile < gridColumns) -> SELECTOR. Enter -> APP_RUNNING.
    - **APP_RUNNING**: Escape -> GRID. All other keys pass through.
  - Workspace switch uses Hyprland IPC. RESOLVED on-hardware: the classic
    string form (`Hyprland.dispatch("workspace", "N")` / `hyprctl dispatch
    workspace N`) silently fails on this Lua-configured build — it logs a WARN
    in Quickshell's Hyprland IPC log and never throws. Use the Lua dispatcher
    expression instead: `hl.dsp.focus({workspace = N})`.
  - Special cases: workspaces 5 (Terminal) and 6 (PC) skip GRID state — Down from SELECTOR goes directly to Hyprland windows (release keyboard grab)
  - Console log every state transition: `"STATE: selector -> grid (workspace 1, tile 0)"`
- Wire into `shell.qml` key handler

**Acceptance criteria**:
- [ ] Starting state is `selector` on workspace 1
- [ ] Left/Right in selector cycles through workspaces 1-6 (wraps or clamps — decide)
- [ ] Workspace switch triggers actual Hyprland workspace change (visible in `hyprctl activeworkspace`)
- [ ] Down from selector enters grid state
- [ ] Arrow keys in grid navigate tile index correctly (respects grid columns)
- [ ] Up from top row of grid returns to selector
- [ ] Enter in grid transitions to app_running
- [ ] Escape in app_running returns to grid
- [ ] Workspaces 5 and 6: down from selector releases keyboard to Hyprland
- [ ] All transitions logged to console

**Tests**:
```bash
# Watch logs while testing
journalctl --user -f | grep "STATE:"

# Test sequence (press these keys in order, verify log output):
# 1. Right, Right, Right — should see workspace changes: 1->2->3->4
# 2. Down — should see "selector -> grid"
# 3. Right, Right, Down — should see tile index changes
# 4. Up (enough times to reach top row) — should see "grid -> selector"
# 5. Down, Enter — should see "grid -> app_running"
# 6. Escape — should see "app_running -> grid"

# Verify Hyprland workspace actually changes
hyprctl activeworkspace
# Should match the activeWorkspace property after selector navigation

# Test workspace 5 (Terminal) special case
# Navigate to workspace 5 in selector, press Down
# Should release keyboard (no more key logs until returning to selector)
```

**Dependencies**: T-009

---

### [x] T-011: Selector bar — basic

**Description**: Render the workspace selector bar at the top of the screen. Functional only — plain dark background, text labels, highlight on active tab. No glass material or animations yet (those come in T-024).

**What to do**:
- Create `quickshell/components/SelectorBar.qml`:
  - A `PanelWindow` (layer-shell) anchored to the top of the screen
  - Height: 70px, full width
  - Background: `#1A1A18` (secondary surface color)
  - Layer: `overlay` (always on top)
  - Horizontal `Row` of 6 workspace labels: "Media", "DJ", "Util", "Gaming", "Terminal", "PC"
  - Each label is a `Text` element in warm white (`#F5F5F0`)
  - Active workspace label has khaki color (`#BDB76B`) and a simple underline rectangle
  - Labels evenly spaced across the bar width
  - Responds to `NavigationController.activeWorkspace` — highlight follows the active workspace
  - When in SELECTOR state, Left/Right visually moves the highlight
- Modify `shell.qml` to include the SelectorBar
- The selector bar must be visible on ALL workspaces (it's a persistent layer-shell surface)

**Acceptance criteria**:
- [ ] Bar renders at top of screen, 70px height, full width
- [ ] All 6 workspace names visible and readable
- [ ] Active workspace label is highlighted in khaki
- [ ] Navigating with Left/Right in selector state moves the highlight
- [ ] Bar is visible on all 6 workspaces (persists across workspace switches)
- [ ] Bar doesn't obscure content below (content grid should start below 70px)
- [ ] Text is readable on a TV from ~2-3m (font size appropriate)

**Tests**:
```bash
# Visual verification (manual):
# - Bar visible at top
# - Navigate Left/Right in selector, watch highlight move
# - Press Down to enter grid, switch workspaces from within — bar stays visible
# - Switch to each workspace (1-6) — bar always there

# Verify layer shell surface
# (Quickshell logs or hyprctl layers should show the bar surface)

# Verify bar height doesn't overlap content
# Launch a maximized terminal on ws6 (PC mode)
# Top of terminal should start at y=70, not y=0
```

**Dependencies**: T-010

---

### [x] T-012: Content grid — basic

**Description**: Render a grid of tiles below the selector bar, populated from `config.json`. Basic rounded rectangles with text labels — no glass material, no fancy focus animation. Just functional navigation.

**What to do**:
- Create `quickshell/components/ContentGrid.qml`:
  - Positioned below the selector bar (y: 70px, fills remaining screen)
  - Reads tile definitions from `config.json` for the current workspace
  - Renders tiles as `Rectangle` items: rounded corners (radius 16px), dark fill (`#1A1A18`), 1px border
  - Each tile shows: placeholder icon area + app name text below
  - Tile size: ~250x200px, arranged in a centered grid with gaps
  - Grid adapts to number of tiles (e.g., 4 tiles in a 2x2, 3 tiles in a row)
- Create `quickshell/components/Tile.qml`:
  - Individual tile component: rounded rect, icon placeholder (colored circle or square for now), label
  - Focused state: border color changes to khaki (`#BDB76B`), slight scale up (1.05x)
  - Unfocused: dim border (`#333333`), scale 1.0
- Populate `quickshell/config.json` with real data:
  ```json
  {
    "workspaces": [
      {
        "name": "Media",
        "tiles": [
          {"name": "Kodi", "icon": "kodi", "command": "kodi"},
          {"name": "YouTube", "icon": "youtube", "command": "chromium --kiosk --app=https://www.youtube.com/tv"},
          {"name": "Channel 4", "icon": "channel4", "command": "chromium --kiosk --app=https://www.channel4.com"},
          {"name": "Mubi", "icon": "mubi", "command": "chromium --kiosk --app=https://mubi.com"}
        ]
      },
      ...
    ]
  }
  ```
- Wire to NavigationController: focused tile index controls which tile has the focus visual
- No tiles rendered for workspaces 5 (Terminal) and 6 (PC)

**Acceptance criteria**:
- [ ] Tiles render for workspaces 1-4 with correct names from config
- [ ] No tiles on workspaces 5 and 6
- [ ] Arrow keys move focus between tiles (border color changes)
- [ ] Focus wraps or clamps at grid edges (decide — clamping is safer)
- [ ] Up from top row returns focus to selector bar
- [ ] Tiles are centered on screen and evenly spaced
- [ ] Tile text is readable on TV from couch distance
- [ ] Switching workspaces (via selector) updates the grid to show that workspace's tiles

**Tests**:
```bash
# Visual verification (manual):
# - Navigate to Media workspace: 4 tiles visible (Kodi, YouTube, Channel 4, Mubi)
# - Arrow keys move focus highlight between tiles
# - Navigate to DJ workspace: 3 tiles (Mixxx, Soulseek, RekordBox-alt)
# - Navigate to Util workspace: 3 tiles (Volume, Brightness, Audio Output)
# - Navigate to Gaming workspace: 1+ tile (Steam)
# - Navigate to Terminal workspace: no grid, just selector bar
# - Navigate to PC workspace: no grid, just selector bar

# Verify config.json is being read
cat quickshell/config.json | python3 -c "
import sys, json
d = json.load(sys.stdin)
for ws in d['workspaces']:
    print(f\"{ws['name']}: {len(ws['tiles'])} tiles\")
"
```

**Dependencies**: T-011

---

### [x] T-013: App launching & return

**Description**: Make tiles actually launch apps. Enter on a focused tile executes the command from config.json, transitions to APP_RUNNING state, releases keyboard so the app can use it. Escape (or app natural exit) returns to the grid.

**What to do**:
- In NavigationController, on Enter in GRID state:
  - Get the command from the focused tile's config
  - Execute it via `Qt.createProcess()` or equivalent Quickshell API (check docs)
  - Store the launched process/PID
  - Transition to APP_RUNNING state
  - Release keyboard grab on the layer-shell surface (so the app receives input)
  - Optionally hide the grid overlay (keep selector bar visible)
- On Escape in APP_RUNNING state:
  - Kill the launched process (send SIGTERM, then SIGKILL after timeout)
  - Transition back to GRID
  - Re-grab keyboard on the layer-shell surface
  - Re-show the grid overlay
- On natural app exit (process ends):
  - Detect via process signal/callback
  - Auto-transition back to GRID
  - Re-grab keyboard
- Edge case: if the launched app doesn't create a window within 10s, time out and return to GRID

**Acceptance criteria**:
- [ ] Enter on Kodi tile launches Kodi — Kodi appears fullscreen on workspace 1
- [ ] While Kodi is running, arrow keys work within Kodi (not consumed by Quickshell)
- [ ] Escape returns to grid — Kodi process is killed
- [ ] Enter on YouTube tile launches Chromium kiosk — YouTube TV interface appears
- [ ] YouTube TV arrow navigation works (not consumed by Quickshell)
- [ ] Escape closes Chromium and returns to grid
- [ ] If user closes an app from within (e.g., exits Kodi via its own menu), grid reappears automatically
- [ ] Rapid Enter/Escape doesn't crash or leave zombie processes

**Tests**:
```bash
# Test Kodi launch and return
# 1. Navigate to Media > Kodi tile
# 2. Press Enter — Kodi should launch fullscreen
# 3. Verify: hyprctl clients | grep kodi
# 4. Press Escape — Kodi should close, grid reappears
# 5. Verify: hyprctl clients | grep kodi (should be gone)
# 6. Verify: no zombie processes: ps aux | grep kodi

# Test Chromium kiosk
# 1. Navigate to Media > YouTube tile
# 2. Press Enter — Chromium kiosk opens youtube.com/tv
# 3. Arrow keys navigate YouTube (not the grid)
# 4. Escape — Chromium closes, grid reappears

# Test natural exit
# 1. Launch Kodi
# 2. Exit Kodi using Kodi's own shutdown option
# 3. Grid should reappear automatically

# Stress test
# Rapidly: Enter, wait 2s, Escape, Enter, wait 2s, Escape (repeat 5x)
# No crashes, no zombies, no leftover windows
ps aux | grep -E "kodi|chromium" | grep -v grep
# Should be empty after all apps closed
```

**Dependencies**: T-012, T-007

---

## Phase 4: Workspace-Specific Implementations

### [~] T-014: Media workspace

**Description**: Finalise the Media workspace — correct tiles, launch commands, and icons. Verify all 4 media apps work end-to-end through the TV shell.

**What to do**:
- Update `config.json` with verified launch commands:
  - Kodi: `kodi` (verify the correct binary name on CachyOS)
  - YouTube: `chromium --kiosk --app=https://www.youtube.com/tv --start-fullscreen --noerrdialogs --disable-infobars`
  - Channel 4: `chromium --kiosk --app=https://www.channel4.com --start-fullscreen --noerrdialogs --disable-infobars`
  - Mubi: `chromium --kiosk --app=https://mubi.com --start-fullscreen --noerrdialogs --disable-infobars`
- Source icons for each app (SVG or PNG):
  - Check system icon theme first (`/usr/share/icons/`)
  - If not available, find or create simple icons and bundle in `quickshell/icons/`
- Update Tile.qml to load icons from file path specified in config
- Test each app's user experience through the full flow

**Acceptance criteria**:
- [ ] All 4 tiles show correct icons and labels
- [ ] Kodi launches, is usable with arrow keys/remote, and returns cleanly
- [ ] YouTube TV interface loads, is navigable with arrows, and returns cleanly
- [ ] Channel 4 loads (may need touchpad for navigation — that's OK)
- [ ] Mubi loads (may need touchpad — that's OK)
- [ ] No Chromium address bar, toolbar, or UI visible in kiosk mode
- [ ] VPN is active during streaming (verify: `nordvpn status` while streaming)

**Tests**:
```bash
# Verify icons exist
for icon in $(python3 -c "
import json
ws = json.load(open('quickshell/config.json'))['workspaces'][0]
for t in ws['tiles']: print(t.get('icon_path', 'MISSING'))
"); do
  [ -f "$icon" ] && echo "OK: $icon" || echo "MISSING: $icon"
done

# Test each app through the UI (manual):
# Media > Kodi > Enter > use Kodi > Escape > verify grid returns
# Media > YouTube > Enter > navigate YouTube TV > Escape > verify
# Media > Channel 4 > Enter > verify loads > Escape > verify
# Media > Mubi > Enter > verify loads > Escape > verify

# Verify VPN during streaming
nordvpn status | grep "Status: Connected"
curl -s ipinfo.io | python3 -c "import sys,json; print(json.load(sys.stdin)['country'])"
# Should be "GB"
```

**Dependencies**: T-013

---

### [~] T-015: DJ workspace

**Description**: Set up the DJ workspace with Mixxx, Soulseek (Nicotine+), and research/add the best RekordBox alternative for Linux.

**What to do**:
- Research Linux RekordBox alternatives. Options:
  - Mixxx itself has library management — may be sufficient
  - Rekordcloud or similar tools
  - If nothing good: use a generic music library app (Strawberry, Quod Libet) or leave as "Music Library" with Mixxx's library mode
- Update `config.json` with DJ workspace tiles and commands:
  - Mixxx: `mixxx` (verify binary name)
  - Soulseek: `nicotine` (verify Nicotine+ binary name — might be `nicotine+` or `nicotine`)
  - Third app: whatever is decided
- Source/bundle icons
- Test audio: Mixxx must output through PipeWire correctly

**Acceptance criteria**:
- [ ] All DJ tiles show correct icons and labels
- [ ] Mixxx launches fullscreen, audio plays through PipeWire (test with a track)
- [ ] Nicotine+ launches and is usable (can search, browse)
- [ ] Third app launches (or is a sensible placeholder)
- [ ] Audio output is correct (HDMI to TV, or whatever is configured)
- [ ] Escape returns cleanly from each app

**Tests**:
```bash
# Verify audio stack
wpctl status | head -20
# Should show PipeWire running with sinks

# Test Mixxx audio (manual):
# Launch Mixxx > load a track > play > verify sound comes from TV

# Verify Nicotine+ binary
which nicotine || which nicotine+ || echo "MISSING: find correct binary name"

# Test through UI:
# DJ > Mixxx > Enter > use > Escape
# DJ > Soulseek > Enter > use > Escape
```

**Dependencies**: T-013

---

### [x] T-016: Util workspace — system controls

**Description**: Build the Util workspace with oversized, TV-friendly QML widgets for volume, brightness, and audio output. These are NOT app launches — they render directly in the Quickshell overlay. Also display VPN status from the monitoring daemon.

**What to do**:
- Create `quickshell/components/LiquidSlider.qml`:
  - Large horizontal slider (at least 400px wide, 80px tall)
  - Arrow-key controllable: Left decreases, Right increases (step: 5%)
  - Current value displayed as large text in center (e.g., "75%")
  - Visual: filled bar in khaki on dark background, rounded ends
  - Emits `valueChanged(newValue)` signal
- Create `quickshell/components/AudioOutputSelector.qml`:
  - Lists available PipeWire audio sinks (parse `wpctl status` or use PipeWire DBus API)
  - Each sink shown as a large selectable row
  - Up/Down to navigate, Enter to activate
  - Active sink highlighted with green indicator
  - Refreshes sink list on workspace entry
- Create `quickshell/workspaces/UtilWorkspace.qml`:
  - Layout: three control sections arranged vertically or in a grid
  - **Volume**: LiquidSlider bound to `wpctl set-volume @DEFAULT_AUDIO_SINK@`
  - **Brightness**: LiquidSlider bound to `brightnessctl set`
  - **Audio Output**: AudioOutputSelector
  - **VPN Status**: reads `/tmp/vpn-status.json`, displays:
    - Connection status (Connected/Disconnected) with green/red indicator
    - Server name and city
    - Latency
  - Navigation: Left/Right moves between control sections, Up/Down adjusts values within a section

**Acceptance criteria**:
- [ ] Volume slider is visible and large enough to read from couch
- [ ] Left/Right on volume slider changes actual system volume (verify with `wpctl get-volume @DEFAULT_AUDIO_SINK@`)
- [ ] Volume change is audible immediately
- [ ] Brightness slider changes screen brightness (verify with `brightnessctl get`)
- [ ] Audio output selector lists all available sinks
- [ ] Selecting a different sink switches audio output (verify with `wpctl status`)
- [ ] VPN status section shows current connection info matching `nordvpn status`
- [ ] All controls navigable by arrow keys only — no mouse needed
- [ ] Visual styling uses palette colors (khaki, green, warm white on dark)

**Tests**:
```bash
# Test volume control (while on Util workspace):
# Navigate to volume slider
# Press Right 5 times
VOL_BEFORE=$(wpctl get-volume @DEFAULT_AUDIO_SINK@ | awk '{print $2}')
# (press Right 5 times via UI)
VOL_AFTER=$(wpctl get-volume @DEFAULT_AUDIO_SINK@ | awk '{print $2}')
echo "Before: $VOL_BEFORE, After: $VOL_AFTER"
# VOL_AFTER should be higher

# Test brightness
BRIGHT_BEFORE=$(brightnessctl get)
# (adjust slider via UI)
BRIGHT_AFTER=$(brightnessctl get)
echo "Before: $BRIGHT_BEFORE, After: $BRIGHT_AFTER"

# Test audio output
wpctl status | grep -A10 "Sinks"
# Verify the UI shows the same sinks
# Select a different sink, verify:
wpctl status | grep "*"
# Asterisk should move to the newly selected sink

# Test VPN display
cat /tmp/vpn-status.json | python3 -m json.tool
nordvpn status
# Verify UI shows matching info
```

**Dependencies**: T-013, T-004

---

### [~] T-017: Gaming workspace

**Description**: Set up the Gaming workspace with Steam Big Picture mode as the primary tile.

**What to do**:
- Update `config.json` with Gaming workspace tile:
  - Steam: `steam -bigpicture -tenfoot` (Big Picture mode, tenfoot UI)
- Source Steam icon
- Steam Big Picture is already designed for TV/gamepad/arrow-key navigation — verify it works with Rii i8
- Consider: Steam may take a while to launch — handle gracefully (don't time out too early)

**Acceptance criteria**:
- [ ] Steam tile shows correct icon and label
- [ ] Enter launches Steam in Big Picture mode
- [ ] Steam Big Picture is navigable with arrow keys
- [ ] Games can be launched from within Steam
- [ ] Escape from Big Picture returns to grid (may need to handle Steam's own escape behavior)
- [ ] Steam startup delay (10-15s) doesn't cause the shell to think it failed

**Tests**:
```bash
# Test Steam launch
# Gaming > Steam > Enter
# Wait for Big Picture to load (may take 10-15s)

# Verify Steam is running
hyprctl clients | grep -i steam
# Should show steam on workspace 4, fullscreen

# Test navigation within Steam (manual):
# Arrow keys should navigate Big Picture UI
# Enter should select items

# Test return
# Press Escape or use Big Picture's exit
# Grid should reappear

# Verify no zombie steam processes after exit
ps aux | grep steam | grep -v grep
```

**Dependencies**: T-013

---

### [x] T-018: Terminal workspace

**Description**: Implement the Terminal workspace. Unlike other workspaces, this one doesn't show a tile grid — it auto-creates a tiled terminal layout (half screen AI + two quarter screen user terminals) managed by Hyprland.

**What to do**:
- Create `quickshell/workspaces/TerminalWorkspace.qml`:
  - When workspace 5 becomes active AND no terminals exist on it:
    - Execute `system/terminal-layout.sh` to create the 3-pane layout
  - When workspace 5 becomes active AND terminals already exist:
    - Do nothing (just show existing terminals)
  - Quickshell only renders the selector bar on this workspace (no grid overlay)
  - Release keyboard grab so terminals receive input
- Handle the selector bar return:
  - A dedicated key (e.g., Super+Up or a function key) must re-focus the selector bar
  - Since terminals consume arrow keys, bare arrows can't return to selector
  - Document the chosen key in the config and in a "help" overlay
- Detect when all terminals on ws5 are closed:
  - Listen for Hyprland window close events
  - If ws5 becomes empty, re-launch the layout on next entry

**Acceptance criteria**:
- [ ] First entry to Terminal workspace creates 3-pane terminal layout
- [ ] Left half terminal is ~50% screen width
- [ ] Right terminals are stacked ~25% height each
- [ ] All three terminals accept keyboard input
- [ ] Re-entering the workspace (from another workspace and back) doesn't duplicate terminals
- [ ] Closing all terminals and re-entering creates fresh layout
- [ ] Can return to selector bar (via Super+Up or chosen key)
- [ ] Selector bar remains visible at top

**Tests**:
```bash
# First entry
# Navigate to Terminal workspace via selector
COUNT=$(hyprctl clients -j | jq '[.[] | select(.workspace.id==5)] | length')
echo "Terminals on ws5: $COUNT"
[ "$COUNT" -eq 3 ] && echo "OK" || echo "FAIL"

# Navigate away and back
# Go to Media workspace, then back to Terminal
COUNT=$(hyprctl clients -j | jq '[.[] | select(.workspace.id==5)] | length')
echo "After re-entry: $COUNT"
[ "$COUNT" -eq 3 ] && echo "OK: no duplicates" || echo "FAIL"

# Close all terminals (kill by pid — address-targeted closewindow is broken
# on this build, see T-008 tests)
for pid in $(hyprctl clients -j | jq -r '.[] | select(.workspace.id==5) | .pid'); do
  kill "$pid"
done
# Navigate away and back
COUNT=$(hyprctl clients -j | jq '[.[] | select(.workspace.id==5)] | length')
echo "After relaunch: $COUNT"
[ "$COUNT" -eq 3 ] && echo "OK: relaunched" || echo "FAIL"
```

**Dependencies**: T-013, T-008

---

### [x] T-019: PC workspace

**Description**: Implement the PC workspace — a normal desktop environment with only the selector bar at the top. This is "computer mode" for general use with mouse/touchpad.

**What to do**:
- Create `quickshell/workspaces/PCWorkspace.qml`:
  - Only the selector bar is rendered (no grid overlay, no fullscreen surface)
  - Quickshell releases keyboard grab on this workspace
  - The rest of the screen is normal Hyprland desktop
- Set up app launcher:
  - `Super+D` opens wofi/fuzzel (configured in Hyprland keybinds)
  - Launcher should work for arbitrary apps
- Ensure floating windows work on this workspace (Hyprland default)
- Consider: should Quickshell's fullscreen overlay be hidden on ws6, or just transparent? Transparent risks blocking mouse clicks. It should be hidden/no-input.

**Acceptance criteria**:
- [ ] Workspace 6 shows only the selector bar at top
- [ ] Rest of screen shows Hyprland desktop (wallpaper or empty)
- [ ] Mouse (Rii i8 touchpad) works for clicking, dragging, scrolling
- [ ] Can open apps via `Super+D` launcher
- [ ] Can manage windows normally (resize, move, close)
- [ ] Keyboard input goes to focused Hyprland windows (not consumed by Quickshell)
- [ ] Selector bar still accessible (Super+Up or chosen key) to navigate away
- [ ] Windows opened on ws6 don't appear on other workspaces

**Tests**:
```bash
# Verify no overlay blocking mouse
# On ws6, open wofi (Super+D), launch a terminal
# Click on the terminal — should focus
# Type in terminal — text appears (keyboard not grabbed)

# Verify window management
# Open two terminals, tile them, resize with mouse
# Both should respond to input

# Verify selector bar
# Press Super+Up (or chosen key) — selector bar focuses
# Left/Right — can navigate to other workspaces
# Down on another workspace — returns to that workspace's grid

# Verify isolation
# Open an app on ws6
hyprctl clients -j | jq '.[] | select(.workspace.id==6) | .class'
# Should only show apps opened on ws6
```

**Dependencies**: T-013

---

### [ ] T-020: Remove dev keybinds

**Description**: Now that Quickshell handles all navigation, remove the temporary Super+1-6 workspace keybinds from Hyprland. The only way to switch workspaces should be through the selector bar.

**What to do**:
- Remove `Super+1` through `Super+6` workspace binds from Hyprland config
- Keep essential keybinds:
  - `Super+Q` — close active window
  - `Super+D` — app launcher (wofi) on PC workspace
  - `Super+Return` — open terminal (useful on PC workspace)
  - `Super+Up` — return to Quickshell selector bar (if this is the chosen key)
- Test that workspace switching is only possible via selector bar

**Acceptance criteria**:
- [ ] `Super+1` through `Super+6` do nothing
- [ ] Workspace switching works only via Quickshell selector bar
- [ ] `Super+Q`, `Super+D`, `Super+Return` still work
- [ ] Full navigation flow works: selector -> grid -> app -> back (test all workspaces)
- [ ] No way to get "stuck" (can always return to selector)

**Tests**:
```bash
# Verify Super+1-6 don't switch workspaces
CURRENT=$(hyprctl activeworkspace -j | jq '.id')
# Press Super+3
AFTER=$(hyprctl activeworkspace -j | jq '.id')
[ "$CURRENT" -eq "$AFTER" ] && echo "OK: keybind removed" || echo "FAIL: still switches"

# Full navigation test (manual):
# Start at Media > navigate all workspaces via selector
# Enter each workspace's grid > launch an app > Escape back
# Navigate to Terminal workspace > verify layout > return to selector
# Navigate to PC workspace > open an app > return to selector
# Complete cycle without getting stuck
```

**Dependencies**: T-014 through T-019

**Note added 2026-08-13**: this ticket does NOT cover workspace 7 ("dev") — that's a separate temporary scratch workspace (git commit `7178b95`, "remove when project's done") not tracked by any current ticket. Don't close this ticket believing it also removed ws7; leave ws7 alone unless separately asked to remove it. See `CONTEXT.md` §4.2.

---

### [x] T-020a: Workspace reorder & rename (Media/Audio/Gaming/PC/Terminal/Util)

**Description**: The user has confirmed (2026-08-13 checkpoint) a target workspace order and rename, different from both `CLAUDE.md`'s written spec and the current live order — see `CONTEXT.md` §1's three-column table. This ticket didn't exist when that decision was made; it's being added now so the decision has a place to live instead of getting lost or re-invented.

**Target state** (SUPERSEDED 2026-08-15 — the user re-specified the order when this
was actually picked up; the August draft below is kept only for history):
- Order: **Media, Audio, Gaming, PC, Terminal, Util**, plus the temporary Dev scratch at 7.
  ID moves: Gaming 4→3, PC 6→4, Util 3→6. Media/Terminal/Dev keep their numbers.
- Renames: **DJ → Audio** only. PC and Util keep their names (the earlier
  "Computer"/"Utilities" renames were dropped).
- ~~Order: Media, Audio, Gaming, Terminal, Computer, Utilities~~ (August draft, not built)
- Selector-bar icons: user is supplying their own SVGs — a first-pass reconstruction was already tried and rejected ("close but far"). **Do not attempt to design/guess replacement icons.** If the SVGs haven't arrived, do the non-visual plumbing only (below) and leave icon wiring as a follow-up.

**What to do**:
- `quickshell/config.json`: reorder the `workspaces` array to match the target order; rename `key`/`label` fields (`dj`→`audio`, `pc`→`computer`, `util`→`utilities`)
- Hyprland workspace IDs change as a side effect of the reorder (per the last full checkpoint: Terminal 5→4, Gaming 4→3, PC 6→5, Util 3→6) — audit and update every hardcoded workspace-ID reference: `hyprland/config/binds.lua`, `hyprland/config/windowrules.lua`, `hyprland/config/workspaces.lua`, and `system/terminal-layout.sh`'s hardcoded `WS=5`
- If icon SVGs have arrived from the user by the time this is picked up: wire them into `config.json` as per-workspace `icon` fields, replacing the current icon references
- Update `CLAUDE.md` (both copies — `~/nuc-tv-shell/CLAUDE.md` and `~/Projects/kodisetup/CLAUDE.md`) and `TICKETS.md` workspace-number references throughout once this is live, so the docs stop describing three different orderings

**Acceptance criteria**:
- [x] `config.json` workspace order/names/IDs match the target state
- [x] All Hyprland config files' workspace-ID references updated consistently — `variables.lua`
      (WORKSPACE_NAMES), `windowrules.lua` (Steam 4→3). `binds.lua` needed no change (it loops
      over NUM_WPM). `workspaces.lua`'s gap rules target Terminal/Dev, which kept their numbers.
- [x] `terminal-layout.sh` targets the correct workspace — Terminal stayed 5, so `WS=5` is still
      right. `app-launcher.sh` (6→4) and `window-manager.sh`'s restore fallback (6→4) DID need
      updating; neither was listed in the original ticket.
- [x] `luac -p` clean on all touched `.lua` files; `quickshell -p -n` loads with zero errors
- [x] Verified live on-hardware: all 7 workspaces sync, Util's settings menu renders at 6,
      Gaming's grid at 3, the PC taskbar surface maps at 4, and the selector bar's icons follow
      the reorder automatically (they resolve by `key`, not by index).

**Done differently than specified — worth knowing**: the ticket assumed a find-and-replace over
hardcoded workspace IDs. That was not safe here: `activeWorkspace === 6` meant PC *before* the
reorder and means Util *after*, so a blind replace would have silently swapped two workspaces'
behaviour. Instead all ~20 hardcoded IDs in QML were replaced with checks on each workspace's
stable `key` (`nav.isPCWorkspace`, `isUtilWorkspace`, `isMainTerminalWorkspace`, `isDevWorkspace`).
**A future reorder should now need no QML changes at all** — only `config.json`, `variables.lua`
and `windowrules.lua`.

**Not done**: the user's own selector-bar SVGs still haven't arrived, so icons are unchanged
(they were already correct per-key and simply followed the reorder). Do not attempt to draw them.
- [ ] Both `CLAUDE.md` copies and this file updated to reflect the new order once live

**Dependencies**: none blocking the plumbing work; the icon-wiring sub-task depends on the user supplying SVGs.

---

## Phase 5: Visual Polish — Shaders & Animations

### [ ] T-021: Glass material via hyprglass + ambient background via hyprglaze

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

### [ ] T-022: Liquid bleed focus indicator

**Description**: The signature visual — when focus moves between tiles, the highlight bleeds like liquid mercury rather than jumping. Uses a metaball SDF shader.

**What to do**:
- Create `quickshell/shaders/metaball.frag`:
  - Two SDF rounded rectangles (source tile position, destination tile position)
  - Smooth blend between them (`smoothUnion` / polynomial smooth min)
  - Glow on the surface edge: khaki (`#BDB76B`) core, green (`#22C55E`) outer glow
  - Alpha falloff outside the metaball shape
  - Uniforms: `sourceRect`, `destRect`, `progress` (0-1), `glowRadius`, `glowColor`
- Create `quickshell/components/FocusIndicator.qml`:
  - Covers the entire grid area (large ShaderEffect)
  - Tracks current focused tile position/size and previous focused tile position/size
  - On focus change:
    - Set source = previous tile rect, dest = new tile rect
    - Animate `progress` from 0 to 1 over ~350ms
    - Easing: custom spring or `Easing.OutBack` (slight overshoot for liquid feel)
  - At rest (progress = 1): indicator is a glowing border around the focused tile
  - The metaball "bridge" between source and dest thins and breaks as progress approaches 1
- Direction: the blob should stretch in the direction of movement (right-press = rightward stretch)

**Acceptance criteria**:
- [ ] Moving focus right: glow stretches rightward to next tile, pools into it
- [ ] Moving focus left: glow stretches leftward
- [ ] Moving focus up/down: glow stretches vertically
- [ ] The bridge between old and new tile visually thins and breaks
- [ ] At rest: focused tile has a clean glowing border
- [ ] Glow colors match palette (khaki core, green outer)
- [ ] Animation is smooth, no stutters, 60fps
- [ ] Looks good at 1080p TV viewing distance

**Tests**:
```bash
# Visual test (manual):
# Navigate tiles slowly — observe the bleed animation
# Navigate quickly — no visual glitches or artifacts
# Navigate in all 4 directions — verify directional stretch

# Performance test:
# Rapidly press Right repeatedly (30+ times)
# No frame drops, no visual artifacts, no lag

# Record screen (wf-recorder) and review frame-by-frame:
wf-recorder -f focus-test.mp4
# Review: verify the metaball bridge forms, thins, breaks over ~350ms
```

**Dependencies**: T-021

---

### [ ] T-023: Smoke dissolve workspace transition

**Description**: When switching workspaces via the selector bar, the current content dissolves into directional smoke particles and the new content assembles from smoke. We have TWO working shader codebases to start from — study both before writing anything.

**What to do**:
- **FIRST**: Clone and study these repos:
  - `https://github.com/liixini/shaders` — the niri smoke dissolution GLSL (the exact effect from smokeEffect.mp4). WARNING: unoptimized, needs profiling on Iris 640.
  - `https://github.com/xhos/hyprfx` — Hyprland shader effects plugin. Check if this can apply smoke dissolve at the compositor level (simpler than Quickshell overlay).
- **DECIDE**: Should the smoke transition be:
  - Option A: A Hyprland compositor shader via hyprfx (triggered by Quickshell via IPC on workspace switch). Simpler, potentially more performant — Hyprland handles the rendering.
  - Option B: A Quickshell ShaderEffect overlay (capture content, apply shader, swap workspace underneath). More control but more complex.
  - Try Option A first. Fall back to Option B if hyprfx doesn't support what we need.
- If Option A (hyprfx):
  - Install/configure hyprfx
  - Adapt the niri shaders to hyprfx's format
  - Trigger via Quickshell: on workspace switch, tell Hyprland to apply the dissolve shader, then switch workspace, then apply reverse dissolve
- If Option B (Quickshell overlay):
  - Port the niri GLSL into a Qt ShaderEffect
  - Pre-compute noise texture (512x512 PNG)
  - Build SmokeTransition.qml overlay
- Install **hyprshade** (`https://github.com/loqusion/hyprshade`) for shader switching automation if needed
- Either way:
  - Directional drift (left = particles drift left, right = drift right)
  - Edge glow in khaki/green
  - Total transition: ~500-600ms
  - Profile on Iris 640 and optimize if needed (reduce noise resolution, fewer passes)
- Reference: `smokeEffect.mp4` in kodisetup folder, nirimation repo for alternative dissolve effects

**Acceptance criteria**:
- [ ] Workspace switch shows smoke dissolve (not a hard cut)
- [ ] Particles drift in the correct direction (right->left when moving to next workspace)
- [ ] Edge glow is visible in khaki/green tones
- [ ] New workspace content assembles from smoke
- [ ] Transition completes in ~500-600ms (not too slow, not too fast)
- [ ] No flicker at the workspace switch point (mid-transition)
- [ ] Transition looks similar in character to smokeEffect.mp4 reference
- [ ] 60fps throughout the transition
- [ ] Rapid workspace switching (Left Left Left) queues or handles gracefully (no crashes)

**Tests**:
```bash
# Visual test (manual):
# Switch from Media to DJ — observe smoke dissolve
# Switch back — observe reverse direction
# Switch rapidly across multiple workspaces

# Performance test:
# Switch workspaces 20 times rapidly
# No crashes, no artifacts, no frame drops

# Screen recording for review:
wf-recorder -f smoke-test.mp4
# Switch workspaces several times, review recording
```

**Dependencies**: T-021

---

### [ ] T-024: Selector bar polish

**Description**: Add visual polish to the selector bar — glass material, fluid sliding pip indicator, VPN status dot, and glow effects.

**What to do**:
- Apply GlassSurface as the bar's background
- Replace the simple underline with a sliding pip/indicator:
  - Small horizontal line or rounded rectangle below the active tab
  - Animates position smoothly when switching tabs (fluid slide, ~250ms, ease-out)
  - Use a mini liquid bleed effect if feasible (pip stretches slightly during transition)
- Active tab text: slightly brighter (`#F5F5F0`), subtle glow effect
- Inactive tabs: dimmer (`#A0A090`)
- VPN status indicator:
  - Small dot (8-10px) on the right side of the bar
  - Green (`#4ADE80`) when VPN connected
  - Red when disconnected
  - Reads from `/tmp/vpn-status.json` on a timer (every 5s)
- Subtle border or shadow at the bottom edge of the bar

**Acceptance criteria**:
- [ ] Selector bar has glass material background
- [ ] Pip indicator slides smoothly between tabs
- [ ] Active/inactive tab text has correct color contrast
- [ ] VPN dot is visible and reflects actual VPN status
- [ ] VPN dot updates within 10s of a status change
- [ ] Bar looks cohesive with the glass tile aesthetic below it
- [ ] 60fps during pip animation

**Tests**:
```bash
# Visual test: switch workspaces, observe pip sliding
# VPN test:
nordvpn disconnect
# Wait 10s, check if dot turned red
nordvpn connect uk
# Wait 10s, check if dot turned green

# Compare vpn-status.json to UI display
cat /tmp/vpn-status.json
# UI should match
```

**Dependencies**: T-021, T-022, T-004

---

### [ ] T-025: App launch/close animation

**Description**: Animate app launches (tile expands to fullscreen) and closes (fullscreen contracts back to tile with smoke trail).

**What to do**:
- On app launch:
  - Capture the focused tile's position and size
  - Create an overlay that starts at the tile's rect
  - Animate: position/size from tile rect to fullscreen (0,70 to 1920,1080 accounting for selector bar)
  - Use a liquid stretch effect (slight overshoot at the end, like glass stretching)
  - Duration: ~300ms
  - At animation end: show the actual app window, remove overlay
- On app close (Escape):
  - Capture the fullscreen area
  - Animate: size from fullscreen back to the tile's rect
  - Add a subtle smoke trail (reuse smoke shader from T-023 at low intensity, or use hyprfx if available)
  - Duration: ~250ms
  - At animation end: show the grid, remove overlay
- Prevent flicker: time the overlay-to-real-window swap carefully
- Reference: `liixini/shaders` for the smoke GLSL, `xhos/hyprfx` for compositor-level effects

**Acceptance criteria**:
- [ ] Launching an app shows a smooth expansion animation from tile to fullscreen
- [ ] Closing an app shows a smooth contraction animation back to tile
- [ ] Close animation has subtle smoke trail
- [ ] No visible flicker between animation overlay and actual app window
- [ ] Animations feel liquid/organic, not mechanical
- [ ] 60fps
- [ ] Works for all app types (Kodi, Chromium kiosk, Steam, Mixxx)

**Tests**:
```bash
# Screen record and review:
wf-recorder -f launch-test.mp4
# Launch Kodi, close Kodi, launch YouTube, close YouTube
# Review: smooth expansion/contraction, no flicker

# Stress test: rapid launch/close cycles (Enter, wait 3s, Escape) x 10
```

**Dependencies**: T-023

---

### [ ] T-026: Tile styling & icons

**Description**: Final visual polish for tiles — glass material applied, proper icons, correct sizing, focus/unfocus states.

**What to do**:
- Ensure all tiles use GlassSurface as background
- Source or create SVG icons for all apps:
  - Kodi, YouTube, Channel 4, Mubi, Mixxx, Nicotine+, Steam, Volume, Brightness, Audio
  - Store in `quickshell/icons/`
  - Size: 128x128px source, rendered at ~96-128px
- Update Tile.qml:
  - Icon: centered, large
  - Label: below icon, warm white (`#F5F5F0`), readable font size (~18-22px at 1080p)
  - Unfocused state: dim (`opacity: 0.6`), no border glow
  - Focused state: full opacity, 1.05x scale transform, khaki border glow (works with FocusIndicator)
  - Scale animation: ~150ms, ease-out
- Tile sizing: approximately 250x200px, verify readability on TV
- Grid spacing: ~30-40px gaps between tiles

**Acceptance criteria**:
- [ ] All tiles have recognizable icons
- [ ] Icons are sharp at 1080p (no pixelation — use SVG or high-res PNG)
- [ ] Labels readable from 2-3m couch distance
- [ ] Unfocused tiles are visually dimmer
- [ ] Focused tile scales up and has glow border
- [ ] Glass material visible on all tiles
- [ ] Grid layout is centered and evenly spaced
- [ ] Overall aesthetic matches the design direction in CLAUDE.md

**Tests**:
```bash
# Verify all icons exist
ls -la quickshell/icons/
# Should have an icon for each app

# Visual test from couch distance (manual):
# Sit 2-3m from TV
# Can you read all tile labels? Can you distinguish all icons?
# Is the focused tile clearly distinguishable from unfocused?

# Screenshot and compare to reference material
grim screenshot.png
```

**Dependencies**: T-021, T-022

---

### [ ] T-027: Background & ambient visuals

**Description**: Set the background treatment — either solid dark or a subtle animated texture. Must not distract from the UI or impact performance.

**What to do**:
- Option A: Solid `#0A0A0A` background (simple, safe, performant)
- Option B: Very slow animated noise texture:
  - Dark base with barely perceptible movement
  - Deep khaki and dark green undertones emerging from the darkness
  - Use a simple shader: sample noise texture, slowly drift UV coordinates over time
  - Must be VERY subtle — almost imperceptible unless staring at bare background
  - FPS cost must be < 2ms per frame
- Implement chosen option
- If animated: add a way to disable it (config flag) in case of performance issues

**Acceptance criteria**:
- [ ] Background is visible behind glass tiles (glass transparency shows it)
- [ ] Background doesn't distract from UI elements
- [ ] If animated: movement is barely perceptible, creates ambient life
- [ ] If animated: GPU usage increase is < 5% vs. solid background
- [ ] Background covers full screen behind all workspaces (1-4)
- [ ] Workspaces 5 and 6 can have a different/simpler background

**Tests**:
```bash
# Performance comparison
# Measure GPU usage with solid background:
intel_gpu_top -o solid.log &
sleep 30
kill %1

# Switch to animated background
# Measure again:
intel_gpu_top -o animated.log &
sleep 30
kill %1

# Compare — animated should be < 5% more than solid

# Visual test: take screenshot, zoom in on background areas
# Should see subtle texture/color, not pure flat black
grim bg-test.png
```

**Dependencies**: T-021

---

## Phase 6: System Hardening

### [ ] T-028: Boot-to-shell pipeline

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

## Phase 7: Stretch Goals (Future)

### [ ] T-031: Dynamic Steam game tiles
Parse `~/.steam/steam/steamapps/` to list installed games. Show each as a tile with cover art on the Gaming workspace. Launch games directly via `steam steam://rungameid/XXXXX`.

### [ ] T-032: Music visualiser
Ambient audio visualiser on the DJ workspace background when Mixxx is playing. Use PipeWire to capture audio output and drive a shader-based visualisation.

### [ ] T-033: Screensaver / ambient mode
After N minutes of idle, dim the UI and show a slow ambient visual (drifting noise, album art, clock). Any key press returns to the shell.

### [ ] T-034: Bluetooth management
Add Bluetooth controls to the Util workspace — scan for devices, connect/disconnect speakers and controllers. Use `bluetoothctl` or DBus API.

### [ ] T-035: System updates
Add a tile on Util workspace that checks for and installs system updates. Shows available updates count, runs `pacman -Syu` with a progress display. Requires careful handling (don't update mid-stream).

---

## Separate Project: Music Sorter (crate-dig)

**This is a separate repo: `~/crate-dig`**

A music curation pipeline that combines automated discovery/downloading with AI-assisted vibe-based sorting. Two main components:

1. **Autodig** — agent that monitors your playlists for new additions, finds them on Soulseek, and downloads them automatically
2. **Vibesort** — Python TUI where you listen to tracks, describe the vibe in your own words, and Claude API sorts them into folders based on your description + detected BPM/key

### How They Connect

```
Spotify/YouTube/etc playlist
         |
         v
   Autodig
   - Watches playlists for new tracks
   - Searches Soulseek via Nicotine+ CLI/API
   - Downloads best quality match
   - Drops into ~/music/inbox/
         |
         v
   ~/music/inbox/          <-- raw unsorted downloads
         |
         v
   Vibesort (Python TUI + Claude API)
   - Detects BPM, key, duration
   - Plays the track
   - You type a vibe description
   - AI categorises into folder
   - Moves the file
         |
         v
   ~/music/sorted/
     chunky-house/
     garage-rollers/
     peak-time-weapons/
     deep-minimal/
     4am-hypnotic/
     ...
```

---

### [ ] T-036: crate-dig repo skeleton

**Description**: Initialise the `crate-dig` repo with the project structure for both Autodig and Vibesort.

**What to do**:
- Create `~/crate-dig` repo
- Directory structure:
  ```
  crate-dig/
    CLAUDE.md               # Project spec (copy relevant sections from this file)
    autodig/
      agents/
        playlist-watcher.py   # Monitors playlists for new tracks
        soulseek-finder.py    # Searches Soulseek for tracks
        downloader.py         # Downloads and verifies quality
      config.yaml             # Playlist URLs, quality preferences, download path
      pipeline.yaml           # Agent pipeline definitions
    vibesort/
      sorter.py               # Main TUI application
      analyzer.py             # BPM/key detection
      taxonomy.json           # Folder definitions + vibe descriptions (grows over time)
      config.yaml             # Paths, API keys, preferences
    requirements.txt          # Python dependencies
    setup.sh                  # Install script
  ```
- Create `requirements.txt`:
  ```
  anthropic                  # Claude API for vibesort
  aubio                      # BPM/key detection
  rich                       # Terminal UI
  textual                    # TUI framework (alternative to rich)
  pyyaml                     # Config parsing
  watchdog                   # File system watching
  mutagen                    # Audio metadata reading
  ```
- Create starter `taxonomy.json`:
  ```json
  {
    "folders": {},
    "sort_history": []
  }
  ```

**Acceptance criteria**:
- [ ] Repo initialised with all directories
- [ ] `requirements.txt` has all dependencies
- [ ] `taxonomy.json` is valid JSON
- [ ] `config.yaml` files have documented schema (placeholder values)
- [ ] First commit: "T-036: crate-dig repo skeleton"

**Tests**:
```bash
cd ~/crate-dig
find . -type f | sort
python3 -c "import json; json.load(open('vibesort/taxonomy.json'))"
pip install -r requirements.txt --dry-run
git log --oneline
```

**Dependencies**: None (separate project, but runs on the NUC)

---

### [ ] T-037: Vibesort — audio analyzer

**Description**: Build the audio analysis module that detects BPM, musical key, and duration from audio files. This runs automatically when a track is loaded in the sorter.

**What to do**:
- Write `vibesort/analyzer.py`:
  - `analyze_track(filepath)` returns:
    ```python
    {
      "bpm": 132.0,
      "key": "Am",
      "duration_seconds": 342,
      "duration_display": "5:42",
      "format": "flac",
      "bitrate": 1411,
      "artist": "...",       # from metadata if available
      "title": "...",        # from metadata if available
      "filename": "..."
    }
    ```
  - Use `aubio` for BPM detection (beat tracking, not just onset)
  - Use `aubio` or `librosa` for key detection (chromagram analysis)
  - Use `mutagen` for metadata (artist, title, format, bitrate)
  - Handle common formats: FLAC, MP3, WAV, OGG, M4A
  - Handle files with no metadata gracefully (use filename)
  - BPM should be rounded to nearest integer
  - For tracks with ambiguous BPM (e.g., 132 vs 66), prefer the value in dance music range (120-160)

**Acceptance criteria**:
- [ ] `analyze_track()` returns correct dict for FLAC file
- [ ] `analyze_track()` returns correct dict for MP3 file
- [ ] BPM is within ~2 BPM of known value (test with tracks of known BPM)
- [ ] Key detection returns a sensible key (verify manually for 3-5 tracks)
- [ ] Duration is accurate
- [ ] Metadata extraction works (artist/title from tags)
- [ ] Files with no metadata don't crash (filename used as fallback)
- [ ] Analysis completes in < 10s per track

**Tests**:
```bash
cd ~/crate-dig

# Need some test audio files — download or use existing
# Test with a known track:
python3 -c "
from vibesort.analyzer import analyze_track
result = analyze_track('/path/to/known-track.flac')
print(f'BPM: {result[\"bpm\"]}')
print(f'Key: {result[\"key\"]}')
print(f'Duration: {result[\"duration_display\"]}')
print(f'Format: {result[\"format\"]}')
assert 120 < result['bpm'] < 160, f'BPM out of range: {result[\"bpm\"]}'
assert result['duration_seconds'] > 0
print('OK')
"

# Test with file with no metadata
python3 -c "
from vibesort.analyzer import analyze_track
result = analyze_track('/path/to/untagged-file.mp3')
assert result['filename'], 'No filename fallback'
print('OK: no metadata handled')
"

# Performance test
time python3 -c "
from vibesort.analyzer import analyze_track
analyze_track('/path/to/track.flac')
"
# Should be < 10s
```

**Dependencies**: T-036

---

### [ ] T-038: Vibesort — TUI and sorting flow

**Description**: Build the main Vibesort TUI — the interactive loop where you listen to tracks, describe the vibe, and the AI sorts them. This is the core user-facing tool.

**What to do**:
- Write `vibesort/sorter.py` using `rich` or `textual`:
  - Scan `~/music/inbox/` for audio files
  - Show count: "47 unsorted tracks"
  - For each track:
    1. Display analysis: BPM, key, duration, artist/title (from analyzer.py)
    2. Start playback via `mpv` (subprocess, background)
    3. Playback controls: Space=pause/resume, S=skip, Q=quit
    4. Prompt: "Describe the vibe:"
    5. User types free-text description (e.g., "proper garage roller, not too heavy, would mix well after a vocal track")
    6. Send to Claude API with the track info + existing taxonomy
    7. Display AI suggestion: folder name + confidence
    8. User confirms: Enter=accept, E=edit folder name, N=new folder, S=skip
    9. On accept: move file to `~/music/sorted/{folder}/`, update taxonomy.json
    10. Show progress: "[3/47] sorted"
  - Handle existing folders: if AI suggests a new folder, show existing similar ones first
  - After sorting: show summary ("Sorted 42 tracks into 8 folders, skipped 5")

- Claude API prompt structure:
  ```
  You are a DJ's music librarian. Sort tracks into vibe-based folders.

  Existing folders and what's in them:
  {taxonomy with descriptions and example tracks}

  New track:
  - File: {filename}
  - BPM: {bpm} | Key: {key} | Duration: {duration}
  - Artist: {artist} | Title: {title}
  - DJ's vibe description: "{user_input}"

  Either suggest an existing folder that fits, or propose a new folder name.
  Response format:
  {"folder": "folder-name", "new": false, "confidence": "high", "reason": "..."}
  ```

- Taxonomy evolution:
  - `taxonomy.json` stores folder descriptions that get refined over time
  - Each time a track is sorted, add it to the folder's track list
  - Periodically (every 10 sorts), ask Claude to refine the folder description based on what's been added

**Acceptance criteria**:
- [ ] TUI launches and shows unsorted track count
- [ ] Track analysis displays correctly (BPM, key, duration)
- [ ] Audio plays via mpv, Space pauses/resumes
- [ ] Can type a vibe description and get an AI suggestion
- [ ] Accept moves the file to the correct folder
- [ ] `taxonomy.json` updates with new folder/track info
- [ ] Existing folders are suggested when appropriate (not always new)
- [ ] Skip works (track stays in inbox)
- [ ] Summary shown at end
- [ ] Handles 100+ tracks without issues
- [ ] Graceful handling of API errors (retry, or skip with message)

**Tests**:
```bash
# Setup test inbox
mkdir -p ~/music/inbox ~/music/sorted
cp /path/to/test-tracks/* ~/music/inbox/

# Run the sorter
cd ~/crate-dig
python3 vibesort/sorter.py

# After sorting some tracks:
# Verify files moved
ls ~/music/sorted/
# Should show folders
find ~/music/sorted -type f | wc -l
# Should match number of accepted sorts

# Verify taxonomy updated
python3 -c "
import json
t = json.load(open('vibesort/taxonomy.json'))
print(f'Folders: {len(t[\"folders\"])}')
for name, info in t['folders'].items():
    print(f'  {name}: {len(info.get(\"tracks\", []))} tracks')
print(f'Total sorts: {len(t[\"sort_history\"])}')
"

# Verify no files lost
INBOX=$(find ~/music/inbox -type f | wc -l)
SORTED=$(find ~/music/sorted -type f | wc -l)
echo "Inbox: $INBOX, Sorted: $SORTED"
```

**Dependencies**: T-037

---

### [ ] T-039: Autodig — playlist watcher agent

**Description**: An agent that monitors music playlists (Spotify, YouTube, SoundCloud) for newly added tracks and triggers the download pipeline. Uses Claude API to interpret track listings and find search terms.

**What to do**:
- Write `autodig/agents/playlist-watcher.py`:
  - Monitors configured playlists for new additions
  - Spotify: use Spotify Web API (needs API key + OAuth) to poll playlist contents
  - YouTube: use `yt-dlp --flat-playlist` to list video titles
  - Stores a local cache of known tracks per playlist (to detect new ones)
  - On new track detected: extract artist + title, pass to the finder agent
  - Polling interval: configurable (default 15 minutes)

- Write `autodig/config.yaml`:
  ```yaml
  playlists:
    - type: spotify
      url: "https://open.spotify.com/playlist/xxxxx"
      name: "My Discoveries"
    - type: youtube
      url: "https://www.youtube.com/playlist?list=xxxxx"
      name: "DJ Sets to Dig"

  download:
    inbox_path: "~/music/inbox"
    preferred_format: ["flac", "320"]  # prefer FLAC, fallback to 320kbps MP3
    max_concurrent: 3

  polling_interval_minutes: 15
  ```

- AI role (Claude API):
  - When a YouTube playlist has set titles (e.g., "DJ Mix - Deep House Summer 2026"), use Claude to:
    - Identify tracklists from YouTube descriptions/comments
    - Parse "Artist - Title" from various formats
    - Fuzzy match against Soulseek search results to find the right file

**Acceptance criteria**:
- [ ] Playlist watcher detects new tracks added to a Spotify playlist
- [ ] Playlist watcher detects new videos added to a YouTube playlist
- [ ] New tracks are logged with artist + title
- [ ] Known tracks are cached (no duplicates on re-poll)
- [ ] Config file is documented and parseable
- [ ] Claude API integration works for parsing YouTube set tracklists
- [ ] Polling interval is respected

**Tests**:
```bash
# Add a track to a test Spotify playlist, then:
cd ~/crate-dig
python3 autodig/agents/playlist-watcher.py --once  # single poll, no loop

# Check output
# Should show the new track with artist + title

# Test YouTube parsing
python3 -c "
from autodig.agents.playlist_watcher import parse_youtube_playlist
tracks = parse_youtube_playlist('https://www.youtube.com/playlist?list=YOUR_TEST_LIST')
for t in tracks:
    print(f'{t[\"artist\"]} - {t[\"title\"]}')
"

# Test tracklist parsing
python3 -c "
from autodig.agents.playlist_watcher import extract_tracklist_from_description
description = '''
1. Artist One - Track Name
2. Another Artist - Another Track (Original Mix)
3. DJ Name feat. Singer - Deep Tune
'''
tracks = extract_tracklist_from_description(description)
assert len(tracks) == 3
for t in tracks: print(t)
"

# Test duplicate detection
python3 autodig/agents/playlist-watcher.py --once
python3 autodig/agents/playlist-watcher.py --once
# Second run should report 0 new tracks
```

**Dependencies**: T-036

---

### [ ] T-040: Autodig — Soulseek finder & downloader

**Description**: The agent that searches Soulseek for tracks identified by the playlist watcher, picks the best quality match, and downloads to the inbox.

**What to do**:
- Research Nicotine+ API/CLI capabilities:
  - Nicotine+ may have a headless/CLI mode or a D-Bus API
  - Alternative: use `slskd` (Soulseek daemon with REST API) — may be better for automation
  - Alternative: use `nicotine+` with its plugin system
  - Decide on the best automation approach
- Write `autodig/agents/soulseek-finder.py`:
  - Given an artist + title string, search Soulseek
  - Use Claude API to rank results by relevance (fuzzy matching artist/title against filenames)
  - Filter by quality: prefer FLAC > 320kbps MP3 > 256kbps > lower
  - Filter by availability: prefer users with many slots, fast connections
  - Return the best match
- Write `autodig/agents/downloader.py`:
  - Download the selected file
  - Verify the download completed and file is valid audio
  - Move to `~/music/inbox/`
  - Tag with metadata if missing (use Claude API to confirm artist/title)
  - Log the download

**Acceptance criteria**:
- [ ] Given "Artist - Title", finds relevant results on Soulseek
- [ ] Results are ranked by quality and relevance
- [ ] Best match is downloaded to inbox
- [ ] Downloaded file is valid audio (not corrupted, not 0 bytes)
- [ ] FLAC preferred over MP3 when available
- [ ] Download is logged
- [ ] Handles "no results" gracefully (logs, moves on)
- [ ] Handles slow/unresponsive Soulseek peers gracefully (timeout, try next)

**Tests**:
```bash
# Test search
python3 -c "
from autodig.agents.soulseek_finder import search_track
results = search_track('Disclosure', 'Latch')
for r in results[:5]:
    print(f'{r[\"filename\"]} | {r[\"format\"]} | {r[\"bitrate\"]}kbps | {r[\"user\"]}')
assert len(results) > 0, 'No results found'
"

# Test download
python3 -c "
from autodig.agents.downloader import download_track
result = download_track('Disclosure', 'Latch')
assert result['success'], f'Download failed: {result[\"error\"]}'
print(f'Downloaded: {result[\"path\"]}')

import os
assert os.path.getsize(result['path']) > 100000, 'File too small'
"

# Verify file in inbox
ls -la ~/music/inbox/ | grep -i latch

# Test no results handling
python3 -c "
from autodig.agents.soulseek_finder import search_track
results = search_track('zzzzznonexistent', 'xxxxxxfaketrack')
print(f'Results: {len(results)}')  # Should be 0, no crash
"
```

**Dependencies**: T-039

---

### [ ] T-041: Autodig — full pipeline integration

**Description**: Wire the three Autodig agents into a continuous pipeline. The system watches playlists, finds tracks, downloads them, and drops them in the inbox for Vibesort.

**What to do**:
- Write `autodig/pipeline.yaml` (pipeline config):
  - Define the agent pipeline: Watcher -> Finder -> Downloader
  - Configure Claude API as the LLM backend
  - Set up scheduling (poll every 15 min)
  - Error handling: if one agent fails, log and continue with next track
  - Rate limiting: don't hammer Soulseek (max N downloads per hour)
- Write `autodig/run.sh` — starts the pipeline as a background process
- Create systemd service `autodig.service`:
  - Starts after network
  - Runs the pipeline continuously
  - Restarts on failure

**Acceptance criteria**:
- [ ] Pipeline runs: playlist poll -> find new tracks -> search Soulseek -> download
- [ ] Downloaded tracks appear in `~/music/inbox/`
- [ ] No duplicate downloads (tracks already in inbox or sorted are skipped)
- [ ] Rate limiting prevents Soulseek abuse
- [ ] Pipeline recovers from individual track failures (continues to next)
- [ ] Runs as systemd service, survives reboot
- [ ] Memory usage stays within budget (check with `free -h` during operation)
- [ ] Logs are useful for debugging (`journalctl -u autodig`)

**Tests**:
```bash
# Add a known track to the test playlist
# Wait for next poll cycle (or trigger manually)

# Check pipeline ran
journalctl -u autodig --since "15 min ago" | tail -20

# Verify track downloaded
ls -lt ~/music/inbox/ | head -5
# New track should be there

# Verify no duplicates
# Trigger another poll cycle
journalctl -u autodig --since "5 min ago" | grep "already downloaded\|skipping"
# Should show the track was skipped

# Memory check during operation
free -h
# Available memory should be > 2GB while Autodig running

# Stress test: add 10 tracks to playlist at once
# Verify all 10 eventually download (may take multiple cycles)
```

**Dependencies**: T-039, T-040

---

### [ ] T-042: Vibesort — taxonomy refinement & Mixxx integration

**Description**: As the taxonomy grows, make Vibesort smarter — refine folder descriptions automatically and optionally export the sorted library to Mixxx crates.

**What to do**:
- Taxonomy refinement:
  - Every 10 sorts, ask Claude to update the folder description based on all tracks in it
  - Store: folder name, description, BPM range, key tendencies, example tracks, track count
  - Show folder stats in the TUI ("chunky-house: 23 tracks, 124-128 BPM, mostly G/Am")
- Mixxx integration:
  - Mixxx stores its library in a SQLite database (`~/.mixxx/mixxxdb.sqlite`)
  - After sorting, optionally add the track to Mixxx's library
  - Create Mixxx crates that match the vibe folders
  - Set BPM/key in Mixxx metadata from the analyzer results
- Re-sort capability:
  - `vibesort --rescan` to re-evaluate already-sorted tracks against the evolved taxonomy
  - Suggest moves if a track no longer fits its folder based on updated descriptions

**Acceptance criteria**:
- [ ] Taxonomy descriptions evolve after every 10 sorts
- [ ] Folder stats are accurate (BPM range, track count)
- [ ] Sorted tracks appear in Mixxx library
- [ ] Mixxx crates match vibe folder names
- [ ] BPM/key set correctly in Mixxx database
- [ ] `--rescan` suggests sensible moves (not random reshuffling)

**Tests**:
```bash
# Sort 15 tracks, then check taxonomy
python3 -c "
import json
t = json.load(open('vibesort/taxonomy.json'))
for name, info in t['folders'].items():
    print(f'{name}:')
    print(f'  Description: {info[\"description\"]}')
    print(f'  Tracks: {info[\"track_count\"]}')
    print(f'  BPM range: {info.get(\"bpm_range\", \"unknown\")}')
"

# Verify Mixxx integration
sqlite3 ~/.mixxx/mixxxdb.sqlite "SELECT COUNT(*) FROM library;"
# Should show tracks
sqlite3 ~/.mixxx/mixxxdb.sqlite "SELECT name FROM crates;"
# Should show vibe folder names

# Test rescan
python3 vibesort/sorter.py --rescan
# Should show suggested moves (or "all tracks well-placed")
```

**Dependencies**: T-038

---

### [x] T-043: Quickshell monitor-hotplug recovery watchdog

**Description**: Quickshell can survive a monitor hotplug as a *live process with no layer surfaces*, leaving the TV with no bar and no way for the user to recover from the couch. Detect that state and restart it.

**Root cause** (observed for real 2026-08-14, after the HDMI cable was moved between TV inputs — see the 4K@60 fix in `hyprland/config/monitors.lua`). Quickshell's own log:

```
Received event: "monitorremoved>>FALLBACK"
Got removal for monitor "FALLBACK" which was not previously tracked.
There are no outputs - creating placeholder screen
```

Once it falls back to that placeholder screen it never re-binds to the real output when it returns. The process keeps running and keeps handling Hyprland IPC events — it looks completely healthy to `pgrep` — but never maps a bar or grid again. This is what produced the "black screen" reported that night: nothing was drawing at all, and it was misread as a Kodi problem.

**What was done**:
- New `system/quickshell-watchdog.sh`. Polls every 20s. Restart condition is deliberately narrow: quickshell process alive **AND** `nuc-tv-shell-bar` absent from `hyprctl layers`. That namespace is mapped unconditionally by `shell.qml` in every nav state and on every workspace, so its absence is unambiguous breakage.
- `nuc-tv-shell-grid` is deliberately **not** checked — it legitimately unmaps in `app_running` and on terminal-layout workspaces.
- Requires two consecutive misses before acting, so an in-progress restart can't trigger a spurious kill.
- Deliberately does **not** start Quickshell when it isn't running at all. `pkill quickshell` is a documented recovery action in this project (it releases the exclusive keyboard grab) and a watchdog that fought the user on that would be worse than the bug.
- `QS_WATCHDOG_INTERVAL` / `QS_WATCHDOG_NAMESPACE` env overrides exist so the recovery path can be exercised without reproducing a hotplug.
- Wired into `hyprland/config/autostart.lua` alongside the `quickshell` exec.

**Acceptance criteria**:
- [x] Detects "process alive, bar surface missing" and restarts Quickshell — verified by pointing `QS_WATCHDOG_NAMESPACE` at a namespace that can never exist: watchdog logged `(1/2)` then `(2/2)`, restarted, quickshell pid changed 416206 -> 417170, and `hyprctl layers` confirmed `nuc-tv-shell-bar` mapped again under the new pid
- [x] Does not act when Quickshell is legitimately not running
- [x] Does not fire during normal operation — grid unmapping in `app_running` does not trigger it
- [x] `bash -n` clean, `luac -p` clean on the autostart change
- [x] Running live now (started manually so today is covered, not just after the next Hyprland restart)
- [ ] Survives a real monitor hotplug end-to-end — **not yet tested against an actual replug**, only against the synthetic trigger. Test next time the cable moves.

---

### [~] T-044: Move Kodi off system Python 3.14 (Flatpak)

**Description**: Kodi segfaults repeatedly because Arch builds `kodi 21.3` against `python 3.14`, which Kodi 21 (Omega) does not support. Run the Flatpak build instead, which ships its own Python 3.12 runtime.

**The problem, precisely**:
- Crash signature is always the same — `CPythonInvoker::onExecutionDone()` ->
  `CLanguageInvokerThread::OnExit()` -> `libpython3.14.so`, on the
  `LanguageInvoker` thread. It fires when an **addon script finishes**, so it
  hits during ordinary use: loading the home screen, opening a listing,
  starting playback.
- **Nine crashes on 2026-08-14 alone**, several within ~15s of launch with no
  user input at all.
- Kodi 21 targets Python 3.8–3.11. Python 3.12+ changed the sub-interpreter and
  thread-state teardown rules Kodi's invoker depends on.
- Confirmed linkage: `ldd /usr/lib/kodi/kodi.bin | grep python` ->
  `libpython3.14.so.1.0`.

**Why this was misdiagnosed for a long time** (do not repeat):
- It presented as "the shell keeps going back to the wallpaper between apps".
  It isn't a shell bug — Kodi dies, `refreshOpenApps()` sees no windows left on
  the workspace, and correctly falls back to the grid. Verified by capturing the
  state log during a launch: `grid -> app_running` on the window mapping, then
  `app_running -> grid  (no windows left on workspace 1)` moments later,
  matching a fresh SIGSEGV coredump.
- An earlier theory blamed 4K HEVC playback. Wrong — HEVC playback merely
  coincided with an addon script exiting.
- Disabling the Trakt home widgets (see below) helped a lot but was **not** a
  cure: uptime went from ~15s to 3+ minutes, and the crash signature then also
  appeared as `CPythonInvoker::execute` -> `PyEval_RestoreThread` (script
  *start* rather than teardown).

**Related, already done**: all 8 Arctic Horizon 2 home widgets called
user-specific Trakt endpoints while Umbrella's Trakt is unauthorised, so each
404'd and retried every ~20s — every retry an addon script that runs and tears
down, i.e. a roll of the dice on the segfault. Moved aside to
`~/.kodi/userdata/addon_data/script.skinshortcuts/traktDisabled-20260814/`
(with a README and restore instructions). Restore once Umbrella's Trakt is
authorised — note that the standalone `script.trakt` addon is a SEPARATE
authorisation and does not cover Umbrella.

**Why not rebuild Kodi against python311/312 instead?** Possible — both exist in
the AUR — but Kodi's addons need Python modules importable by *its* interpreter
(pillow, pycryptodomex, simplejson), and Arch's are built for 3.14. So it means
rebuilding those too, then a ~2–3h C++ build on this 4-thread i5, repeated on
every Kodi or Python update. The Flatpak is that work already done and
maintained: its manifest builds pycryptodome and pillow into the app.

**What to do**:
- `flatpak install --user flathub tv.kodi.Kodi` (app id is `tv.kodi.Kodi`, NOT
  `org.xbmc.Kodi`; runtime is `org.freedesktop.Platform 24.08` = Python 3.12)
- COPY `~/.kodi` into the Flatpak's data dir — do not share it. Two Kodis
  writing one profile is the reliable way to corrupt it.
- Delete any profile-level copy of `inputstream.adaptive`: it is a **compiled**
  addon built against the native Kodi, and the Flatpak ships its own.
- `apps/launch-kodi.sh` takes `KODI_FLAVOUR=flatpak|native` so both can be A/B'd
  without editing anything. Native package deliberately left installed.

**Acceptance criteria**:
- [ ] Flatpak Kodi launches and reaches the home screen
- [ ] Runs on native Wayland, not XWayland — `hyprctl clients -j` must report
      `xwayland: false` for the Kodi window
- [ ] Fullscreen at the full screen size on ws1
- [ ] **VAAPI hardware decode confirmed** — measure CPU during 1080p/4K playback
      by sampling `/proc/<pid>/stat` fields 14+15 as a delta. `ps -o %cpu` is a
      lifetime average and useless here. Software 4K decode would be ~300%+;
      hardware should be well under 150%
- [ ] Addons load — Umbrella, cocoscrapers, themoviedb.helper, Arctic Horizon 2
- [ ] **Survives 30+ minutes of ordinary use with no SIGSEGV** (`coredumpctl
      list`). This is the criterion that actually matters
- [ ] Native Kodi still launches via `KODI_FLAVOUR=native` (rollback intact)

**Rollback**: `flatpak uninstall --user tv.kodi.Kodi`,
`flatpak remote-delete --user flathub`, set `DEFAULT_FLAVOUR=native` in
`apps/launch-kodi.sh`. `~/.kodi` is untouched throughout — the Flatpak profile
is a copy.

**⛔ BLOCKER FOUND 2026-08-14 — Kodi renders BLACK whenever Quickshell is running.**

This is **not** Flatpak-specific and **not** the Python problem. It reproduces
identically with the native package.

**Reproduction / evidence:**
- Flatpak Kodi with **no shell running**: renders perfectly. Arctic Horizon 2
  home screen, menus, clock — all correct. Kodi reports `Python: v3.12.13`.
- Flatpak Kodi **with the shell running**: black screen.
- **Native Kodi with the shell running: identical black screen.**
- Kodi is fully ALIVE and RESPONSIVE throughout — JSON-RPC `Ping` returns
  `pong`, `GUI.GetProperties` reports `currentwindow: {id: 10000, label:
  "Home"}` and the correct skin. It thinks it is drawing the home screen.

**The signature**, from Kodi's own log, in every failing case:
```
UpdateSizeVariables: Surface size changed: 0x0 -> 2560x1440
UpdateSizeVariables: Surface size changed: 2560x1440 -> 2550x1397
```
It takes the full screen, is resized down to **2550x1397**, and never recovers.
With no shell running the second line is followed by
`2550x1397 -> 2560x1440` and it renders fine. **The failure is the missing
recovery, not the resize itself.**

**Ruled out — do NOT re-test these:**
- **The bar's exclusive zone.** Set to a permanent 0 (`hyprctl monitors` shows
  `reserved: 0 0 0 0` at all times) and the shrink STILL happens.
- **Binding-order transient** where `launching` cleared before `state` was set,
  briefly reasserting the zone. Fixed (state is now set first) — didn't help.
- **`videoscreen.fakefullscreen`.** Flipped false -> true (windowed fullscreen,
  the Wayland-friendly mode) — didn't help.
- **A saved window size in guisettings** — there is no `windowwidth`/
  `windowheight` setting in the profile.
- **The Flatpak sandbox / GPU.** GL initialises correctly inside it (Mesa 26.1.5,
  Iris Plus 640, OpenGL 4.6, native Wayland, `xwayland: false`).

**Unexplained and worth attacking first:** where does **2550x1397** come from?
It is 10px narrower and 43px shorter than the screen, which matches no gap,
bar height or reservation in this config.

**Bisect hint:** native Kodi rendered CORRECTLY with the shell running earlier
the same day, at 4K (screenshot exists). So the regression arrived with either
the 1440p switch or one of the shell changes made after it. Testing native Kodi
+ shell at 3840x2160 would split that in one step.

**Next hypothesis to test:** the `nuc-tv-shell-grid` layer surface (fullscreen,
layer Top) maps/unmaps around the app launch, and that may make Hyprland send
Kodi a configure event it mishandles. Try making `gridWindow` never unmap —
hide its contents instead of setting `visible: false` — and see if Kodi
recovers its surface size.

**Further eliminations, same day — the picture narrowed considerably:**
- **Not resolution.** Identical at 4K and 1440p. The loss is a CONSTANT
  **10px wide / 43px tall** at both: `3840x2160 -> 3830x2117` and
  `2560x1440 -> 2550x1397`. That constant is the strongest remaining clue and
  matches no gap, border or reservation found so far.
- **Not the grid surface covering it.** When Kodi is black, `hyprctl layers`
  shows ONLY `nuc-tv-shell-bar` mapped — the grid is correctly unmapped and
  the state is `app_running`. Kodi's window is the full 3838x2158.
- **Not gridWindow's exclusive zone** either. It was missing an explicit
  `exclusiveZone: 0` (taskbarWindow had one, gridWindow didn't) — added, and
  `reserved` is `0 0 0 0` even with the grid mapped. Still black. The fix is
  kept because it is correct regardless.
- **Killing Quickshell while Kodi is already black does NOT restore it.** Once
  Kodi has resized down it stays black permanently. So the shell is not
  *covering* Kodi — it is causing an unrecoverable state at startup.

**Refined model of the bug**: the shrink to (screen −10, −43) happens in BOTH
cases, with and without the shell. Without a shell, a further configure
follows (`2550x1397 -> 2560x1440`) and Kodi renders. With the shell running,
that second configure never arrives or is ignored, and Kodi is left rendering
into a stale surface — alive, responsive, drawing nothing.

**Next step — stop guessing, trace the protocol**:
`WAYLAND_DEBUG=1 KODI_FLAVOUR=native ~/nuc-tv-shell/apps/launch-kodi.sh 2>&1 | tee /tmp/wl.log`
once with the shell running and once without, then diff the
`xdg_toplevel.configure` / `xdg_surface.configure` sequences. The difference
between the two traces IS the bug. This is a focused hour, not open-ended.

**Meanwhile — Kodi is usable**: `~/shells/switch-shell.sh none` then launch
Kodi. It renders and runs correctly with no shell. Chromium kiosks (YouTube,
Mubi, Channel 4) are UNAFFECTED and work fine with the shell running.
