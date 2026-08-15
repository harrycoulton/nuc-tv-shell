# NUC TV Shell Project

## How to Work on This Project

**Read CLAUDE.md fully before starting any ticket.** This file is the single source of truth for architecture, visual design, and conventions. Do not deviate from it.

### Rules
1. **One ticket at a time.** Read the ticket in TICKETS.md, implement it, test it, mark it done.
2. **Don't improvise architecture.** The workspace order, navigation state machine, file structure, and component names are all specified below. Use them exactly.
3. **Check Quickshell docs before writing QML.** Quickshell is NOT standard Qt Quick — it has its own API for layer-shell, Hyprland IPC, etc. Read https://quickshell.outfoxxed.me before guessing at APIs.
4. **Check Hyprland version and config format first.** Run `hyprland --version` and check the wiki. Config may be Hyprlang (.conf) or Lua (.lua) depending on version.
5. **Shaders go through Hyprland plugins where possible** (hyprglass, hyprfx). Only use QML ShaderEffect for UI-layer effects (metaball focus, selector bubble animation).
6. **Test on the actual TV** before marking visual tickets done. Couch-distance readability matters.
7. **Git branch per ticket.** `git checkout -b t-XXX-description`. Merge to main when acceptance criteria pass.
8. **Don't add features not in the spec.** If something seems missing, ask — don't invent.

### Key Files
- `CLAUDE.md` — this file (architecture, visual design, conventions)
- `TICKETS.md` — task breakdown with acceptance criteria
- `PREFLIGHT.md` — system setup checklist (packages, accounts, hardware verification)
- `inspo/` — all visual reference material (images, videos, Pinterest pins, links)
- `inspo/links.md` — external reference URLs

## Overview

Building a TV-style 10-foot UI for an Intel NUC (NUC7i5BNK, i5-7260U, 16GB RAM, 250GB SSD) running CachyOS with Hyprland as compositor and Quickshell as the shell layer. The interface is designed for couch use with a Rii i8 mini keyboard — all navigation is arrow-key based with no modifier key bindings.

The visual aesthetic is a fusion of Dune and Apple's Liquid Glass — sci-fi but organic, fluid, not overly technical. Think liquid surfaces, smooth bleeds, subtle psychedelic warmth.

## Hardware

- Intel NUC7i5BNK: Core i5-7260U, Intel Iris Plus 640
- 16GB RAM, 250GB SSD
- Output: HDMI to TV (1080p target)
- Input: Rii i8 mini wireless keyboard (QWERTY + touchpad)

## Stack

- **OS**: CachyOS (Arch-based, performance-tuned kernel)
- **Compositor**: Hyprland (Wayland)
- **Shell/UI**: Quickshell (QML/Qt6 layer-shell)
- **Media**: Kodi, Chromium kiosk mode (Channel 4, Mubi, YouTube)
- **DJ**: Mixxx, Soulseek, RekordBox-alternative (likely Mixxx handles this, or consider PCDJ DEX, DJ Pro)
- **Gaming**: Steam
- **Terminals**: foot or kitty
- **AI**: Claude Code (or similar CLI AI agent)

## Architecture

Hyprland is invisible plumbing. Quickshell IS the user interface. It draws directly on the Wayland layer-shell — there is no "app window", it is the desktop itself.

```
Boot -> CachyOS -> Hyprland (compositor) -> Quickshell (shell/UI)
                                               |
         +-------------------------------------+-------------------------------------+
         |            |            |            |            |            |
    Workspace 1  Workspace 2  Workspace 3  Workspace 4  Workspace 5  Workspace 6
    MEDIA        AUDIO        GAMING       PC           TERMINAL     UTIL
    (TV UI)      (TV UI)      (TV UI)      (App list /  (auto-tiled) (settings
                                            desktop)                  menu)
```

### Two-Layer UI Model

```
+-----------------------------------------------------------------------+
|  (Media)  (Audio)  (Gaming)  (PC)  (Terminal)  (Util)                 |  <- Selector bar (circular icon bubbles)
+-----------------------------------------------------------------------+
|                                                                        |
|   +----------+  +----------+  +----------+  +----------+              |
|   |          |  |          |  |          |  |          |              |  <- Content grid
|   |   App    |  |   App    |  |   App    |  |   App    |              |     (per workspace)
|   |          |  |          |  |          |  |          |              |
|   +----------+  +----------+  +----------+  +----------+              |
|                                                                        |
+-----------------------------------------------------------------------+
```

