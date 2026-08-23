# NUC TV Shell — completed tickets (archive)

> Split out of `TICKETS.md` on 2026-08-15 to keep the live ticket file small.
> Nothing here is actionable; it is kept for the acceptance criteria and the
> verification notes, which record how things were actually tested.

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


## Phase 7: Stretch Goals (Future)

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

## Phase 5: Visual Polish — Shaders & Animations

### [x] T-022: Liquid bleed focus indicator

> **Closed 2026-08-16 — already shipped, under a different name.** Everything
> below was built as `components/Mercury.qml` driving `shaders/mercury.frag`,
> not as the `FocusIndicator.qml` + `metaball.frag` this ticket specifies.
> Those two files were never implemented and have been deleted as dead stubs.
>
> What actually shipped is more than the ticket asked for: the ticket wanted a
> metaball SDF blending a source and destination rect, and Mercury runs THREE
> soft bodies on separate springs, smooth-unioned in the shader, so the union
> stretches into a bridge behind the lead body and the bridge pinches off as it
> settles. Directional stretch is there too, as velocity-derived squash folded
> into the ellipse radii. And the body is real liquid glass rather than a flat
> tint — it refracts the shared blurred backdrop (see `docs/GLASS.md`).
>
> The one criterion NOT met is "at rest: focused tile has a clean glowing
> border", and deliberately: a hard ring around the selection was tried on
> 2026-08-15 and removed the same day on the user's call, because it competes
> with the droplet for the job of saying where you are.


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

### [-] T-023: Smoke dissolve workspace transition

> **Closed 2026-08-16 as NOT DOING.** Superseded by the liquid-glass language.
>
> This is not a deferral. The smoke workstream was replaced by glass during the
> 2026-08-15 visual pass, and the replacement is already in and working: every
> element materialises individually on the shared `GlassReveal` curve, staggered,
> so a page ASSEMBLES instead of dissolving as one sheet. `docs/GLASS.md` records
> why the single fullscreen pass this ticket describes was the wrong shape — it
> read as a shimmer or a stutter, and it made per-element timing impossible.
>
> Building smoke now would put a second, contradictory transition language into
> a shell that already has one. `shaders/smoke.frag` was an empty stub and has
> been deleted, as has `components/SmokeTransition.qml`.
>
> Reopen only if the user asks for smoke specifically, and treat it as a
> replacement for the glass reveal rather than an addition to it.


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

### [x] T-024: Selector bar polish

> **Closed 2026-08-16.** The bar itself was finished during the 2026-08-15 skin
> pass — glass pill, correct active/inactive contrast, and instead of the
> "sliding pip" this ticket describes, the mercury droplet flows between icons,
> which is the same idea done better and is the skin's signature motion.
>
> **The VPN dot was built and then REMOVED at the user's request** ("remove the
> dot from the bar I don't like it", 2026-08-16). Do not rebuild it. The bar
> carries no VPN state; the full readout in the grid's bottom-right status block
> is the only one.
>
> That request came with a real bug report, which was fixed instead — see the
> T-024 note in `STATE.md`: the status block's signal meter was **permanently
> stuck at one bar**.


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

### [x] T-025: App windows liquid-glass in on open

> **Built and hardware-verified 2026-08-16.** Implementation notes in
> `STATE.md`; the mechanism is `components/WindowReveal.qml`.
>
> Verified on the real hardware, not from logs:
> - **Dolphin launched from the Gaming tile** materialises through an expanding
>   rounded-rect hole in the grid's backdrop, khaki meniscus riding its edge.
>   Captured with `grim` mid-reveal.
> - **Kodi still comes up at `[0,0] 2560x1440 fullscreen 2`** — the regression
>   this ticket names. Not 2550x1397. Screen mean luminance 41.8, so it is
>   rendering, not black-screening.
> - **Phase sequencing polled across a launch**: `grid` -> `launching` (held for
>   the whole ~1.2s app start) -> `app_running` + `reveal on` -> rects arrive
>   ~90ms later -> reveal opens. There is no frame where the grid is hidden
>   before the reveal runs.
> - **Escape/Home contracts** rather than cutting, and does so WITHOUT delaying
>   the close.
> - **Terminal panes unchanged** after being refactored onto the shared
>   component.
> - Rapid launch/close left no orphaned windows and the state machine back where
>   it started.
>
> One defect was found and fixed during verification: `syncWorkspace` only
> ignored compositor events while `launching` was set, and that flag is cleared
> in the same tick the reveal starts — so a workspace event landing mid-reveal
> moved `displayedWorkspace` and the droplet cut its hole in the wrong page.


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

### [x] T-026: Tile styling & icons

