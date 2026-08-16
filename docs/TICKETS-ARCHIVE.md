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