Each selector icon is a **circular bubble** rendered with the liquid glass / smoke-appearing material. The icon inside materialises with a smoke/liquid effect — not a static image.

### Navigation State Machine

The UI has three states. Arrow keys behave differently in each:

```
                    +------------------+
                    |   SELECTOR BAR   |
                    | (workspace tabs) |
                    +--------+---------+
                        |  ^
                  Down  |  |  Up (from top row of grid)
                        v  |
                    +------------------+
                    |   CONTENT GRID   |
                    | (app tiles)      |
                    +--------+---------+
                        |  ^
                  Enter |  |  Escape / Back
                        v  |
                    +------------------+
                    |   APP RUNNING    |
                    | (fullscreen)     |
                    +------------------+
```

**SELECTOR BAR state:**
- Left/Right: switch between workspace tabs
- Down: enter content grid (focus top-left tile)
- Switching tab triggers Hyprland workspace change via IPC

**CONTENT GRID state:**
- Arrow keys: navigate between tiles in the grid
- Up from top row: focus jumps to selector bar
- Enter: launch the selected app fullscreen
- Grid layout and contents are defined per-workspace

**APP RUNNING state:**
- Arrow keys pass through to the app (Kodi uses them natively, YouTube TV interface, etc.)
- Escape or a dedicated back key: close/minimize app, return to content grid

## Workspace Definitions

> **Ordering (set 2026-08-15).** Media, Audio, Gaming, PC, Terminal, Util, plus a
> temporary Dev scratch at 7. This supersedes every earlier ordering in this file's
> history. The numbers live in three places that MUST move together:
> `quickshell/config.json` (the `workspaces` array — ids must stay contiguous and in
> array order, the bar and arrow-key nav both depend on it),
> `hyprland/config/variables.lua` (`WORKSPACE_NAMES`) and
> `hyprland/config/windowrules.lua` (which workspace each app is pinned to).
> QML no longer hardcodes ids at all — it branches on each workspace's stable `key`
> (media/audio/gaming/pc/terminal/util/dev) via `nav.isPCWorkspace` and friends, so a
> future reorder should not need any QML change.

### Workspace 1: Media
Tile grid with 4 items:
- **Kodi** — native app launch, fullscreen
- **YouTube** — `chromium --kiosk --app=https://www.youtube.com/tv` (TV interface, arrow-navigable)
- **Channel 4** — `chromium --kiosk --app=https://www.channel4.com`
- **Mubi** — `chromium --kiosk --app=https://mubi.com`

### Workspace 2: Audio
Tile grid with 3 items:
- **Mixxx** — native app launch, fullscreen (DJ mixing software)
- **Soulseek** — Nicotine+ (Linux Soulseek client), for music discovery/downloading
- **RekordBox alternative** — Since RekordBox isn't on Linux, consider: Mixxx itself (has library management), or a dedicated music library tool. Alternatively, run RekordBox via Wine/Bottles if essential.

### Workspace 3: Gaming
Tile grid:
- **Steam** — launch Steam Big Picture mode (already designed for TV/controller navigation)
- Individual game tiles could be populated dynamically from Steam library

### Workspace 4: PC
- Application list / PC mode
- Quickshell renders the selector bar at the top
- Below is a scrollable app launcher grid (all installed applications) — same tile aesthetic as other workspaces
- Can also drop into full desktop mode: normal Hyprland desktop (floating/tiled windows, mouse via Rii i8 touchpad)
- Has app launcher (wofi/fuzzel) accessible via a keybind for launching arbitrary apps
- Mouse-driven via Rii i8 touchpad

### Workspace 5: Terminal
This workspace behaves differently from others:
- Entering this workspace does NOT show a tile grid
- Instead, it immediately shows a pre-arranged tiled terminal layout:
  ```
  +---------------------------+---------------------------+
  |                           |                           |
  |                           |  Upper quarter:           |
  |   Terminal                |  user terminal            |
  |   HALF SCREEN             |                           |
  |                           +---------------------------+
  |                           |                           |
  |                           |  Lower quarter:           |
  |                           |  user terminal            |
  |                           |                           |
  +---------------------------+---------------------------+
  ```