> **Closed 2026-08-16 — satisfied by earlier work, never marked.** Verified from
> a `grim` capture of the Media grid: four tiles, app-specific mono SVG icons
> (Kodi, YouTube, Channel 4, Mixxx — the generic placeholders went in `4de622d`),
> sharp at 1440p, glass bubbles, focused tile visibly brighter and lifted with
> the mercury droplet pooled behind it, grid centred and evenly spaced.
>
> **Tile LABELS are deliberately off** and this ticket's "labels readable from
> 2-3m" criterion is therefore superseded, not failed — see the header comment in
> `ContentGrid.qml` (`workspaceHeader: false`, no tile labels: "that is the doc's
> call, not an oversight"). The icons carry it. Do not add labels back without
> asking.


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

### [x] T-027: Background & ambient visuals

> **Closed 2026-08-16 — satisfied by earlier work, never marked.** Option B, the
> animated one: `shaders/animated_background.frag` via `AnimatedBackground.qml`,
> drawn by `Backdrop.qml` on both the wallpaper layer and the grid's cover.
> Confirmed visible in a `grim` capture as a slow drift of dark khaki, green and
> amber verticals on near-black, clearly readable behind the glass without
> competing with the tiles.
>
> Two things worth keeping in mind, both already recorded in `STATE.md`:
> **this is the shell's single biggest GPU cost** — measured as the bottleneck,
> above the blur — and the wallpaper and grid surfaces must never run two
> independent instances of it, which is why they share a master clock.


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

### [x] T-020: Remove dev keybinds

> **Done 2026-08-16.** The `for i = 1, NUM_WPM` bind loop is gone from
> `binds.lua`. Verified against `hyprctl binds -j` after a reload rather than by
> pressing keys: the only digit bind left is Super+7, and Super+Q, Super+Return,
> Super+D, the four focusbar binds, Super+Shift+Escape and Super+Shift+R are all
> still present. Selector navigation still drives the compositor — round-tripped
> ws6 -> ws5 -> ws4 -> ws5 through `nav key` with `hyprctl activeworkspace`
> following each time.
>
> ws7 is untouched, as this ticket's own note requires — and it is also what
> makes the removal safe. It is the one workspace Quickshell cannot reach with
> Left/Right, so no shell bug can strip access to it, and it always has a
> terminal. The full escape path is now written into `binds.lua` itself.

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

### [x] T-015: DJ workspace

> **Closed 2026-08-16 on the user's call**: "The dj audio tile looks good, I
> don't think it needs any work."
>
> That also closes the long-running open thread about the THIRD TILE. The
> ticket asked for a RekordBox alternative, RekordBox has no Linux build, and
> the options recorded in STATE.md were Mixxx's own library management, a
> dedicated library tool, or RekordBox under Wine/Bottles. **None of them are
> being pursued** — the workspace is finished as it stands. Do not re-open this
> to "complete" the third tile.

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


### [x] T-044: Move Kodi off system Python 3.14 (Flatpak)

> **Done — confirmed 2026-08-16.** `flatpak list` reports `tv.kodi.Kodi`
> 21.3-Omega (stable, user install) and `apps/launch-kodi.sh` has
> `DEFAULT_FLAVOUR="flatpak"`, falling back to native only if the Flatpak is
> missing. The Flatpak carries its own Python, so the system's 3.14 is out of
> Kodi's path.
>
> Verified end to end in the same session by T-025's regression check: Kodi
> launched from the Media tile, came up at [0,0] 2560x1440 fullscreen 2, and
> rendered (screen mean luminance 41.8 — not the black-screen failure).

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


### [x] T-049: The shell starts on the Terminal page

> **Decided and built 2026-08-16.** The ticket asked whether this was even a
> bug. The user's answer: "we should land to the media page when possible."
>
> Resolved as: no real app anywhere -> home (`workspaces[0]`, i.e. Media) in
> "selector"; a real app on a NON-terminal workspace -> that workspace, in
> "app_running". The terminals deliberately do not count as something to come
> back to — they are always running, so counting them means never going home.
>
> Verified by restarting Quickshell in both states. **Boot itself is still
> unverified** — that needs the deferred reboot, and the boot path differs
> (terminal-layout.sh is throwing focus around at the same time, which is why
> the check is deliberately 1.6s late).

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

### [x] T-003: NordVPN setup & configuration

> **Closed 2026-08-16 on the user's call**: "003 looks fine, mark done."
>
> The VPN itself is live and correct — Connected, United Kingdom / London,
> NordLynx, kill switch enabled, ~31-36ms, and `lan-discovery on` (needed for
> T-050's AirPlay discovery; leaving it off makes the kill switch drop all
> local-subnet traffic). What was incomplete was the *setup script*, and since
> the box is built and running, finishing a script that provisions it again was
> never going to be worth doing.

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


### [x] T-007: Hyprland window rules

> **Closed 2026-08-16.** The outstanding part was that class regexes had been
> derived from documentation rather than captured from live windows. Every one
> that could be checked without a login now has been, by launching each app onto
> a scratch workspace and reading `hyprctl clients -j`:
>
> | app | class | native Wayland? |
> |---|---|---|
> | Kodi | `Kodi` | yes |
> | Mixxx | `org.mixxx.Mixxx` | yes |
> | Nicotine+ | `org.nicotine_plus.Nicotine` | yes |
> | Steam | `steam` | **no — XWayland** |
> | PCSX2 | `pcsx2-qt` | yes (earlier) |
> | Dolphin | `dolphin-emu` | no (earlier) |
>
> Two findings worth keeping:
> - **Mixxx's `.desktop` file lies.** It declares
>   `StartupWMClass=org.mixxx.mixxx`, all lowercase, which would not match the
>   case-sensitive rule. The live window is capital-M. Do not "correct" the rule
>   from the desktop file.
> - **Steam is XWayland**, unlike every other verified app here.
>
> Still unverified, and noted as such in `windowrules.lua` rather than claimed:
> `steamwebhelper`, `steam_app.*` and `gamescope`. All three need Steam to be
> signed in — it is not, the only window it maps is "Sign in to Steam" — and
> `steam_app.*`/`gamescope` additionally need a game actually running.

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


### [x] T-014: Media workspace

> **Closed 2026-08-16 on the user's call** ("14 dne").
>
> Kodi, YouTube, Channel 4 and Mubi all have tiles with app-specific icons, and
> the workspace's window rules are verified live (see T-007). Kodi was
> end-to-end verified the same day by T-025's regression check: launched from
> the tile, came up at [0,0] 2560x1440 fullscreen 2, and rendered.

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


### [x] T-017: Gaming workspace

> **Closed 2026-08-16 on the user's call** ("as is 17").
>
> Steam, PCSX2 and Dolphin have tiles with app-specific icons, and all three
> class rules are confirmed against live windows (see T-007). Dolphin was
> verified launching from its tile during T-025's work.
>
> Note for whoever uses it next: **Steam is not signed in.** The only window it
> maps is "Sign in to Steam", which is also why `steamwebhelper` and
> `steam_app.*` remain unverified in the window rules.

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

## Closed 2026-08-20 (the week's UAT pass)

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

---

### [x] T-004: VPN quality monitoring & auto-rotate daemon
> **CLOSED 2026-08-20 — the user's UAT: "VPN monitor works."** The two sub-items
> the ticket left genuinely absent (no systemd unit, started from Hyprland's
> autostart instead; no latency-based rotation) were accepted as they are rather
> than built. If either becomes a problem it is a new ticket.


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

---

### [x] T-021: Glass material via hyprglass + ambient background via hyprglaze
> **CLOSED 2026-08-20 — hyprglass survives a reboot.** The one unproven claim on
> this ticket is now proven. The user confirmed they did not load it by hand
> ("I didn't touch hyprglass"), and it was independently checked on a box booted
> at 12:30 that day: `hyprctl plugin list` reported hyprglass v1.0.0 some three
> and a half hours later, with Quickshell started 12:31. `system/load-hyprglass.sh`
> running from `hyprland.start` does its job.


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

---

### [x] T-045: Util menu — make every action actually work
> **CLOSED 2026-08-20 — the user's UAT: "UTIL reboot logout and poweroff all
> work great."** That was the whole remainder: the three destructive actions only
> the user could safely test. `logout` via `hl.dsp.exit()` is confirmed working
> on hardware.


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

---

### [x] T-051: GeForce NOW & Mubi run VPN-free, everything else stays on VPN
> **CLOSED 2026-08-20 — the user's UAT: "geforce is looking good."** The
> remaining test was launching through the actual tile from the couch, and it
> passes.
>
> ⚠ **The user spoke only about GeForce NOW.** The Mubi half of the split shares
> `vpn/vpn-exception.sh` and the same launch pattern, but was not separately
> confirmed. If Mubi misbehaves, raise it as a new ticket rather than reopening
> this one — the exception mechanism itself is proven.


> **UAT.** Now includes a visible notice (glass toast, GeForce NOW/Mubi tiles
> unaffected otherwise) and two real bugs found and fixed by testing this live
> rather than trusting the code on inspection — see "The notice, and what
> testing it found" below. Still not launched through the actual tile from the
> couch, which is the remaining real test.

**Description**: The user wants NordVPN on for everything **except** GeForce
NOW (latency-sensitive cloud streaming) and Mubi (regional catalogue) —
raised 2026-08-18. A true IP-based split tunnel is not possible for either:
NVIDIA does not publish fixed GeForce NOW server ranges (sessions land on
dynamic data centers), and Mubi's CDN ranges aren't published either — both
confirmed by search, not assumed. Landed instead as a per-launch VPN
exception, scoped to exactly these two apps' launch scripts.

**What was built**:
- `vpn/vpn-exception.sh` — shared helper (`vpn_exception_start` /
  `vpn_exception_end`), sourced by both launch scripts. Drops the tunnel
  **and** the kill switch (kill switch alone blocks all traffic while
  disconnected, so both have to go), restores both on exit via `trap`.
  Reference-counted by PID under `/tmp/vpn-exception.d/` so GeForce NOW and
  Mubi open at once don't reconnect the VPN out from under each other.
  Refuses to drop the tunnel if Kodi is mid-stream (same hazard
  `nord-monitor.sh`'s `kodi_is_playing` guard exists for — duplicated here
  since that script is a daemon loop, not a library) — launches the app over
  the tunnel instead and warns on stderr rather than blocking the launch.
- `vpn/nord-monitor.sh` — the daemon reconnects any disconnect within ~30s by
  design ("we always need to be on one"). Added a guard so it backs off
  instead of fighting an active exception, checked via the same sentinel dir.
- `apps/launch-geforcenow.sh`, `apps/launch-mubi.sh` — call
  `vpn_exception_start` before launch, `vpn_exception_end` on exit (`trap`,
  so a crash still restores VPN). `launch-mubi.sh` had to stop `exec`-ing
  chromium — something has to stay alive after the app exits to put the VPN
  back, same reasoning `launch-geforcenow.sh` already had for
  `freeze-background.sh`.

**Verified 2026-08-18, from a terminal** (not via own logging — real external
state, per CLAUDE.md rule 3):
- Started an exception → `nordvpn status` genuinely went to Disconnected,
  `nordvpn settings` genuinely showed Kill Switch disabled.
- Waited past the monitor's own ~30s reconnect window → still disconnected,
  confirming the new guard actually holds it off, not just that the code
  exists.
- `curl ifconfig.me` returned a different exit IP during the exception than
  outside it — real traffic left the box directly, not just a reported flag.
- Ended the exception → reconnected to a UK server, kill switch re-armed,
  confirmed via `nordvpn status` again.
- The running `nord-monitor.sh` daemon (PID 942) was killed and restarted
  from `vpn/nord-monitor.sh` directly, since editing the file on disk does
  not change an already-running process's loop body.

**The notice, and what testing it found (2026-08-18)**: the user asked for a
visible signal — the existing bottom-right VPN status block
(`VpnStatusIndicator.qml`) lives in `ContentGrid`, which **unmaps in
`app_running`** — exactly the state GeForce NOW/Mubi are in the whole time
they're open, so it was never actually visible for the one thing this ticket
is about. Added `components/Notice.qml`, a glass toast on the same
`GlassReveal` curve as everything else, living in `BarWindow` instead (the one
window that stays mapped in every nav state). Driven off the existing
`vpnConnected` poll in `NavigationController` — no new IPC surface, no new
poller — via a new `vpnNotice(string)` signal fired on a real transition
(guarded against firing on the initial load).

Getting this VERIFIED, not just written, surfaced two real bugs — both found
by actually triggering the exception live, not by reading the code:

1. **The QML change didn't take effect on Quickshell's live hot-reload.**
   Three attempts to trigger the notice (one blind 2s wait, one 12s wait, one
   timing-corrected 2.6s wait synced to the poll) all showed nothing, even
   though `/tmp/vpn-status.json` correctly reflected the disconnect each time
   and the log showed no errors. A full restart (`pkill -x quickshell; setsid
   quickshell &` — confirmed by CLAUDE.md as safe, does not touch terminals)
   fixed it immediately. Root cause not fully diagnosed — logged so the next
   person doesn't lose the same afternoon: **a live-reloaded signal added to
   an existing component may not wire up its `Connections` handler until a
   real restart**, even when the file watcher clearly re-scanned it (confirmed
   in the log: `Notice 1.0 Notice.qml` was registered).
2. **`vpn/vpn-exception.sh`'s reference count was not liveness-checked** —
   `find "$EXC_DIR" -type f | wc -l` counts a holder's PID file whether that
   process is still alive or not. A holder that dies without reaching its own
   `vpn_exception_end` (crash, `kill -9`, or — exactly how this was caught — a
   one-shot test invocation with no process left alive to call it) leaves an
   orphaned file that **permanently wedges the count above zero**, so no
   future launch's `end()` ever restores VPN again. Reproduced live: it left
   the box genuinely disconnected with the kill switch off. Fixed by checking
   `kill -0` on each PID in both `vpn-exception.sh` (`live_holder_count`) and
   `nord-monitor.sh`'s own guard (`vpn_exception_live_holder_exists`) — a dead
   holder's file no longer counts, and is pruned when found.
3. **Found while fixing #2**: `nord-monitor.sh`'s own "a dropped tunnel gets
   reconnected" fallback only ever called `nordvpn connect` — it pre-dates
   this ticket, from when nothing but a real network fault ever disconnected
   the tunnel, so the kill switch never needed restoring alongside it. Once
   `vpn-exception.sh` can legitimately leave the kill switch off, that
   fallback firing (e.g. for a dead holder, per #2) reconnected the VPN but
   left the box **connected with the kill switch still disabled** —
   discovered live, not inferred. Fixed: that path now also runs `nordvpn set
   killswitch on`. Reproduced the exact dead-holder scenario again afterward
   and confirmed both connection and kill switch self-heal together.

Both notice states (drop and restore) confirmed with real screenshots after
the restart — the glass pill materialises center-bar reading "VPN off — kill
switch disabled" / "VPN restored — London", same material as the rest of the
shell.

**Follow-up, same day**: user feedback after seeing it — bigger, and fires on
reconnect too, and move it below the bar.

- **Reconnect-while-still-connected now fires too**, not just off↔on. Added
  `vpnServer` tracking (hostname, not shown in the readout — city alone isn't
  enough, a rotation can land in the same city on a different server) so
  `nord-monitor.sh`'s BBC-block rotation (`nordvpn connect` while already
  connected — `connected` never goes false) is caught as "VPN reloaded —
  London", distinct from "VPN restored". Verified by synthetically rotating
  the server field while forcing `connected: true` throughout — confirmed
  the reload message fires and the restore message does not.
- **Sized up twice** — 60px/18px, then 84px/26px, then (user: "BIGGER")
  120px/40px-equivalent. Confirmed each step by screenshot rather than
  guessing at a number that reads right from the couch.
- **Moved out of `barWindow` entirely, into its own overlay layer window**
  (`nuc-tv-shell-notice`), rather than just repositioning within the bar.
  `barWindow`'s height is fixed across states ON PURPOSE — its own header
  names the reason: a changing exclusive zone resizes every tiled window by a
  frame, the exact bug class behind the Kodi black-screen incident — so
  growing it to make room below the pill was not an option. The new window
  mirrors `taskbarWindow`'s existing pattern (`exclusiveZone: 0`, `Overlay`
  layer, always mapped, click-through `Region` mask) and carries its own
  small blurred backdrop plate — `barGlass`'s texture only covers
  `barWindow`'s own pixels, so it could not be reused for a surface sitting
  below it. One real bug caught before it shipped: the plate's `offsetY` was
  first written as `barSurfaceHeight` (reasoning "skip past the bar's own
  region"), which was backwards — the new window is anchored top like the
  bar, just taller, so its origin already lines up with the real screen
  origin at 0. Caught on re-reading the composition math before testing, not
  after. **Observed but not fully explained**: Hyprland placed the mapped
  layer at real y≈244 rather than the anchored y=0, on its own — the content
  underneath was positioned to compensate (see `Notice`'s `y` binding against
  `Theme.barSurfaceHeight`) and the screenshot confirms the pill lands
  correctly below the bar, but the auto-placement itself isn't understood
  well enough to write down as fact. Worth another look if a future change to
  this window's geometry produces a surprise.

All three confirmed together in one screenshot: larger pill, clearly below
(not overlapping) the selector bar, glass material intact.

**Still open — the real test**: launching GeForce NOW and Mubi through their
actual tiles from the shell, not by sourcing the helper directly in a
terminal. Confirm the app itself gets a usable connection (GeForce NOW
especially — this was the whole point, latency/streaming quality), and that
the VPN visibly comes back (bottom-right status block) when each is closed
normally and when force-closed.

**Acceptance criteria**:
- [x] `vpn/vpn-exception.sh` drops tunnel + kill switch and restores both,
      verified against real `nordvpn status`/`settings`, not just exit codes
- [x] `nord-monitor.sh` does not fight an active exception
- [x] Concurrent GeForce NOW + Mubi doesn't reconnect VPN until the last one
      closes (reference-counted by design; not separately hardware-tested)
- [x] Refuses to drop the tunnel while Kodi is playing
- [x] A visible notice fires on real VPN state transitions, in the shell's own
      glass material, confirmed by screenshot in both directions
- [x] A dead exception holder (crash, or nothing left alive to call `end()`)
      self-heals to fully connected + kill-switch-armed, not just reconnected
      — reproduced live before and after the fix
- [ ] Launched for real from the shell tile, both apps, notice confirms drop
      and restore
- [ ] GeForce NOW streaming quality/latency actually improves off-VPN — the
      reason this ticket exists in the first place

**Dependencies**: T-004 (nord-monitor.sh)

---

## Phase 7: Stretch Goals (Future)

---

### [x] T-053: The PC dock's mouse controls don't work
> **CLOSED 2026-08-20 — the user's UAT: "It works pretty much perfectly!!"**
> Tested from the couch after the three fixes below.
>
> **Two asks from the original scope were dropped by the user, not built.**
> "We can leave things open when going home tbh, it's fine as it is." Windows
> staying open on the PC workspace is now the intended behaviour, which is also
> what UX-001 decided for that workspace for its own reasons. The
> minimise-on-Home and tile-to-fit ideas moved to `docs/BACKLOG.md` as **T-062**,
> explicitly non-essential.


> **Worked 2026-08-20. THREE separate bugs, two fixed, one needs a decision.**
>
> **A. The dock surface had never received a pointer event** — FIXED
> (`dfe9205`). `mask: nav.isPCWorkspace ? null : taskbarClickThrough` looks
> right and is not: Quickshell applies a mask's input region on creation and on
> assignment of a Region, but assigning `null` afterwards does **not** clear a
> region already applied. The shell starts on Media, so the empty region went on
> at creation and stayed for the surface's whole life. Fixed by keeping one
> Region and resizing it. Verified both ways with a virtual pointer over
> `/dev/uinput` — hover, PointingHandCursor, the click reaching the log, and
> click-through still working off the PC workspace.
>
> **B. The keyboard grab blocked the mouse** — FIXED (`f9b5441`).
> While `barWindow` holds `WlrKeyboardFocus.Exclusive`, Hyprland routes pointer
> input to that surface, so no other layer surface gets mouse events. The bar
> holds the grab in SELECTOR and GRID state and releases it in `app_running`.
> **So the dock is only mouse-live while an app is running and focused** — and
> pressing Home, which is how you get to the dock, is exactly what puts the
> shell back into selector state and kills the mouse again.
>
> Proven three ways on the same pixel of the same surface: dead in selector,
> live in `app_running`, and live in selector once the grab is released by hand
> via `quickshell:release`. **`misc:layers_hog_keyboard_focus = false` does not
> help** — tested, the capture is intrinsic to exclusive keyboard
> interactivity on Hyprland 0.56.2.
>
> **The fix**: the grab moved to `taskbarWindow` for EVERY workspace, and the
> bar never takes it. Key handling is now `components/NavKeyCatcher.qml`, used
> by both surfaces, so the RII-KEY-DETECTED diagnostic lives in one place.
>
> ⚠ **A per-workspace swap was tried first and does NOT work.** Bar owns the
> grab normally, dock owns it on PC: walking off the PC workspace handed it
> back, the bar reported Exclusive, and every real key was dropped from there
> on. Re-asserting QML activeFocus on the handover did not recover it — the
> failure is in the compositor's layer-focus handling, not in QML. **One
> surface owns the grab, always. Do not reintroduce the swap.**
>
> Nothing is lost by the grab living on a 187px strip: it is not about
> geometry. The only consequence is that the pointer is captured there rather
> than by the bar in selector state — and in selector state nothing outside the
> dock was ever clickable anyway, because the bar was capturing it.
>
> **C. Restore refused itself for every minimized window** — FIXED (`0fb1cf7`).
> Independent of A and B: `window-manager.sh restore` focused the window before
> moving it, and a window on the invisible shelf cannot be focused, so the guard
> never matched. `hl.dsp.window.move` **does** honour an explicit
> `window = 'address:...'` selector on this build, contrary to the script's own
> header note — verified by control test. Round trip now verified: minimize
> parks on ws99 with the view held on ws4, restore brings it back.
>
> **Verified end to end** with a virtual keyboard and pointer over
> `/dev/uinput`, so events take the real libinput path (`nav key` IPC bypasses
> the Wayland grab and proves nothing here). The user's own sequence — click
> LAUNCH APP, real Escape out of rofi, click the dock — works, where it was
> dead after rofi before. Minimise/restore round trips from the mouse. Seven
> consecutive real arrow presses walked ws4 -> 1 -> 5 across the PC boundary
> both ways, and the grab still releases in `app_running` (a key with Chrome
> focused goes to Chrome), which is what the Kodi black-screen fix depends on.
>
> ⚠ The qslog **dedupes identical lines**, so counting RII-KEY-DETECTED is not
> a reliable "did this key arrive" test for repeated presses. Use the effect.
>
> **Still to do**: the two behaviour changes the user asked for, which are not
> bugs — Home should minimise everything, and open windows should tile to fit.
> Neither is started.
>
> **Not verified, needs UAT**: launching a real app (Kodi especially). The grab
> release condition is unchanged and was shown to work, but only Chrome was
> exercised — no fullscreen negotiation was tested.
>
> ⚠ `barWindow` and `gridWindow` use the same `cond ? someRegion : null` mask
> shape that caused A. Neither has ever wanted pointer input so neither shows a
> bug today, but the trap is armed in both. Left alone deliberately.


**Three reports from the user that are probably one bug**:

- "minimising and reopening tabs in the pc area. I can't click on them to reopen
  them, they seem to close."
- "If I press home with chrome open, I struggle to reopen it."
- "When I mouse over the open programs, the minimise and close buttons don't
  work."

**What the user wants the dock to be**, in their own terms:

1. Click a program in the taskbar and it opens/focuses.
2. However many are open, they resize to fit the window.
3. Minimise minimises; clicking the minimised item reopens it.
4. Close closes it.
5. **Home minimises everything** rather than leaving windows stranded.

**Read this before touching code — most of it is already built:**

- **The handlers exist.** `PCTaskbar.qml` wires pill-click -> `nav.focusApp`,
  minimise -> `nav.minimizeApp`, close -> `nav.closeApp`, and the minimised tray
  has restore and close. Each button's `onClicked` sets `mouse.accepted = true`.
  This is **not** a missing feature — something eats the clicks, or the wrong
  action runs.
- **Pointer input should be reaching the surface**: `shell.qml:867` sets the
  taskbar window's mask to `null` on the PC workspace (interactive) and to a
  click-through Region elsewhere. Confirm that at runtime rather than trusting
  the binding.
- ~~**Prime suspect — a layer above it eats the clicks.**~~ **Disproven
  2026-08-20.** `hyprctl layers` puts the taskbar on **overlay** and the grid on
  **top**, and overlay is the higher layer, so the grid was never over the dock.
  The real causes are A/B/C above.
- **Minimise/restore itself is sound.** `window-manager.sh` parks on
  **workspace 99**, not `special:minimized` (UX-004 — special workspaces are a
  one-way trip on this build), and every targeted move is a single Lua
  expression that re-reads the active window and refuses to move the wrong one.
  ⚠ **Two stale comments say otherwise and will mislead you**:
  `system/window-manager.sh:7` and `PCTaskbar.qml:274` both still say
  "special:minimized". Correct them while you are in there.
- **"They seem to close" is worth taking literally.** Check whether a click on a
  pill reaches `closeApp` instead of `focusApp` — a hit-test problem inside the
  pill is a different bug from a dead surface.

**Verify with the log, not by reasoning.** Every handler already `console.log`s
("Dock: app pill clicked", "Dock: minimize/toggle clicked", "Dock: close
clicked"). Read the qslog and see which fires, if any. That one observation
splits "clicks never arrive" from "the wrong action runs".

**Item 2 (windows resize to fit) is separate work** from the click bug and may
deserve its own ticket once clicking works — the PC workspace has no tiling
policy today.

**Acceptance**: from the couch — open three apps, click each in the dock to
raise it, minimise and restore each from the tray, close one, then press Home
with all of them open and find them all minimised and restorable.

**Blocks**: T-060.

---

---

### [x] T-056: HDMI is not offered as an audio output
> **CLOSED 2026-08-20 — the user's UAT: "56 works fine."** Sound reaches the
> TV. The open design question (should HDMI be the boot default?) was not
> pursued — analog remains the card default and the user picks from the menu.


> **BUILT 2026-08-20 — UAT is your ears.** `settings.sh`'s audio section now
> lists the card's other available output profiles alongside the sinks, so
> "Digital Stereo (HDMI)" appears in the Audio Output list and picking it
> switches the card profile. Verified live in both directions: analog -> HDMI
> swaps the sink and moves the default and any playing streams onto it, the
> microphone survives (the `+input:` variant is preferred for exactly that
> reason), and HDMI -> analog restores the starting state. The box was left on
> analog, where you had it.
>
> **What is NOT verified is that sound comes out of the TV** — that needs ears.
> Everything up to the speaker is confirmed.
>
> Still open as a design question: **should HDMI be the boot default?** Right
> now analog wins because that is the card's default profile.


"I have a 3.5mm audio cable plugged in — why is it that I can't change the
output to hdmi? Why aren't those devices available?"

**Root cause found 2026-08-20, and it is not a UI bug.**

The box has exactly one sound card, `alsa_card.pci-0000_00_1f.3`, and its
**active profile is `output:analog-stereo+input:analog-stereo`**. On this card a
profile exposes one output at a time, so while the analog profile is active
**there is no HDMI sink in PipeWire at all** — `pactl list short sinks` returns
only the analog output and the WiiM. The util menu's Audio Output list
enumerates *sinks*, so it structurally cannot show HDMI. Nothing is wrong in the
QML; the device genuinely isn't there to list.

The hardware is fine and the TV is present:

- `aplay -l` shows `card 0: PCH, device 3: HDMI 0 [SAMSUNG]` — the TV is on HDMI 0.
- `pactl list cards` reports port `hdmi-output-0: HDMI / DisplayPort` as
  **available**, and profiles `output:hdmi-stereo` and
  `output:hdmi-stereo+input:analog-stereo` as **available: yes**.
- HDMI 2 and 3 report "not available" — nothing plugged into them, as expected.

**The switch that actually works** (no privilege needed):

```bash
pactl set-card-profile alsa_card.pci-0000_00_1f.3 output:hdmi-stereo+input:analog-stereo
```

Use the `+input:analog-stereo` form so the microphone input survives the switch.

**What to do**:
- Teach `settings.sh`'s audio section to offer **card profiles alongside sinks**
  in the Audio Output list, so "HDMI (TV)" and "Headphones (3.5mm)" both appear
  and choosing one sets the *profile* rather than the default sink.
- Resolve the card **by name, never by index**. ⚠ T-050 found this device's node
  ID changes when it suspends; the same discipline applies here.
- Keep the WiiM working through the existing sink path — this adds a second kind
  of entry to the same list, it does not replace it.
- The user's actual goal is TV sound. Worth asking whether **HDMI should be the
  boot default** with analog as the deliberate choice, rather than the reverse.

**Acceptance**: with the 3.5mm cable still plugged in, pick HDMI from the util
menu and hear audio from the TV; pick Headphones and hear it from the jack.

**Dependencies**: shares the Audio Output list with T-050.

---

---


## Phase 7: Couch findings, 2026-08-20 — closed

Accepted by the user in the UAT pass of 2026-08-20, with their verdicts
quoted verbatim on each. T-063 and T-059 were never built — both were
superseded by T-064 removing the workspace they were about.

---

### [x] T-052: Terminal workspaces corrupt the upper quarter on arrival

> **CLOSED 2026-08-20 — the user's UAT: *"52 seems fine"*.**
>
> ⚠ A weaker verdict than the rest of that pass, and this band has now been
> fixed three times and regressed twice. If it corrupts again, raise a NEW
> ticket and re-diagnose from scratch rather than assuming the old cause.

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

---

### [x] T-057: The bluetooth connection popup is hard to dismiss and off-style

> **CLOSED 2026-08-20 — the user's UAT: *"57 all good"*.**
>
> The glass toast replaced blueman's dialog and was accepted from the sofa.
> Shipped in `0e1e26f`, with the legibility fix in `69fd2e0`.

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

---

### [x] T-058: Volume keys and the volume popup

> **CLOSED 2026-08-20 — the user's UAT: *"58 all good"*.**
>
> Volume keys and the popup accepted. The readout overflow noted when this was
> raised drew no complaint in the acceptance pass.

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

---

### [x] T-064: Drop the 3-pane terminal workspace and reorder to six

> **CLOSED 2026-08-20 — the user's UAT: *"64 all good"*.**
>
> Six workspaces in the new order, accepted from the sofa. Shipped in `7d8608c`
> with the hardcoded-id fix in `d387508`.
>
> ⚠ Still outstanding from this ticket, and NOT covered by the acceptance:
> `NavigationController.qml`'s focus-by-title regex is still
> `nuc-(dev-)?terminal`. The box has not been rebooted since the change (the
> live kitty was still titled `nuc-dev-terminal` at 23:33 that night), so the
> `(dev-)?` must stay until it has been. Drop it after the next reboot.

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

---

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

---

### [x] T-067: Per-app scaling for the apps a global scale can't reach

> **CLOSED 2026-08-21 — the user's UAT: *"Chrome is great now as is GeForce."***
>
> `--force-device-scale-factor=1.5` was the right factor first time for both,
> and NVIDIA's CEF host **does** forward the switch rather than filtering its
> argv — which was the one genuinely unverified thing in this ticket.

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

---

### [x] T-066: Everything that isn't the shell renders too small on the TV

> **CLOSED 2026-08-21.** The last open item — the three kiosk launchers still
> carrying `--force-device-scale-factor=2` from the 4K era — was settled by the
> user on sight: *"scale factor can go to 1 now for C4, YT and Mubi."* All three
> are at 1, and their comments were rewritten so they no longer argue for a
> number the files do not use.
>
> **The whole ticket, end to end**: the display went 1440p -> 1080p, which fixed
> the system apps and both Dolphins; Chrome and the GeForce NOW client needed a
> per-app factor on top (T-067, closed); and the three TV kiosks needed theirs
> taken back *down*, because they had been compensating for a screen this box
> stopped driving in August.
>
> **The lesson worth keeping**: `--force-device-scale-factor` in this repo is
> not a preference, it is a function of the display mode. Four files carry one
> now — `launch-youtube.sh`, `launch-mubi.sh`, `launch-channel4.sh` and
> `launch-geforcenow.sh`, plus `system/chrome-flags.conf` — and a mode change
> invalidates all five at once. Each one says so in place.

> ## Accepted, except for one thing nobody has looked at
>
> 2026-08-20, on the mode change: *"Dolphin emu and Dolphin files are fine."*
> 2026-08-21, on the per-app follow-up: *"Chrome is great now as is GeForce."*
> **T-067 is closed.** Between the two, every app the user named is readable.
>
> Left at `[U]` for ONE unverified consequence, below — it is the only thing
> standing between this ticket and the archive.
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

---

### [x] T-069: The Terminal and Util pages take ~200ms longer to settle than the budget allows

> **CLOSED 2026-08-21 — the user's UAT: *"it's good."*** 180ms was the right
> number first try.
>
> **The whole arc of this ticket is worth reading before trusting any timing
> diagnosis on this project**, because it was wrong twice before it was right:
>
> 1. First pass blamed `windowRevealEndTimer` (~426ms). Wrong — `beginWindowReveal()`
>    returns early for terminal workspaces, so that timer never runs for them.
> 2. Second pass measured a real 115ms stall and proposed caching the rects to
>    remove it. Wrong again — `paneRectCache` already existed and never clears,
>    so the stall is paid once per shell start, not per arrival.
> 3. What it actually was: no stall at all on a repeat visit, just the shared
>    280ms curve reading as a wait on a page that is ONE full-screen cover
>    rather than a row of small tiles.
>
> Both wrong turns came from **trusting a comment instead of the code** — one
> claiming a fetch fired at the start of the transition when it fires 60ms after
> the swap. That comment is corrected in place. The lesson is cheap to state and
> was expensive to learn twice in one ticket: on this project, read what the
> code does before believing what the code says about itself.
>
> The jq rewrite of `window-manager.sh list` (55ms -> 15ms) survives on its own
> merits: the first terminal visit after a shell start, every app-window reveal
> (T-025 fetches per launch and does NOT use the cache), and every PC dock
> refresh.

> ## 2026-08-21, after the jq fix: *"terminal slightly delayed but better"*
>
> **Better, not done.** The 40ms that came out of the shell-out is felt; the
> remaining ~75ms stall still is too. The two levers left are written up at the
> bottom of this ticket and neither was taken unilaterally: shortening the 60ms
> settle timer needs eyes on the screen because it is T-052's exact region, and
> caching the last known-good rects removes the stall completely but breaks the
> "never reveal against geometry you have not just measured" rule that closed
> T-052. **The cache is the user's call to accept.**

> ## Earlier that day, on re-feeling it at 1080p — *"terminal feels a touch delayed"*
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
> ### ⚠ SECOND CORRECTION, 2026-08-21: the 115ms stall is FIRST-VISIT ONLY
>
> The table above is right about the cost and wrong about how often it is paid.
> **`NavigationController.paneRectCache` already exists and never clears.**
> `cachePaneRects` writes measured rects per workspace and returns early on an
> empty list, so from the SECOND arrival at a terminal workspace onward
> `terminalPaneRects()` hands back real geometry on the same frame,
> `TerminalWorkspace.haveLive` is true immediately, and the droplets start at
> the page swap with no wait at all.
>
> So the stall is paid **once per Quickshell start**, not on every arrival.
>
> **This invalidates "cache the last known-good rects" as a proposed fix — it is
> already the implemented behaviour**, and it was proposed to the user as the
> next lever. It also means the remaining "slightly delayed" is NOT a stall: it
> is the shared 194ms out + 280ms in curve, which the terminal page shows more
> plainly than any other because the whole screen is one cover closing and
> reopening over the panes rather than a row of small tiles.
>
> What misled two passes of this diagnosis was a comment on `paneGeomProcess`
> claiming the fetch fires "at the START of the transition so its ~54ms lands
> during the exit animation". It does not — `paneGeomSettleTimer` fires it 60ms
> after the swap. That comment has been corrected in place.
>
> **The jq work was still worth doing**, just not for the reason recorded: it
> speeds the first visit after a shell start, every app-window reveal (T-025
> fetches per launch and does NOT use this cache), and every PC dock refresh.
>
> ### DONE 2026-08-21: the terminal droplets now open in 180ms, not 280ms
>
> `Theme.revealInTerminal` (180) is the terminal page's own in-duration, wired
> to `TerminalWorkspace`'s `WindowReveal`. **Nothing else moved** — the bar, the
> tiles and every grid page keep `revealIn` at 280, which they are inside budget
> on and which nobody has complained about.
>
> The reason only this page differs is what it is made of, not what it costs: a
> grid page materialises as a row of small tiles each finishing in its own
> place, while a terminal page is ONE full-screen cover opening over the panes.
> The same curve reads as deliberate on the first and as a wait on the second.
>
> **The ceiling is real and is written into `Theme.qml` in place.**
> `ContentGrid`'s backdrop only EXISTS while `nav.transitioning` is true, and
> the droplet mask is only enabled then. The transition is 194ms out + 384ms in
> = 578ms, and the droplets start at the swap 194ms in — so they must finish
> before 578ms or the cover vanishes mid-reveal and the panes pop. 180 finishes
> at 374ms with ~204ms of slack; past ~380 it starts eating that slack and past
> 384 it breaks outright.
>
> The out phase was deliberately left alone: closing the droplets faster than
> the transition's own out pause just means staring at a fully closed cover for
> the remainder, which is slower, not faster.
>
> **Verified**: the shell restarted clean on it (`Configuration Loaded`, no
> binding errors, six layer surfaces back, the terminals untouched as
> `reload-shell.sh` promises). **NOT verified — and this is the whole point of
> the change — whether it actually feels better.** That is the user's eye.

> ### What is left, and why it was not done
>
> - **The 60ms `paneGeomSettleTimer`** is the rest of the stall. It exists so the
>   rects are not read before the compositor applies the terminal page's
>   exclusive zone — read too early and it returns the panes at their released,
>   full-screen size. 60ms is ~3.6 frames; two frames may be enough. **Not
>   changed without being able to watch the screen** — this is T-052's exact
>   region.
> - ~~**Caching the last known-good rects**~~ — **already implemented**, see the
>   correction above. `paneRectCache` has done this all along. Nothing to do.
>
> And note what the existing cache means for the T-052 invariant: the shell DOES
> already reveal against geometry measured on a previous visit. It gets away
> with it because those rects were measured, not predicted — which is the real
> distinction that ticket drew, sharper than "always re-measure first".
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

---

---

### [x] T-055: The bar doesn't take control back after rofi exits — **CRITICAL**

> **CLOSED 2026-08-21 — the user, on the physical Rii: *"Works!!"***
>
> Open since 2026-08-15, reopened once, and **three different mechanisms were
> proposed before the right one**. The user disproved two of them on hardware.
> That record is the reason this entry is long.

*"needing to click on waybar to control it again after exiting rofi."*
("waybar" means the **selector bar** — there is no Waybar on this box.)

#### What it actually was

**Nothing ever asked for the keyboard back.**

`WlrLayershell.keyboardFocus` is a **binding**, and Quickshell sends the layer
surface's keyboard-interactivity request when that binding's **value changes**.
rofi holds the keyboard while it is up; when it goes, Hyprland has no reason to
hand the grab to a surface that never asked. So:

- `state = "selector"` re-asserts **nothing** when the state is already
  `"selector"` — there is no value change, so no request is sent. This is the
  literal sense in which "nothing re-asserts the grab", and it went unnoticed
  for three attempts because it looks like a state fix.
- Fixed by `regrabKeyboard()`: force the value to change — `None` for one beat,
  then back to `Exclusive` — hooked to Hyprland's own **`closelayer>>rofi`**
  event so it is independent of who started rofi.

#### The three wrong turns, in order

1. **T-053's grab-owner change** (`f9b5441`, moving the grab from `barWindow` to
   `taskbarWindow`). Measured fine on a virtual keypress; **disproven on the
   real remote**. Irrelevant: no surface was asking, so which surface would have
   held it never came into play.
2. **The window-count test in `appLauncherProcess.onExited`.** It restored the
   bar only when `liveWindowCountOnActiveWorkspace() === 0`, which answers "did
   the launcher start something?" **only** when the launcher was opened over an
   empty workspace. Real and worth fixing — replaced by a `windowCountAtLaunch`
   baseline — but not the whole bug. **Also confined to a handler that
   `Super + D` never reaches**, since that bind execs `app-launcher.sh` directly.
3. **A 1ms re-grab pulse.** QML property writes inside one frame are coalesced
   and Quickshell commits layer-surface state at frame boundaries, so `None` and
   back inside a single ~16ms frame can be committed as **no net change** — the
   compositor is never told anything. **A pulse the compositor cannot observe is
   not a re-assert.** Now 90ms, about five frames.

#### The lessons, which are the point of keeping this

- **`vinput.py` never reproduced the user's failure**, on either of their two
  paths, before the fix or after it. It is the libinput path and it is still not
  the Rii. Every "verified" claim on this ticket that rested on it was wrong.
- **The user's WORKAROUND was better evidence than any measurement taken here.**
  *"Nothing works — only click launch app, open an app, then close or minimise
  the app."* Two things fell out of that sentence: clicking the bar does **not**
  recover it (so the original report's own description was stale), and what does
  is a state change lasting many frames. That is what condemned the 1ms pulse.
  **Ask how the user recovers, not just what breaks.**
- **Ask which entry point they use.** rofi has three (`+ LAUNCH APP`, Down on an
  empty PC workspace, `Super + D`) and they behave differently. Two attempts
  were spent fixing a path the user does not use.
- **A bug that "does not reproduce" may be one the test cannot reach.** Down on
  the PC workspace with a window open *focuses that window* rather than opening
  rofi, so the broken path needed a mouse click on the dock — and no automated
  test had ever clicked it.

#### Verification

Through `vinput.py` on all three entry points — `app-launcher.sh` direct
(= Super+D), the dock button with an app already running, and Down on an empty
PC workspace — each ending in a real arrow key changing the workspace with
`RII-KEY-DETECTED` logged and no click in between. Launching still works: the
app opens on ws5, the app already running is not closed, and there is no bounce
back to the bar. **Then confirmed by the user on the physical remote**, which is
the only verification on this ticket that ever counted.

#### The diagnostic stays

The bar's debug readout carries `grab:Y|n` (the live value of the taskbar's
`keyboardFocus` binding) and `rg:N` (the re-assert count). Added to settle this
ticket, **kept deliberately**: a photo of a dead bar distinguishes "the shell
asked and Hyprland refused" from "the shell never asked", and this bug has now
been declared fixed three times. If it returns, that readout is the first thing
to look at — and if it says `grab:Y` with `rg` climbing, the suspect is the
POINTER, not the grab (`follow_mouse` is unset, Hyprland defaults to 1, and the
Rii has a touchpad).

---

### [x] T-068: The PC dock eats clicks across the whole bottom strip

> **CLOSED 2026-08-21 — the user: *"Yep works"*.**

*"I can't click on apps where the UI is same height as app dock. Looks like app
dock owns full width or smth."* — the user's guess, and it was exactly right.

`taskbarInputRegion` was bound to the **surface**: full screen width, the whole
~187px band. The only clickable thing is the dock plate floating in the middle
of it, so everything left and right of the plate, and the bands above and below
it, was transparent, hit-testable and owned by the shell. Any app UI in that
strip was unreachable.

**Fix**: sized from `PCTaskbar`'s exported `plateX/plateY/plateWidth/
plateHeight`, so the region follows the plate as it animates with the app pills.
One Region, resized, never assigned `null` — T-053's finding still holds.

**Kept live in `app_running` too**, which the ticket had left as an open
decision. The dock's minimise and close buttons are how the user manages a
RUNNING app — T-055's workaround was literally "open an app, then close or
minimise the app" from this dock — so emptying the region when an app opens
would remove the only reason those buttons exist.

#### The instrument matters here, and the obvious one is useless

⚠ **Watching keyboard focus move under `follow_mouse` measures NOTHING.**
Hyprland focuses the window under the cursor regardless of which layer surface
owns the pointer, so the before and after cases were identical and **both looked
like a pass**. That was a wrong verification, caught only by running the A/B.

**The cursor SHAPE is the honest instrument** — it changes only if the app is
really receiving pointer events, and `grim -c` captures it.

| point in the strip | before | after |
|---|---|---|
| outside the plate | plain arrow — the shell had the pointer | I-beam — the app has it |
| on the plate | pointing hand | pointing hand |

Two kitty windows tiled on the PC workspace, both reaching into the strip. A
scan at x = 300/500/700/1100/1500/1700 after the dock narrowed reads I-beam,
I-beam, hand, hand, I-beam, I-beam — the boundary tracks the plate. Clicking `-`
on a pill still parks that window on ws99, so the controls work through it.

---

### [x] T-054: Apps launched from the PC workspace sometimes open elsewhere

> **CLOSED 2026-08-21 — the user: *"fifty four works"*.**

*"Sometimes opening apps from the pc tab opens them in other spaces."*

**One real cause, and "sometimes" was the clue.** `beginAppLaunch()` dispatched
`hl.dsp.focus({workspace = 6})` — a literal from the order in which **6 meant
PC**. After two reorders it meant Terminal, so opening the launcher genuinely
moved the compositor onto the terminal workspace and focused the kitty there.
Seen in the compositor's own event stream, not inferred: `Workspace 6 activated
on "DP-1"` followed by `activewindow>>kitty,nuc-terminal`.

It was intermittent rather than constant **only because `app-launcher.sh`
dispatches back to the PC workspace before exec'ing rofi** — a compensating
dispatch racing the wrong one. Two bugs cancelling out is exactly what
"sometimes" looks like from the sofa.

Two more stale literals went with it: the `openwindow` handler retired rofi on
`wsName === "6"` (so on the PC workspace it never retired it at all), and the
`pendingAppLaunch` match still named `"5"`/`"6"`. All three now ask
`workspaceIdForKey("pc")`.

**Verified**: four consecutive launches through the dock with a window already
open on another workspace, 4/4 landing on ws5, then confirmed by the user in
real use.

**The lesson**: this is the third time a workspace-id literal in QML has caused
a silent bug across a reorder, and CLAUDE.md's "QML must never hardcode a
workspace id" rule already existed when all three were written. The rule is not
enough on its own — `grep -n '=== "[0-9]"\|workspace = [0-9]'` over the QML is
worth running after any reorder.

---

### [x] T-047: Util menu — activation model and feedback

> **CLOSED 2026-08-21 — the user, after a guided walkthrough: *"forty seven
> works fine"*.**
>
> ⚠ **Closed as SATISFIED, not as built.** Nothing in the "What to do" list
> below was implemented. The complaints that motivated this ticket were fixed
> underneath it by other work, and when the user finally sat down and drove the
> specific rows, the page was fine.

The original complaint was *"the activate isn't that good"*, split off from
T-045. It sat at `[U]` through two UAT passes and drew *"I do not remember"* —
because "activation model and feedback" is too abstract to evaluate cold. The
close came from a **guided** walkthrough instead: a toggle, a cycle, a confirm,
and a one-shot, each with the question "did it say what it would do, and did it
say it worked".

**What actually fixed it, none of it filed here**: T-045's confirm gate on
destructive rows, T-048's notices (`Renamed to …`, and the busy/notice plumbing
generally), and the hyprglass visual pass this ticket was waiting on.

**Known and ACCEPTED, not gaps** — recorded so nobody "fixes" them as bugs:

- Values sit at the panel's far right edge, a long way from their labels. Real
  enough that a `connected` label fell outside a 1250px-wide screenshot crop
  while testing T-048. The user does not mind.
- The util page is silent where the grid has focus/activate sounds.
- Right means "nudge" on the volume row and "activate" everywhere else.

If a future complaint lands on any of those three, this is the ticket that
looked at them and left them alone deliberately.

---

### [x] T-048: Network and Bluetooth as usable lists

> **CLOSED 2026-08-21 — the user: *"forty eight works"*.**

The Network half shipped 2026-08-16 (`6f6c0e9`) and never drew a complaint. The
**bluetooth** half was reopened on 2026-08-20 — *"selecting bluetooth devices is
difficult and feedback isn't good"* — and rebuilt 2026-08-21.

**The specifics came from looking at the page with the user's own hardware in
it**, which is what the reopened ticket asked for and what two previous passes
had skipped: two paired DualShocks, both named "Wireless Controller", nothing to
tell them apart, no sign either was connected.

Five faults, in the order they hurt:

1. **The devices were behind a drill-down** showing `Devices — 2 paired`, a
   COUNT where the useful fact is which one is connected. Connecting a pad took
   three activations. They are the page now: `DEVICES`, then `CONTROLS`.
2. **`connected` was fetched and thrown away.** The backend had returned it all
   along and the root never rendered it. Now on the row, in green.
3. **Two rows, one name.** The backend emits a `hint` — the MAC tail — **only on
   devices whose name collides with another**, so the ugly part appears exactly
   where it is needed and disappears the moment one is renamed.
4. **Nothing could be renamed.** New `rename` action writing bluez's `Alias`
   over D-Bus, driven from the existing on-screen keyboard — which also stopped
   offering "connect" as the accept key for a rename.
5. **No icons.** Eight device-type glyphs in `gaming.svg`'s style, mapped from
   bluez's own `Icon` property.

**The icons cost nothing because the read got cheaper.** `get_bluetooth` was
four `bluetoothctl` spawns and could only reach `Icon` by reintroducing the
per-device `info` calls it had been rewritten to remove. One
`ObjectManager.GetManagedObjects` call returns Alias, Icon, Connected, Paired
and the adapter's Powered together. **Measured end to end: 56.7ms -> 36.1ms.**

#### Two traps, both hit here

⚠ **Do not benchmark the four `bluetoothctl` calls on their own.** That reads
20.6ms against the new function's 36.1ms and omits the bash and python the real
function also pays. It was the first number taken here and it said the opposite
of the truth.

⚠ **`"${5:-}"` inside a shell function is the FUNCTION's positional parameters**,
not the script's. `settings.sh` documents this at `VALUE2` — it is why
`connect-with-password` was once unreachable — and writing `rename` the wrong
way reproduced it on the first try.

**Found but NOT fixed**: `do_typography` still reads `"${5:-}"` for its `field`
argument, so by the same rule a non-primary font field cannot be set. Untouched;
raise a ticket if it matters.

**Verified** by driving the real UI over IPC: renamed a device through the
on-screen keyboard end to end and confirmed the new name in bluez, watched both
hints clear the moment the names stopped colliding, and stubbed `connected: true`
in the backend to confirm the green state renders — neither DualShock wakes
without a PS-button press. Then confirmed by the user.

**Left open at close**: the bluetooth scan still shows no progress beyond the
word "Scanning…". The user closed the ticket without it.

---

### [x] T-075: The install manifest, and the unreproducible rofi

> **CLOSED 2026-08-21.** Raised by the user while planning a hardware swap:
> *"have we exported everything including our installs?"* — the answer was no.

**What the repo claimed vs what the box had.** `packages.txt` listed 16
packages against **194 explicitly-installed** ones. A short bootstrap list is
fine; three of its sixteen entries being wrong is not:

| It said | Reality |
|---|---|
| `aur:quickshell-git` | `/usr/bin/quickshell` is owned by **`noctalia-qs`** (CachyOS repo), which *Provides* quickshell. Installing the AUR package would have put a different build of **the thing the entire UI runs on** on the box. |
| `aur:hyprglaze` | the installed package is `hyprglaze-git` |
| `kodi` (pacman) | the tile launches the **flatpak** — a different profile directory (see T-074) |

`ds4drv` was missing entirely — it is the DualShock driver the whole of T-065
rests on, and it ships the udev rule that tags `/dev/uinput` `uaccess`, which
is what `system/testing/vinput.py` depends on. So were all three flatpaks,
which are most of what this TV actually does.

**`system/manifest/` is the record now**, generated by `capture-config.sh`:
`pacman-explicit.txt`, `pacman-foreign.txt`, `flatpak-apps.txt` (with each
app's origin — GeForce NOW comes from its own remote, not flathub), and
`hyprpm-plugins.txt`. `packages.txt` stays as the curated bootstrap list and
now says so. **If the two disagree, the manifest is right.**

The hyprpm pin was worth its own line: `setup-hyprpm.sh` had the URL but
nothing recorded the COMMIT, so rebuilding hyprglass was a roll of the dice
against a plugin that builds for Hyprland 0.56.2. It is
`hyprnux/hyprglass @ 5bc835dc` — read out of hyprpm's own state file rather
than by running `hyprpm`, which shells out to sudo on every invocation.

#### The rofi build was a single point of failure

`~/.local/bin/rofi` had no source tree left on the box and links a
`libstartup-notification` hand-copied into `~/.local/lib` whose owning package
is not even installed — running it without the `LD_LIBRARY_PATH` shim fails
outright. `app-launcher.sh` forced it by putting `~/.local/bin` at the front of
`PATH`.

⚠ **Both binaries report `Version: 2.0.0-dirty`.** That was first read as
evidence the local one was built from a working tree; installing the package
disproved it — the suffix is an upstream build-string quirk. Tell them apart by
path, never by version.

**The repos now carry `extra/rofi 2.0.0-1` — the same upstream version**, so
the local build buys nothing. `app-launcher.sh` prefers `/usr/bin/rofi`, falls
back to the local build, and applies the library shim **only** for the local
one so a stale hand-copied library cannot shadow a packaged one. `ROFI_BIN=`
pins either, which is the first thing to reach for if a rofi update ever breaks
the launcher.

**Installed and verified the same day.** `rofi 2.0.0-1.1` went on, and
`app-launcher.sh` switched to `/usr/bin/rofi` with no other change: the
launcher settled at exactly `550 225 820 630`, every `-theme-str` override
applied, glass and focus treatment identical to the local build, nothing on
stderr.

⚠ `which rofi` still returns `~/.local/bin/rofi` — that directory is ahead in
the interactive PATH. It does not matter, and it is the reason this script
resolves an ABSOLUTE path instead of trusting PATH. Do not "fix" it by
reordering PATH.

---

### [x] T-074: capture-config.sh was backing up the wrong Kodi

> **CLOSED 2026-08-21.**

It read `$HOME/.kodi`, but `apps/launch-kodi.sh` has
`DEFAULT_FLAVOUR="flatpak"` — the tile launches the **flatpak**, and the two
profiles are copies rather than a share, so they drift. Measured that day: the
flatpak's `guisettings.xml` was a full day newer (16 Aug 21:22 vs 15 Aug 23:00)
and carried 61 addons against 55. **The repo held a directory called `kodi`
that looked like the backup and was a stale copy of a Kodi nobody starts** —
worse than no backup, for the reason `docs/` structure exists.

Both are captured now, flatpak first, through **one function** rather than two
copies of the allowlist, so the sanitising and skip rules cannot drift the way
the profiles did. Each carries a `CAPTURED-FROM.txt` with its source path and
`guisettings` mtime, because "which of these two am I holding" is the question
a restore has to answer. 176KB, 19 files; the 796MB of addons stay listed.

⚠ **The flatpak profile is at `.../tv.kodi.Kodi/data`, NOT `.../data/kodi`.**
`launch-kodi.sh`'s own comment said `data/kodi` and there is nothing there.

**The guard was re-tested, not assumed**, as that script's header demands: a
fake `<setting id="access_token">ghs_...` planted inside the NEWLY captured
`kodi-flatpak/` path fired it and named the file; removed, re-ran clean.

---

### [x] T-060: Polish pass — the PC workspace and the util menu

> **CLOSED 2026-08-21 — the user: *"s gooood"*, then *"loooks good"*, then
> *"ok its fine as is"*.** Accepted on the TV across three passes: the glass
> defect, the restyle pass, and the launcher's font/animation follow-ups.
>
> **U4 (the util column's row height / gap rhythm) was never done.** It was
> offered twice and declined both times — the second time explicitly. Do not
> "finish" it later thinking it was missed: `rowH` sf(128) and `cardGap`
> sf(28) are the user's accepted values.
>
> **U6 went to T-028**, the util page's arrival beat, by the user's own call.


> **Glass over apps: FIXED 2026-08-21, awaiting UAT.** The rest of this ticket
> — the user's overall "polish is lacking" impression — has not been started.

> **Raised by the user 2026-08-21, for the polish pass**: *"check glass over
> apps still showing the desktop bg"*.
>
> **This was a real defect with a known cause, not a look-and-see item.** Every
> `LiquidGlass` consumer samples the shell's OWN quarter-scale copy of the
> wallpaper (`Backdrop` -> `GlassBackdrop`), never what is actually on screen —
> a Wayland client cannot read what the compositor drew behind it. Most callers
> get away with it because they unmap in `app_running`. The two that did NOT:
>
> - **`Notice.qml`** — deliberately a bar-window citizen so VPN/bluetooth
>   toasts are visible WHILE an app runs (T-051). That is exactly when it
>   refracted a wallpaper that is not on screen.
> - **`VolumePopup.qml`** — permanently-mapped Overlay, by design, so the OSD
>   appears over media players.
>
> **The hypothesis in this ticket was right and the fix was the small one.**
> `nuc-tv-shell-notice` and `nuc-tv-shell-volume` are registered in
> `hyprland/config/hyprglass.lua` (`mask_threshold = 0.02`, the bar's value,
> for the same reason — both are large, almost entirely transparent surfaces
> with one small pill in them), and both components dropped their
> `LiquidGlass` for the selector bar's `pillBody` gradient, exactly as the dock
> did under T-072. The two dead `Backdrop` + `GlassBackdrop` pairs came out of
> `shell.qml` with them, which is **two full-surface blur passes off an Iris
> 640** — the volume one ran permanently (`active: true`), and the notice one
> was frozen in `app_running`, i.e. in precisely the state the toast exists for.
>
> **Verified over a running app, not over the wallpaper** — that distinction is
> the whole ticket. On the terminal workspace in `app_running`, the terminal's
> own text is visibly bent and blurred through both pills. A client-side
> `LiquidGlass` cannot do that at all, so it is proof the compositor is doing
> the refraction. `docs/GLASS.md`'s "Which glass is which" now carries the
> rule this came down to: **a `LiquidGlass` caller must unmap in
> `app_running`; a surface that stays mapped goes in `hyprglass.lua`.**
>
> ⚠ Screenshot timing trap, for whoever tests the OSD next: `grim` takes ~250ms
> and the reveal takes ~300ms, so the capture fired immediately after `wpctl`
> lands BEFORE the pill is drawn. Two runs of that read as "the OSD never
> appears at all". Take the second and third frames, not the first.

"Overall polish is lacking a little especially in the PC space and also in the
utils menu."

Deliberately vague, and left that way — this is the user's overall impression,
not a defect list.

> ## The polish pass — BUILT 2026-08-21, awaiting UAT
>
> Re-asked once the blockers were closed, as this ticket said to. The user's
> scope was **restyle only**: spacing, sizing, colour, typography, animation on
> what is already there, nothing gained or lost. They picked from a list of
> thirteen findings; what follows is what they picked and nothing else.
>
> ⚠ **The PC workspace's real UI is rofi, not QML.** `PCWorkspace.qml` is
> `visible: false` (`ContentGrid.qml:541`) — the launcher replaced it. So the
> PC half of this ticket lives in `system/rofi-dune.rasi` and
> `system/app-launcher.sh`.
>
> **PC workspace**
>
> - **P1 — the launcher was painting over its own glass.** `element` fills were
>   `#0E110EE6`, 90% opaque, while `rofi` has been registered with hyprglass
>   since 2026-08-15. The compositor was refracting behind the window and every
>   row threw it away: **the T-072 dock fault, one surface over.** Fills are the
>   bar's and dock's own alphas now.
> - **P2 — the selected row was a solid bone slab** (`selected.normal
>   { background-color: @bone }`), the brightest and flattest thing in the
>   shell, on a palette that reserves bone for text. Now a khaki-light hairline
>   over a light wash, which is what focus looks like everywhere else here.
> - **Smaller, and made of glass** (the user's own addition to P1). 1000x830 at
>   1080p -> 820x630. The old height existed to fit 9 rows for a "control
>   centre" mode that **nothing in this tree calls any more** — the util
>   workspace replaced it — so the launcher was being sized for a consumer that
>   no longer exists. That is recorded in the rasi so it is not re-inflated.
> - **P4 — it was the only surface in the shell sized in raw screen pixels.**
>   Everything else authors at 4K and passes through `Theme.s()`. The rasi is
>   authored at 4K now and `app-launcher.sh` is its `Theme.s()`: it reads the
>   focused monitor's height and passes the scaled values back as `-theme-str`.
>   ⚠ **The two files must move together** — a value authored in the rasi but
>   not overridden in the script stays at 4K scale.
> - **P5 — it opened underneath the selector bar.** Centred on a 1080p screen
>   its top edge landed inside the bar pill. **The resize alone fixed it**: at
>   820x630 the window sits at y=225, clearing the bar pill (ends ~150) and the
>   dock (starts 939). A `y-offset` was tried first and removed — measured
>   against `hyprctl layers`, rofi moved the surface 0px for a 34px offset and
>   87px for a 200px one, so it is not a knob to trust on this build.

> ## The launcher's arrival — BUILT 2026-08-21, awaiting UAT
>
> The user: *"give rofi the animation that terminal has"*.
>
> ⚠ **It cannot have that mechanism, and the reason matters.** The terminal's
> animation is `WindowReveal.qml`: a droplet-shaped HOLE grown in a cover the
> shell paints over the window. That works only because a Hyprland window is on
> a layer BELOW our grid. **Rofi is a layer surface on `overlay`, created after
> every surface we own** — confirmed on hardware, `hyprctl layers` puts it last
> in level 3 — so it draws on top of the shell and there is nothing we can
> cover it with.
>
> What does transfer is the principle, which `GLASS.md` says is the whole
> effect anyway: the glass shader has no time uniform, so the "dissolve" is a
> static material on a rect whose GEOMETRY moves, and the rim's refraction
> sweeping over the background IS the animation. Rofi is registered with
> hyprglass, so animating its geometry produces that sweep from the same
> shader. It is a scaling rectangle rather than an opening circle, but it is
> the same mechanism doing the visible work.
>
> Implemented as `animation = "popin 35%"` on the existing `rofi-glass`
> `hl.layer_rule` — **targeted**, so the shell's own bar and grid keep the
> global 85%: those map once at boot, and a deep pop-in there would make the
> whole shell lurch onto the screen at startup. That is T-028's call, not this
> ticket's.
>
> **Measured, not eyeballed.** `grim` is far too slow to catch a 360ms
> animation, so the duration was stretched to 2s and the plate's width read off
> each frame by finding the blurred (low horizontal-gradient) span — the
> animated halftone background defeats a plain frame diff. It grew
> **325 -> 471 -> 775 -> 825 -> 831px** against a settled 818, that overshoot
> being `nucOutBack` doing its job. Restored to 3.6 afterwards.
>
> ### ⚠ `speed` is a DURATION in deciseconds. Higher is SLOWER.
>
> `animations.lua` said the opposite in its own comments ("higher is quicker"),
> and that inverted **every "deliberately faster" exit in the file**: `layersOut`
> at 6 was 600ms against `layersIn`'s 360ms — the dismiss was nearly twice the
> length of the open, which is exactly the "reads as lag" the comment was
> trying to avoid. Caught by the stretch test above: speed 20 gave two seconds
> of animation, not a twentieth of a second.
>
> `layersOut` is 2.4 (240ms) now. **`windowsIn`/`windowsOut` and
> `fadeIn`/`fadeOut` still carry the inverted numbers and were left alone** —
> different surface class, `windowsOut` runs while `WindowReveal`'s droplet
> contracts over a dying window (T-025), and retuning app-close feel wants a
> ticket and a look at the TV rather than a drive-by.
> - **P6 — `+ LAUNCH APP` stayed lit under the open launcher.** It steps back to
>   0.32 while rofi is up. That needed a signal the shell did not have:
>   `rofiMaybeUp` was set only by the shell's own launch path, so `Super + D`
>   opened a launcher the shell believed was not there. It is now driven by the
>   compositor's `openlayer>>rofi`, the mirror of the `closelayer` handler that
>   was already there, so it follows all three ways in.
>
> **Util menu**
>
> - **U1 — the section headers were the only text in the shell below its own
>   floor.** `sf(30)` against `Theme.fsMinOnScreen: 32`. Now `sf(36)`.
> - **U2 — the list ends were sliced, not faded.** `clip: true` cut whichever
>   row straddled the viewport edge through its middle. A MultiEffect alpha mask
>   fades both ends, and only an end with something actually scrolled past it.
>   ⚠ `maskSpreadAtMin: 1.0` is load-bearing — at MultiEffect's default spread
>   of 0 the mask mapping is a STEP, which reproduces exactly the hard edge the
>   mask is there to remove.
> - **U3 — the column was a narrow strip against dead space.** `padX` 160->200
>   and `colW` 660->860 authored. `ctrlPanel` is anchored to the column's right
>   edge, so the panel follows with no second change.
>
> **Deliberately not done**, so nobody "fixes" them later:
>
> | | |
> |---|---|
> | P3 full-colour distro icons in the launcher | user: "unnecessary" |
> | P7 the empty PC workspace | cannot be fixed by restyling; filling it is an addition |
> | U4 row height / gap rhythm | not picked — the user did not choose it from the list |
> | the launcher's colour icons | P3, still not doing; the size ladder is text only |
> | U5 the panel renders empty for several sections | functional, not styling |
> | U6 the util page's arrival beat | **moved to T-028**, the user's call |
>
> **Follow-up, same day, the user: *"reduce rofi font size and add it as a
> typography option"*.** Default down from 52 to 44 authored (26px -> 22px at
> 1080p), and **Util > Typography > "Launcher Text"** cycles it through
> [36, 40, 44, 48, 52]. The ladder stops at 36 because `Theme.fsMinOnScreen`
> is 32 — below that the menu could put the launcher under the shell's own
> couch-legibility floor.
>
> The value lives in `config.json`'s `fonts.launcherSize`, in AUTHORED px like
> everything else, and `app-launcher.sh` reads it with jq — the same trick it
> already uses for the PC workspace id. **Nothing in QML consumes it**; it sits
> on `nav` only because that is where the util menu writes.
>
> ⚠ **The window height does not follow the font, and does not need to.** Row
> pitch is `element-icon + 2*element-padding-v + 2*border`, so it is the ICON
> that sets it. That holds only while the font's line box stays under the icon:
> the ladder tops out at 52 against a 108 icon, so five rows still fit exactly
> at every setting on it. Raise the ladder past the icon size and the height
> arithmetic in the rasi has to be redone.

> **Verified on the real display, not by reading the diff**: the launcher
> screenshotted at five rows with the background refracting through it, the
> dock button captured dimmed with rofi up and at full strength with it gone,
> and the util column captured both at the top of the list and scrolled, with
> the partial row at the top fading out instead of being cut. **All of it still
> needs the user's own look from the sofa.**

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

### [x] T-072: The PC dock isn't made of glass

> **CLOSED 2026-08-21 — the user: *"seventy two looks good"*.**

*"the app dock isn't liquid glass like everything else."*

**The dock had glass all along and was painting over it.**
`nuc-tv-shell-taskbar` has been registered with hyprglass since 2026-08-15
(`hyprglass.lua`, `mask_threshold = 0.02`), exactly as `nuc-tv-shell-bar` is, so
the compositor was refracting behind that surface the whole time. `dockPill`
then painted `Qt.rgba(0.043, 0.051, 0.043, 0.94)` — 94% opaque — on top and
threw all of it away. **It was the only surface in the shell with an opaque
plate, which is precisely why it was the only one that looked flat.**

Fixed by getting out of the way: `dockPill` wears `SelectorBar`'s `pillBody`
gradient in its focused values.

#### The wrong fix, built first and reverted — worth the space

A QML `LiquidGlass` on `dockPill`, fed by its own quarter-scale `Backdrop` +
`GlassBackdrop`. It worked, and it was wrong twice:

- **`LiquidGlass` samples the shell's own copy of the WALLPAPER**, never what is
  on screen — a Wayland client cannot read what the compositor drew behind it.
  Over a running app, which is most of what the PC workspace is for, it
  refracted a wallpaper that was not there and read as a dark slab again. Every
  other `LiquidGlass` caller gets away with this because they all unmap in
  `app_running`. **The dock does not.**
- It put a second full-surface blur and a `ShaderEffect` on an Iris 640 to
  duplicate what the compositor was already doing for free.

⚠ **What sent it down that path: `SelectorBar` is not a `LiquidGlass` caller
either**, and its own comment says the pill "genuinely does not refract anything
behind it". It refracts on screen because hyprglass does it. Reading the QML
alone and concluding the bar is made of `LiquidGlass` is the mistake.
**Check `hyprglass.lua` before adding a shader to any layer surface** — the
effect may already be there, hidden under an opaque fill. Now in `docs/GLASS.md`.

The offset trap was real, for the record: the reverted version needed the
backdrop shifted by `winTop` on a bottom-anchored surface, and `offsetY: 0` —
what every other caller passes — provably sampled the top of the screen
(correlation +0.549 against the top band, −0.336 against the strip actually
behind the dock, on a genuinely frozen background). None of it is in the tree.

⚠ **`config.json` is NOT hot-watched.** Two rounds of before/after screenshots
were invalid before this was noticed — the "frozen" background was still moving,
because the speed change had not taken effect until the next QML reload. Now in
CLAUDE.md.

**Left alone deliberately**: the `+ LAUNCH APP` button and the app pills keep
their solid treatment, reading as controls **on** the glass — the selector bar's
own arrangement — and the bar's amber/violet edge hairline was not copied over.
Both are additions to a surface rather than a material change.

---

### [x] T-065: Disconnect idle controllers

> **CLOSED 2026-08-21**, on real hardware, after the ticket sat at `[U]` for a
> day looking done and being wrong.

*"also lets auto disconnect controllers if gaming apps are not open and no
inputs for 22 minutes"* — later changed by the user to **2 minutes**, once they
had watched it work: 22 was a guess made before anyone had seen the behaviour,
and a pad wakes on its PS button, so the cost of dropping one too eagerly is a
single press. `DEFAULT_IDLE_SECONDS = 2 * 60`.

#### The bug the original verification could not have found

`system/controller-idle.py` shipped 2026-08-20 with five of seven criteria
verified against a **virtual gamepad** over `/dev/uinput`, and every one passed.
On real hardware, one of the user's two DualShocks **never disconnected**.

**A DualShock sitting untouched emits ~144 events/second.** Its analogue sticks
rest at centre and dither by exactly ONE unit on a 0-255 axis, forever. Measured
over 6 idle seconds:

```
ABS_X 125<->126     ABS_Y 128<->129 (286)     ABS_RY 125<->126 (195)
```

`drain()` counted *any event at all* as the pad being used, so `last_active` was
reset on every 30s sweep and that pad could never idle out. The user's other pad
does not jitter and disconnected correctly. **Identical code, opposite outcomes**
— which is exactly why it read as "the feature doesn't work" rather than as a
bug with a shape.

⚠ **The virtual pad is silent when idle, because it only emits what the test
tells it to.** That is the whole lesson: a fixture that cannot produce the
failure mode will pass every assertion you write against it. Physical
potentiometers are never silent.

**Fix**: `drain()` parses events instead of counting them. `EV_KEY` is always a
human; `EV_ABS` counts only if the axis moved at least `STICK_DEADZONE` (8) from
where it last was; `EV_SYN`/`EV_MSC` framing never counts alone. The per-axis
baseline updates on every event, so a slow drift re-baselines rather than
accumulating into a false trigger.

**Verified in BOTH directions**, because the dangerous failure is the opposite
one — a deadzone that swallows real input disconnects a pad mid-game:

| | |
|---|---|
| live jittering pad, 8s | 594 sweeps, **0** counted as input (before: all of them) |
| fabricated through the real `drain()` via a pipe | jitter ±1 ×40 → idle · button → INPUT · 128→200 → INPUT · 128→136 (==dz) → INPUT · 128→134 (<dz) → idle · EV_SYN only → idle |
| **real hardware, 120s window** | `13:49:03 disconnected 7A:E4…` / `13:49:06 disconnected 90:FB…` — **both**, including the one that never could |
| **real input still seen** | picking a pad up at 13:58 filled the log with `input` under `--verbose` |

#### The second defect: it had no log at all

`autostart.lua` starts it with `hl.exec_cmd`, which left **fd 1 and fd 2 both on
`/dev/null`**. Every line — including the `watching <name> (<MAC>)` that this
ticket names as its own verification step — went into the void, so the ticket's
instructions were impossible to follow. Found by reading `/proc/<pid>/fd` rather
than by looking for a log, because there was no log to look for. It now writes
`$XDG_RUNTIME_DIR/controller-idle.log` as well as stdout.

That same `/proc/<pid>/fd` read is what first proved the MAC-from-`U: Uniq=`
mapping on real hardware: the daemon held `event16` and `event13` open, matching
both pads in `/proc/bus/input/devices`.

**Acceptance**: all met, the last three on real hardware rather than a fixture.

**Note for anyone changing the threshold**: `GAMING_CHECK_AFTER` (60s) must stay
comfortably under `DEFAULT_IDLE_SECONDS`, or the gaming-app check never runs
before a pad is already eligible to drop.

---

### [x] T-028: Boot-to-shell pipeline

**CLOSED 2026-08-23 — "t-028 verified", the user's call.** Cold boot reaches
the TV shell with no login prompt and no manual step. `system/t028-apply.sh`
applied the privileged half (greetd `initial_session`); `system/t028-verify.sh`
checked the boot against the criteria and appended the result to
`system/testing/t028-boot-log.txt`.

The logged boot, 2026-08-23 12:39 — **11 checks, 0 failures**:

| | |
|---|---|
| greetd `initial_session` | present in `/etc/greetd/config.toml` |
| session owner | session 1, `Name=camelandpigeon`, `Service=greetd` |
| VPN | Connected, `uk2339.nordvpn.com`, United Kingdom |
| quickshell / nord-monitor / watchdog | pids 767 / 769 / 768 |
| real output | `DP-1` (not the headless placeholder) |
| hyprglass | loaded |
| workspaces | 6 present: 1 2 3 4 5 6 |
| boot time | **26.249s** — 11.3s firmware + 3.4s loader + 0.9s kernel + 2.5s initrd + 8.1s userspace |

⚠ **The three-boot criterion has one boot behind it, not three.** The user's
verdict closed the ticket; the log holds a single clean run, and the two
eyeball-only criteria — no login prompt appeared, and arrow-key nav on the Rii
i8 itself — rest on the user's word rather than on anything recorded. Both
scripts stay in the tree: running `system/t028-verify.sh` after any future cold
boot appends another block and it counts the clean ones for you.

⚠ **26.2s is under the 30s criterion but not by much, and 11.3s of it is
firmware** — over 40% of the boot is the NUC's own POST, which nothing in this
repo can touch. T-076 (the Peladn WO4 swap) is likely to move this number more
than any software change would.

**Also unfinished, and NOT what the user verified**: the util-page first-paint
beat carried in from T-060 (the bar switches to ws4 while the page is still
absent). It was never measured — see the carried-in note preserved below. If it
still shows, it needs its own ticket; `Theme.revealStagger` / `revealIn` are
shared by every page, so a change there moves all of them.

**Boot time**: 26.249s to a usable shell. Stretch goal (<15s) not met.

---

#### The original ticket, as it stood

_The ticket text as it stood when it closed. The acceptance boxes below are
unticked because that is how the file read — the verdict is the block above._

> **Carried in from T-060's polish pass, the user's call 2026-08-21**: the util
> page takes a visible beat to materialise on arrival — a frame caught the
> selector bar already switched to ws4 with the whole page still absent, so the
> bar's highlight and the page's own reveal are not arriving together. It is a
> first-paint problem rather than a styling one, which is why it belongs here
> and not in T-060. **Measure it before changing anything** — one frame is not
> a measurement, and `Theme.revealStagger` / `revealIn` are shared by every
> page, so a change here moves all of them.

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

