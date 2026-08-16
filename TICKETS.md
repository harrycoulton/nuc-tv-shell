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

> Completed tickets live in `docs/TICKETS-ARCHIVE.md`. This file is only
> what is still open (`[ ]`) or partially done (`[~]`).

> Completed tickets: `docs/TICKETS-ARCHIVE.md`
> Future / separate-project tickets (T-031..T-042): `docs/BACKLOG.md`
> This file is only what is open (`[ ]`) or partial (`[~]`) on the TV shell itself.


## Phase 0: Project & System Foundation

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

**Update 2026-08-15 — PCSX2 and Dolphin tiles added.** `config.json` gaming
tiles are now Steam / PCSX2 / Dolphin, reusing the `gaming` icon (no distinct
per-emulator SVGs yet). Both route to workspace 3 via
`hyprland/config/windowrules.lua`'s `emulatorApps` rule, **CONFIRMED live**
on-hardware (`hyprctl clients`, launched from ws7 with the rule already
loaded — landed on ws3 both times, verified after fixing a real bug, see
below):
- **PCSX2** — Flatpak `net.pcsx2.PCSX2`, installed `--user` (no sudo).
  `apps/launch-pcsx2.sh` runs `-bigpicture -fullscreen`. Live class:
  `pcsx2-qt`, `xwayland: false`. **BIOS not configured** — first real launch
  will hit PCSX2's setup wizard; that's on the user, not scriptable headlessly.
- **Dolphin** — native package `dolphin-emu`, already installed. **Do not
  confuse with `/usr/bin/dolphin`**, KDE's file manager, same box. Live class:
  `dolphin-emu`, `xwayland: true`. `apps/launch-dolphin.sh` passes
  `-C Dolphin.Display.Fullscreen=True`; UNVERIFIED end-to-end since Dolphin's
  render-window fullscreen only applies once a game is actually booted, and
  there's no ROM on this box yet to test with.
- **Real bug caught while writing the window rule**: `match.class` in
  `hl.window_rule` is a genuine regex, not a Lua pattern — see the comment
  by `emulatorApps` in `windowrules.lua`. A first attempt escaped the hyphen
  Lua-pattern-style (`%-`) and silently matched nothing, exact same silent-
  failure shape as the fullscreen properties documented at the top of that
  file. Worth remembering for any future rule with a `-` in the class name.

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



## Phase 5: Visual Polish — Shaders & Animations

### [~] T-021: Glass material via hyprglass + ambient background via hyprglaze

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

### [ ] T-025: App windows liquid-glass in on open

**Rewritten 2026-08-16.** The original text described a QML overlay that grows
from the tile rect to fullscreen and a smoke trail on close, and listed
`xhos/hyprfx` as a reference. Both premises are now wrong: the smoke workstream
was superseded by the liquid-glass language (see `docs/GLASS.md`), and the
mechanism the terminal workspace already uses is strictly better than a growing
overlay. The old text is preserved in `docs/TICKETS-ARCHIVE.md` if it is ever
needed.

**Description**: An application window — Dolphin, Kodi, a Chromium kiosk —
currently appears as a **hard cut**. It should materialise on the same liquid
droplet curve as everything else in the shell.

**Why nothing animates today** (diagnosed 2026-08-16, not assumed):
- Hyprland's `windowsIn` **is** enabled and live — `hyprctl animations -j`
  reports `windowsIn enabled:true speed:5 bezier:nucOutBack style:'popin 88%'`.
  A 12% pop is nearly invisible on a 1440p TV from the couch, and it is the
  wrong material anyway.
- The visible cut is **Quickshell's**, not the compositor's. On `openwindow`,
  `NavigationController` sets `state = "app_running"` in the same tick, and
  `shell.qml`'s `contentHidden` binding drops `ContentGrid.visible` to false
  **instantly**. The grid's opaque backdrop vanishes in one frame and whatever
  the compositor was doing underneath is invisible until that moment. Any amount
  of Hyprland-side tuning is fighting that hard cut, so **the animation has to
  be Quickshell-side.**
- **`hyprglass` is NOT loaded** — `hyprctl plugin list` says "no plugins loaded"
  and `~/.local/share/hyprpm` does not exist, so `hyprland/config/hyprglass.lua`
  has been returning at its own nil-guard the whole time. Do **not** make this
  ticket depend on it (and it cannot be installed from an agent session — hyprpm
  shells out to sudo). See T-021.

**The mechanism — reuse `TerminalWorkspace`, don't invent one**:
`workspaces/TerminalWorkspace.qml` already solves exactly this problem for the
kitty panes: the panes are real Hyprland windows on a lower layer, so the grid's
backdrop **stays covering the screen** and an expanding droplet-shaped hole is
punched in it per window, with a liquid rim riding the hole's edge. Symmetric on
the way out. That is a *reveal*, not an overdraw, so it can never be misaligned
with the thing it is revealing the way a separate growing overlay was.