- The left half is always Claude Code (not a general-purpose shell — decided 2026-08-13)
- The upper-right quarter auto-runs **Asciiquarium** (`system/asciiquarium-loop.sh`, restarts itself if it ever exits) — decided 2026-08-13. This is a real terminal program in its own pane, not a revival of the QML blinking-eye idea tried and removed the same day — that was UI-layer ambient decoration; this is just another terminal command
- The lower-right quarter is a blank user terminal, ready to use
- All three panes are plain kitty terminals — arrow-down from the selector bar focuses the leftmost (AI/Claude) pane automatically
- These terminals are managed by Hyprland's tiling, launched on workspace entry
- Arrow keys here would need a modifier or a mode-switch to move between terminal panes (since terminals consume arrow keys). Consider: the selector bar is still accessible, and a specific key (e.g., Super or Fn) switches between terminal panes.

### Workspace 6: Util
Tile grid with large, TV-friendly controls:
- **Volume** — large slider/control, must be usable from the couch with arrow keys
- **Audio Output** — selector to switch between HDMI, Bluetooth, headphones etc.
- **VPN Status** — connected/disconnected, current node, latency. Warning overlay if kill switch active (VPN down, traffic blocked).
- All controls should be oversized, high contrast, easy to read from couch distance
- These are NOT app launches — they are inline Quickshell QML widgets rendered directly in the grid area

## Visual Design

### Color Palette

```
Primary Background:  #0A0A0A  (near-black — the desert night sky)
Secondary Surface:   #1A1A18  (very dark warm grey/khaki undertone — dark sand)
Khaki Accent:        #BDB76B  (dark khaki — active elements, borders)
Khaki Light:         #D4C98A  (lighter khaki — hover states, highlights)
Green Accent:        #4ADE80  (modern green — status indicators, active states)
Green Glow:          #22C55E  (slightly deeper green — glow effects)
White:               #F5F5F0  (warm white — icon highlights, text)
White Dim:           #A0A090  (dimmed warm white — inactive text, secondary labels)
Refraction Orange:   #E8A04C  (warm amber/orange — light refraction on glass edges, water reflections)
Refraction Purple:   #9B72CF  (soft violet — prismatic light catches, secondary glow on glass)
Deep Orange:         #C4753B  (burnt sienna — deeper orange for subtle gradients)
Dusk Purple:         #6B4D8A  (muted dusk purple — background accents, distant glow)
```

The orange and purple are NOT primary UI colors — they appear in **light refractions**, glass edge prismatic effects, and the ambient glow of water surfaces. Think of how a desert oasis catches sunset light: amber and violet playing across the surface of dark water.

### Aesthetic Direction

**"Desert at night. The OS is Arrakis — the interactive elements are the rare water."**

The background is the desert: vast, dark, still. Near-black sand under a starless sky. The UI elements — tiles, selectors, controls — are **water**: precious, rare, glowing. Every interactive surface behaves like liquid in glass vessels. The glass catches light in unexpected colors — amber, violet, green — like refracted desert sunset through water.

Transitions are water ripples, not slides. Focus changes are liquid flowing between vessels, not highlights jumping. Every animation should feel like water — heavy, fluid, with real physics (wobble, splash, settle). But FAST — crisp and snappy, not slow and floaty. Think pouring water in fast-forward.

Reference material in `inspo/`:
- `inspo/inspo.mp4` — fluidity reference for animations and transitions
- `inspo/smokeEffect.mp4` — niri-style smoke dissolve for workspace transitions
- `inspo/ribbedGlass.jpg` — ribbed/lenticular glass distortion texture (the surface treatment for tiles and panels)
- `inspo/uiInspo1.jpg` — neumorphism: soft embossed/inset card feel (use this depth language but darkened)
- `inspo/uiInspo2.jpg` — dark frosted glass UI with monospace type, cinematic mood (closest to final feel)
- `inspo/uiInspo3.jpg` — neumorphic rounded cards with soft edges (shape language reference)
- Steam's UI — the mechanical, slightly technical grid layout and information density, but every hard edge softened
- Midjourney concept renders in `inspo/midjourney-prompts.md` (generate these for further reference)
- Pinterest board: https://de.pinterest.com/hfcoulton93/glassarch/
- Hyprglass per-class window opening shader: https://www.reddit.com/r/hyprland/comments/1vjnwib/hyprglass_per_class_window_opening_shader/
- All links collected in `inspo/links.md`