**What to do**:
- Generalise the terminal reveal into a component (working name
  `WindowReveal.qml`) taking a list of rects, a progress source and a direction.
  `TerminalWorkspace` becomes a caller of it, not a fork of it.
- Hold the hard cut open: `contentHidden` must not flip until the reveal has
  run. Add a `revealingWindow` phase between `launching` and `app_running` and
  key the grid's visibility off it.
  ⚠ **`steppedAside` ordering is load-bearing** — see the comment in
  `NavigationController`'s `openwindow` handler. There must never be a frame
  where both `launching` and `state === "app_running"` are false, or the bar
  reclaims its exclusive zone and Kodi's surface is resized and never recovers.
  Whatever the new phase is, it must be in that disjunction from the first frame.
- Get the window's rect from `hyprctl clients` (`system/window-manager.sh list`
  already emits `x/y/w/h`), the way `nav.paneRectCache` does. **Not** from
  `Hyprland.toplevels[].lastIpcObject` — it is not refreshed when the compositor
  resizes a window. Fetch once, off the critical path.
- Seed the droplet at the **launching tile's** centre so the app appears to grow
  out of the thing that was pressed, and fall back to screen centre for windows
  that arrive from outside the shell (autostart, a script).
- Reuse `GlassReveal`'s curve and `Theme.reveal*` timings so this cannot drift
  from the tiles and the util cards.
- Close is the same run in reverse, gated on `closewindow` — but only where the
  grid is coming back. Do **not** animate on the terminal workspaces.
- Leave `windows` (resize) **off**. That leaf is the Kodi black-screen bug class;
  `windowsIn`/`windowsOut` are renderer-side and are not. See `animations.lua`.

**Acceptance criteria**:
- [ ] Opening Dolphin from the Gaming tile shows the window materialise through
      an expanding liquid droplet, seeded at the tile that was pressed
- [ ] The droplet's rim reads as glass, on the same curve as the tile reveal
- [ ] No frame of bare Hyprland background at any point in the handover
- [ ] Kodi still launches fullscreen at the full screen size and does **not**
      black-screen — check `hyprctl clients -j` reports the full monitor size,
      not 2550x1397
- [ ] Chromium kiosk (15-20s to map) still shows "Opening…" for the whole wait,
      then reveals — the reveal is on the map, not on the keypress
- [ ] Terminal workspace panes are unchanged — same reveal as before the refactor
- [ ] Escape from an app contracts back rather than cutting
- [ ] No regression in switching snappiness; nothing new shells out per keypress

**Tests**:
```bash
# The reveal is ~500ms and grim takes ~250ms, so burst rather than single-shot
# (CLAUDE.md), or stretch Theme.revealIn while testing.
for i in $(seq 1 6); do grim /tmp/open-$i.png; done

# Kodi geometry — the regression that matters
hyprctl clients -j | python3 -c "import json,sys; [print(c['class'], c['size']) for c in json.load(sys.stdin)]"

# Rapid launch/close x10, then confirm no orphaned windows and the state
# machine is back where it started
quickshell ipc -i "$ID" call nav dump
```

**Dependencies**: none blocking. Explicitly **not** dependent on T-021/hyprglass.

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

### [~] T-045: Util menu — make every action actually work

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

### [ ] T-046: Util menu — Power / Reboot / Reload Quickshell action row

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

### [~] T-048: Network and Bluetooth as usable lists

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

### [ ] T-050: Play to a WiiM Plus from the Audio Output list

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

### [ ] T-049: The shell starts on the Terminal page

**Description**: Every Quickshell start lands in `state=app_running,
workspace=5` — the terminal page — rather than on the Media workspace. Confirmed
by `nav dump` immediately after a restart, repeatedly, on 2026-08-16.

`Component.onCompleted` seeds `activeWorkspace` from
`Hyprland.focusedWorkspace`, and on this box that is wherever the terminals
are, because they are the only windows that are always running. There is then a
deliberate promotion to `app_running` when a real window is already mapped on
arrival.

**Decide whether this is a bug.** It may be exactly right for a shell restart
mid-session (you were on the terminal, you get the terminal back). It is
probably wrong at boot, where a TV should come up on Media. Those two cases are
indistinguishable in the current code.

**Not the same thing as** the launch flash fixed on 2026-08-16 — that one was
`syncWorkspace` following the compositor during the grab handover. This is the
start-up seed. They present similarly ("it shows the terminal page") which is
why they are written down separately.

**Dependencies**: none

---

### [ ] T-047: Util menu — activation model and feedback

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