**IMPORTANT — Visual Reference Library**: The `inspo/reference/` folder contains categorised screenshots, videos, and annotated images for each UI component. **Before implementing any visual component, review the relevant subfolder**:
- `inspo/reference/tiles/` — tile shape, glass, shadow, icons
- `inspo/reference/selector/` — nav bar style
- `inspo/reference/focus-glow/` — focus highlight and liquid bleed animation
- `inspo/reference/transitions/` — smoke dissolve, app launch/close
- `inspo/reference/controls/` — Util workspace sliders and selectors
- `inspo/reference/typography/` — font choices and sizing
- `inspo/reference/color/` — palette applied in context
- `inspo/reference/overall-mood/` — full-screen references for the target feel

Each image may have a `.txt` file next to it with notes on what to take and what to change.

Key visual principles:
- **Dark neumorphism**: Tiles and surfaces feel softly embossed or inset into the background — not floating cards, but pressed shapes in a dark material. Soft shadows above and below elements give depth without hard edges.
- **Ribbed/frosted glass material**: Surfaces have a distorted, ribbed glass texture — like looking through textured bathroom glass. Subtle warping of anything behind the surface. Not clear transparency — organic distortion.
- **Softened mechanical**: Inspired by Steam's technical/industrial grid layout, but every sharp corner is rounded, every hard edge is beveled smooth. Precision that's been worn into organic curves. Clean, not cluttered.
- **Fluid motion**: Everything moves like liquid. No snappy/mechanical animations. Ease curves should feel viscous — slow start, smooth settle. Think of honey or thick water.
- **Arrakis at night**: Not cold blue cyberpunk. The palette is desert-at-night — near-black sand, warm khaki, and the precious glow of rare water. Interactive elements are oases in the dark. The UI should feel ancient-futuristic, warm, organic.
- **Prismatic refractions**: Orange and purple appear where light bends through glass and water — edge glows, refraction halos, subtle prismatic shifts on surfaces. These colors are never flat fills — they're always the result of light passing through something. Think sunset through a glass of water on dark sand.
- **Ultra modern, ultra clean**: Despite the texture and depth, the layout is minimal and uncluttered. Generous spacing. No visual noise. Every element earns its place.
- **Readable at couch distance**: Text and icons must be large and high-contrast enough to read from 2-3 meters away. Warm white on near-black with khaki/green accents.
- **Typography**: Primary font: **Caer** (https://shop.6tm-magazine.com/products/caer-typeface) — a textured, organic typeface that fits the liquid glass aesthetic. Fallback: Space Grotesk. Caer is a paid font — purchase and install to `~/.local/share/fonts/`. Use uppercase with generous letter-spacing for the selector bar and tile labels. Test readability at TV distance before committing.

### Focus/Selection Animation — "Water Flow"

When navigating between tiles, the highlight FLOWS from one tile to the next like water being poured between vessels:

- The highlighted tile is "full" — a glowing liquid fill covering the tile
- When moving focus, the liquid DRAINS from the current tile and FLOODS into the next
- The liquid flows in the direction of movement: press right, liquid flows rightward
- During the flow, the shapes temporarily distort — the liquid bridges both tiles with an organic, wobbly connection
- The bridge is thicker at the leading edge (where it's flooding in) and thinner at the trailing edge (where it's draining)
- As the flow completes, the bridge pinches off and the new tile settles into its full/highlighted state
- The old tile is now "empty" — dim, drained
- This should feel like pouring water between two glasses through a tube — heavy, fluid, satisfying
- FAST: ~250-350ms. Not slow — crisp, liquid, snappy.

Implementation approach:
- A custom ShaderEffect on the focus indicator (Quickshell-side, not compositor)
- SDF metaball approach: two shapes with smooth polynomial blend
- The "bridge" between source and target uses smooth union of two SDFs
- Animate blend weights: source weight decreases, target weight increases
- During mid-transition the bridge distorts both tile shapes (wobble on the SDF edges)
- Glow in khaki/green on the liquid surface
- Duration: ~250-350ms, spring easing with slight overshoot for the liquid settle

### Workspace Transition — Glass Dissolve

When switching workspaces, the current content **dissolves through glass** and the new content **materialises from glass**:

- The current workspace distorts as if being seen through increasingly thick, refractive glass — warping, bending, losing clarity
- As distortion peaks, the content fades out through the glass
- The new workspace materialises in reverse — emerging from heavy glass distortion into clarity
- During the transition, prismatic refraction colors (orange, purple) flicker across the glass surface
- FAST: ~300-400ms total. The glass effect should feel like heat shimmer resolving into focus.
- Reference: the hyprglass per-class window opening shader (see `inspo/links.md`)

Implementation:
- Use hyprglass shader effect triggered on workspace switch
- GLSL fragment shader: chromatic aberration + UV distortion, amplitude decreasing over time
- Prismatic edge colors (orange/purple refraction) at the wavefront
- hyprfx at compositor level, or Quickshell ShaderEffect overlay

### App Launch/Close Animation

- Launch: a ripple emanates from the tile outward, the tile expands through the ripple into fullscreen
- Close: reverse ripple from edges inward, fullscreen contracts back to tile as ripple settles

### Selector Bar Design

- Thin bar at the top, ~60-80px height on 1080p
- Semi-transparent dark glass background with subtle blur
- **6 circular icon bubbles**: Media, DJ, Gaming, Util, Terminal, Apps
- Each bubble is rendered with liquid glass material — not a flat icon, but an icon that appears to float inside a glass sphere
- The icon inside each bubble **materialises with a smoke/liquid effect** — it doesn't just appear, it coalesces from fluid
- Active bubble: khaki/green glow, brighter glass, icon fully materialised
- Inactive bubbles: dimmer, icon partially dissolved, glass darker
- Switching between bubbles: the liquid/smoke flows out of the old bubble and into the new one
- Always visible across all workspaces (layer-shell top anchor)

### Tile Design

- Rounded rectangles with generous radius (~16-20px)
- Semi-transparent glass material with very subtle background blur
- App icon centered, large (~96-128px)
- App name below icon in warm white
- Unfocused: dim, low opacity border
- Focused: khaki border glow, slight scale-up (1.05x), the liquid bleed highlight
- Tile size should be large enough to see clearly from couch — roughly 200-300px wide on 1080p

### Util Workspace Widgets (Workspace 4)

The volume, audio output, and VPN controls are special:
- NOT standard small desktop widgets — these are huge, TV-remote friendly
- Volume: large arc or horizontal slider, current value displayed huge in center
- Audio output: large selectable list with clear active indicator
- VPN status: connection state, server name, latency — with warning overlay if disconnected
- All navigable by arrow keys (up/down for value, left/right between controls)
- Same glass/glow aesthetic as tiles

## Hyprland Configuration Requirements

### IMPORTANT: Config Format
Hyprland may have moved to Lua-based configuration. Before writing any Hyprland config, check:
1. `hyprland --version` for the installed version
2. The current Hyprland wiki/docs for the correct config format
3. Whether it's still Hyprlang (.conf) or Lua (.lua)

The examples below use the OLD Hyprlang format and may need rewriting in Lua.

### Window Rules
```
# Force apps to specific workspaces (OLD HYPRLANG FORMAT — verify current syntax)
windowrulev2 = workspace 1 silent, class:^(kodi)$
windowrulev2 = workspace 2 silent, class:^(mixxx)$
windowrulev2 = workspace 2 silent, class:^(nicotine)$
windowrulev2 = workspace 3 silent, class:^(steam)$
windowrulev2 = fullscreen, class:^(kodi)$
windowrulev2 = fullscreen, class:^(mixxx)$
windowrulev2 = fullscreen, class:^(steam)$
windowrulev2 = fullscreen, title:^(YouTube)$
windowrulev2 = fullscreen, title:^(Channel 4)$
windowrulev2 = fullscreen, title:^(MUBI)$
```

### Terminal Workspace Layout (Workspace 5)
```
# On workspace 5 entry, launch terminal layout:
# Left half: AI terminal
# Right top quarter: user terminal 1
# Right bottom quarter: user terminal 2
# This is triggered by Quickshell when entering workspace 5 for the first time
```

### Key Principles
- NO modifier+arrow keybindings — arrows are always bare and handled by Quickshell or the active app
- Hyprland workspace switching is triggered by Quickshell, not by user keybinds. Use the Lua dispatcher expression — `hl.dsp.focus({workspace = X})`. The classic `hyprctl dispatch workspace X` / `Hyprland.dispatch("workspace", "X")` string form silently no-ops on this Lua-configured build (returns "ok", logs a WARN, does nothing).
- Quickshell grabs keyboard input at the layer-shell level when in SELECTOR or GRID state
- When an app is fullscreen (APP RUNNING state), Quickshell releases keyboard grab so the app receives input

### Autostart
```
exec-once = quickshell  # launches the TV shell
```

## Quickshell / QML Structure

```
~/.config/quickshell/
  shell.qml                    # Entry point, root layout
  components/
    SelectorBar.qml            # Top bar with 6 circular glass bubble icons
    SelectorBubble.qml         # Individual circular icon bubble (glass material + smoke icon)
    ContentGrid.qml            # Tile grid for each workspace
    Tile.qml                   # Individual app tile (glass material, icon, label)
    FocusIndicator.qml         # Liquid bleed focus highlight (metaball shader)
    GlassTransition.qml        # Glass dissolve overlay for workspace transitions
    GlassSurface.qml           # Reusable glass material component (blur + tint)
    LiquidSlider.qml           # Large TV-friendly slider for Util workspace
    AudioOutputSelector.qml    # Large audio output picker for Util workspace
  workspaces/
    MediaWorkspace.qml         # Workspace 1: Kodi, YouTube, Ch4, Mubi
    DJWorkspace.qml            # Workspace 2 (Audio): Mixxx, Soulseek
    GamingWorkspace.qml        # Workspace 3: Steam, game tiles
    PCWorkspace.qml            # Workspace 4 (PC): app list / desktop mode
    TerminalWorkspace.qml      # Workspace 5: tiled terminals (AI + Asciiquarium + blank)
    UtilWorkspace.qml          # Workspace 6 (Util): settings menu
  shaders/
    glass_dissolve.frag        # GLSL: glass dissolve workspace transition
    metaball.frag              # GLSL: liquid bleed focus indicator
    glass.frag                 # GLSL: frosted glass / liquid glass material
    glow.frag                  # GLSL: bloom/glow for focused elements
  config.json                  # App definitions, tile layouts, color palette
```

### Key QML Patterns

Quickshell provides Hyprland IPC bindings:
- `Hyprland.dispatch("workspace", "1")` — switch workspace
- Listening for active workspace changes to sync selector bar state
- Querying window state to know when apps are running

QML's built-in `KeyNavigation` and `FocusScope` handle the arrow-key grid navigation natively. The state machine (SELECTOR/GRID/APP) controls which FocusScope is active.

For the liquid bleed effect, use Qt's `ShaderEffect` with a custom fragment shader that computes metaball distance fields between the previous and current focus positions, animated over time.

For the glass material, use `MultiEffect` (Qt6) or layered `ShaderEffect` with gaussian blur sampling of the background, tinted with the palette colors.

## Chromium Kiosk Mode

```bash
chromium --kiosk --app=URL --start-fullscreen --noerrdialogs --disable-infobars
```

YouTube: use `youtube.com/tv` — designed for arrow-key/remote navigation.
Channel 4 and Mubi: standard web UIs, will need Rii i8 touchpad for mouse interaction within the app.

## System Setup Checklist

1. Install CachyOS on the NUC (250GB SSD)
2. Install core packages: Hyprland, Quickshell, foot/kitty, Chromium, Kodi, Mixxx, Nicotine+, Steam
3. Configure Hyprland (monitor, window rules, autostart)
4. Build Quickshell TV interface (QML files above)
5. Implement shaders: glass material, liquid bleed focus, smoke dissolve
6. Test navigation flow: selector -> grid -> app -> back (all workspaces)
7. Build Util workspace widgets (volume, brightness, audio output)
8. Set up terminal workspace auto-layout (half AI + two quarter user terminals)
9. Configure autostart/autologin to boot straight to the TV shell
10. Tune performance (compositor settings, GPU acceleration, shader performance on Iris 640)

## AUR Packages Likely Needed

```
# CachyOS repos (pre-configured)
hyprland
quickshell-git              # AUR
kodi
mixxx
nicotine+                   # Soulseek client
steam
chromium
foot                        # or kitty
wofi                        # or fuzzel (for PC workspace launcher)
pipewire
wireplumber
brightnessctl               # for brightness control
playerctl                   # for media key handling
nordvpn-bin                 # AUR — NordVPN client
hyprglass                   # Hyprland plugin — liquid glass blur/refraction
hyprfx                      # Hyprland plugin — smoke/dissolve window animations
hyprglaze                   # Shader wallpaper daemon for animated backgrounds
hyprshade                   # Shader switching/automation tool
```

## VPN — Always-On with Kill Switch

The NUC must have a VPN running at all times (streaming debrid content). Requirements:

### Core Behaviour
- VPN connects automatically on boot, before any user-facing apps launch
- **Always UK nodes** — never connect outside UK
- **Kill switch**: if VPN drops, all network traffic is blocked immediately (no DNS leaks, no IP leaks)
- Connection quality monitoring: if latency or throughput degrades beyond threshold, automatically switch to a different UK node
- Reconnect automatically on drop

### Implementation: NordVPN
- **NordVPN** via the official Linux client (`nordvpn` CLI)
- Uses NordLynx (WireGuard-based) protocol by default — fast, low overhead
- NordVPN has its own built-in kill switch and auto-connect features

### Setup
```bash
# Install from AUR
yay -S nordvpn-bin

# Enable the daemon
sudo systemctl enable --now nordvpnd

# Login
nordvpn login

# Configure
nordvpn set technology nordlynx     # WireGuard-based protocol
nordvpn set autoconnect on uk       # Auto-connect to UK on boot
nordvpn set killswitch on           # Block traffic if VPN drops
nordvpn set dns 103.86.96.100       # NordVPN DNS (prevents leaks)
```

### Auto-Rotation on Poor Quality
NordVPN doesn't natively rotate on poor quality, so a monitoring script is still needed:
- `vpn/nord-monitor.sh` — systemd service that:
  - Every 30s: measures latency through the tunnel
  - If latency > 150ms avg or packet loss > 5% over 3 checks: `nordvpn disconnect && nordvpn connect uk`
  - NordVPN auto-selects the best available UK server on reconnect
  - Writes status to `/tmp/vpn-status.json` for Quickshell to read
- Status JSON sourced from `nordvpn status` output (connected, server, IP, etc.)

### VPN Status in UI
- The Util workspace (workspace 4) shows VPN status: connected/disconnected, current node, latency
- Visual indicator in the selector bar: small green dot on the Util bubble when connected, red when disconnected
- If kill switch is active (VPN down, traffic blocked), show a clear warning overlay

### Packages
```
nordvpn-bin                 # AUR — NordVPN Linux client
```

## Performance Notes

The Intel Iris Plus 640 (i5-7260U) supports OpenGL 4.5 and Vulkan 1.0. Custom GLSL shaders should run fine at 1080p but keep them efficient:
- Avoid expensive per-pixel ray marching
- The metaball SDF for liquid bleed is cheap (distance field math)
- Smoke dissolve using noise textures is moderate — pre-compute noise as a texture rather than computing simplex noise per-pixel per-frame
- Glass blur: use a reasonable blur radius, don't over-sample
- Target 60fps for all animations

## Shader & Visual Effects Stack

The entire visual identity is handled by Hyprland compositor plugins — Quickshell focuses on layout and navigation only. This is the preferred architecture: compositor-level effects are more performant and simpler than reimplementing shaders in QML.

### Hyprland Plugin Stack

| Plugin | Role | Repo |
|--------|------|------|
| **hyprglass** | Liquid glass material (blur, refraction, diffraction on transparent windows) | https://github.com/hyprnux/hyprglass |
| **hyprfx** | Window open/close animations (smoke dissolve, BurnMyWindows-style) | https://github.com/xhos/hyprfx |
| **hyprglaze** | Animated GLSL shader wallpaper with audio reactivity and live reload | https://github.com/slastra/hyprglaze |
| **hyprshade** | Shader switching tool (automate per-workspace or scheduled) | https://github.com/loqusion/hyprshade |
| **HyprShades** | Screen-wide shader collection (cyberpunk, color grading, etc.) | https://github.com/sijan-dev/HyprShades |
| **hypr-shader-preview** | Preview shaders in browser before deploying to NUC | https://github.com/h-banii/hypr-shader-preview |

### How They Map to the UI

- **Glass material on tiles/surfaces** -> hyprglass (Liquid Glass-inspired, compositor-level blur/refraction/diffraction on Quickshell's transparent surfaces)
- **Smoke dissolve on workspace switch** -> hyprfx (triggered by Quickshell via IPC on workspace change)
- **Smoke trail on app close** -> hyprfx (window close animation)
- **Animated ambient background** -> hyprglaze (dark noise/smoke wallpaper shader with khaki/green tones)
- **Per-workspace visual treatment** -> hyprshade (different color grading per workspace if desired)
- **Shader prototyping** -> hypr-shader-preview (test in browser, deploy to NUC)

### What Quickshell Still Handles (custom shaders)

The compositor plugins handle most visual effects, but these are Quickshell-side:
- **Liquid bleed focus indicator** (metaball SDF) — this is UI-layer animation between tiles, not a window effect
- **Selector bar pip animation** — UI-layer element
- **Util workspace sliders/controls** — QML widgets with palette styling

### Visual References
- **6TM Textured Glass Effect** (https://shop.6tm-magazine.com/products/textured-glass-effect) — the textured/ribbed glass overlay aesthetic. This is the material treatment we want on tiles and surfaces — warped, reeded glass distortion over content. hyprglass should replicate this feel.
- **6TM Refraction Distortion Glass Effect** (https://shop.6tm-magazine.com/products/refraction-distortion-glass-effect) — heavier refraction/distortion variant. More dramatic warping. Use as reference for the upper end of the effect — the actual UI should be subtler than this but it shows the right type of distortion (prismatic, organic, not geometric).
- Both are Photoshop effects but demonstrate the exact glass material language. Save screenshots of both to `inspo/reference/tiles/`.

### Shadertoy References
- **Smoke Noise** (https://www.shadertoy.com/view/MsdGWn) — excellent smoke/fog noise shader. Use as basis for the ambient background smoke effect (hyprglaze wallpaper) and potentially for the ripple transition edge glow. Adapt for the khaki/green palette.

### niri Shader References (for porting to Hyprland)

These are niri shaders that can be adapted for hyprfx or used as GLSL reference:
- **Xansidev/nirimation** (https://github.com/Xansidev/nirimation) — collection of niri animation shaders, browse for dissolve/liquid variants
- **liixini/shaders** (https://github.com/liixini/shaders) — the exact smoke dissolution from smokeEffect.mp4. **WARNING: author notes zero performance consideration — must profile and optimize for Iris 640.**

### Performance & Optimization

The Intel Iris Plus 640 (i5-7260U) supports OpenGL 4.5 and Vulkan 1.0 at 1080p. Performance considerations:

**Compositor-level shaders (hyprglass, hyprfx, hyprglaze):**
- These run in Hyprland's render pipeline with direct GPU access — more efficient than QML ShaderEffect
- hyprglass blur/refraction: likely ~2-5ms per frame depending on blur radius. Profile and reduce radius if needed.
- hyprfx smoke dissolve: only runs during the ~600ms transition, not continuously. Brief GPU spike is acceptable.
- hyprglaze animated wallpaper: runs continuously but is a single fullscreen quad — cheap if the shader is simple (slow noise drift). Expensive if complex (multi-pass, particles). Start simple.

**Stacking concerns:**
- Running hyprglass + hyprglaze + Quickshell overlay simultaneously = 3 layers of shader work per frame
- Profile the COMBINATION, not just individual shaders
- If too expensive idle: disable hyprglaze (static dark background), keep hyprglass
- During transitions (hyprfx active): hyprglaze can pause or simplify

**Optimization levers (ordered by impact):**
1. Reduce hyprglass blur radius (biggest cost — fewer texture taps)
2. Simplify hyprglaze shader (slow noise is cheap, particles are not)
3. Pre-compute noise textures instead of per-pixel generation
4. Reduce Quickshell metaball shader resolution (render at half-res, upscale)
5. Disable ribbed glass distortion if it adds too much (sinusoidal UV offset is cheap though)

**Target: 60fps at all times, with brief dips to 50fps acceptable during smoke transitions only.**

## Other References

- Quickshell docs: quickshell.outfoxxed.me
- Quickshell examples: outfoxxed/quickshell-examples
- end-4/dots-hyprland — Quickshell rice reference (they migrated from AGS to Quickshell)
- Pegasus Frontend (pegasus-fe.org) — QML TV launcher, very similar UX concept
- inspo/inspo.mp4 — fluidity/animation reference
- inspo/v0-prompts.md — v0.dev prompts for UI mockup generation
- inspo/reference/ — visual reference library (screenshots, videos, annotated)
- inspo/links.md — all external inspiration links (Pinterest, Reddit, Shadertoy, etc.)
- Qt ShaderEffect docs — GLSL shaders in QML
- SDF metaball tutorials — for the liquid bleed focus effect
- Apple Liquid Glass (WWDC 2025) — aesthetic reference for the glass material
- Dune (2021/2024) UI design — aesthetic reference for warm sci-fi palette
