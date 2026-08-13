# NUC TV Shell Context & Handoff Document

This document summarizes the current architecture, components, hardware constraints, media integrations, and outstanding tickets for Claude Opus.

---

## 1. System Architecture & Environment

- **Hardware**: Intel NUC7i5BNK (Core i5-7260U, Intel Iris Plus Graphics 640 KBL GT3e, 16GB RAM, 250GB SSD).
  - *GPU Codec Limits*: Hardware decoding for H.264/AVC, HEVC (10-bit), VP9. **No hardware AV1 decoding** (software AV1 causes CPU saturation). `extensions/force-h264` is loaded in Chromium kiosk scripts to prevent YouTube/media webapps from falling back to software AV1.
- **OS**: CachyOS (Linux kernel 6.x, Wayland-only).
- **Compositor**: Hyprland (configured via Lua scripts in `hyprland/config/*.lua`).
  - Keybinding principle: **Bare arrow keys**; no modifier-driven arrows.
  - Workspace map:
    - `Workspace 1`: **MEDIA** (Kodi Arctic Horizon 2, Chromium kiosk apps: YouTube TV, Channel 4, MUBI)
    - `Workspace 2`: **DJ** (Mixxx, Nicotine+)
    - `Workspace 3`: **UTIL** (NordVPN daemon monitor card, PipeWire volume controls, Audio Output Switcher)
    - `Workspace 4`: **GAMING** (Steam Big Picture, games)
    - `Workspace 5`: **TERMINAL** (auto-tiled layout via `terminal-layout.sh`)
    - `Workspace 6`: **PC / APPS** (Desktop apps, search launcher, PCTaskbar)
    - `Workspace 7`: **DEV** (Scratch dev terminal workspace, bypassed in TV shell navigation)
- **Shell UI**: Quickshell (Qt 6.8+ QML LayerShell).
  - `barWindow` (`nuc-tv-shell-bar`, top 300px, `WlrLayer.Top`): Hosts `SelectorBar.qml`.
  - `gridWindow` (`nuc-tv-shell-grid`, bottom 1860px, `WlrLayer.Top`): Hosts `ContentGrid.qml`.
  - `taskbarWindow` (`nuc-tv-shell-taskbar`, `WlrLayer.Overlay`): Workspace 6 desktop taskbar.
  - Key routing: `barKeyCatcher` captures bare navigation keys in `SELECTOR` and `GRID` states; releases exclusive grab in `app_running` state.

---

## 2. Work Accomplished in Recent Sessions

### A. Kodi 21 Omega & Arctic Horizon 2 Setup
- **Installed Full Skin & Addon Tree** into `~/.kodi/addons/`:
  - `skin.arctic.horizon.2` (v0.8.30~omega)
  - `repository.jurialmunkey`, `plugin.video.themoviedb.helper`, `script.skinvariables`, `script.skinshortcuts`, `script.texturemaker`, `script.module.jurialmunkey`, `script.module.infotagger`
  - `plugin.video.umbrella` + `script.module.cocoscrapers` + `repository.umbrella` + `repository.cocoscrapers`
  - `plugin.video.iplayerwww` (BBC iPlayer v4.1.4)
  - `plugin.video.viwx` (ITVX v1.7.5)
  - `plugin.video.youtube` (v7.2.0)
  - `script.trakt` (v3.9.0)
- **Resolved Startup & Freezes**:
  - Fixed missing includes in `skin.arctic.horizon.2/1080i/script-skinshortcuts-includes.xml`.
  - Bypassed blocking PVR/TMDb startup loops in `skin.arctic.horizon.2/1080i/Startup.xml` and `Custom_1198_Startup.xml` to load `Home.xml` directly.
- **Resolved Addon Dependencies**:
  - Python modules installed: `unidecode`, `simpleeval`, `pytz`, `backports.zoneinfo`, `tzdata`, `tzlocal`, `codequick`, `requests`, `urllib3`, `certifi`, `chardet`, `idna`, `qrcode`, `beautifulsoup4`, `soupsieve`, `dateutil`, `routing`, `six`, `kodi-six`, `future`, `inputstreamhelper`, `myconnpy`.
  - Binary addon installed: **`inputstream.adaptive`** (v21.5.21) with full `addon.xml` descriptor enabling DASH/HLS/Widevine demuxing for ITVX, iPlayer, YouTube.
  - Artwork packs installed: `resource.images.iplayerwww`, `resource.images.moviegenreicons.transparent`, `resource.images.studios.coloured`.
- **Kodi Lifecycle Management**:
  - Added background termination (`pkill -9 -f kodi`) on `returnToBar()` when the Home button or Rii i8 top-right cluster keys are pressed.

### B. UI / Vector Icons / Quickshell
- Imported 16+ vector SVG icons from `tellybox` repo into `quickshell/icons/`.
- Updated `Tile.qml` to render SVG vector artwork instead of circular placeholders.
- Fixed top selector bar dimensions (`anchors.fill: parent` on `SelectorBar.qml`, `implicitWidth`/`implicitHeight`/`color` on `barWindow` in `shell.qml`) ensuring `alpha: 1` visibility.

### C. Web & Streaming Kiosks
- Created `apps/launch-youtube.sh`, `apps/launch-channel4.sh`, `apps/launch-mubi.sh`, and `apps/launch-kodi.sh` with VA-API hardware acceleration flags and `force-h264` WebExtension.

### D. Utility Workspace & NordVPN
- Created `vpn/nord-monitor.sh` background daemon polling NordVPN status to `/tmp/vpn-status.json`.
- Built `quickshell/workspaces/UtilWorkspace.qml` with live master volume control and NordVPN status card.

---

## 3. Next Steps & Pending Tickets

1. **T-014 Audio Sink Output Switcher**:
   - In `quickshell/workspaces/UtilWorkspace.qml`, integrate PipeWire sink switching (`wpctl status` / `wpctl set-default <id>`) to toggle between TV HDMI Audio and USB/DAC headphones.
2. **Kodi Trakt & Debrid Pairing (User Action)**:
   - Trakt activation via `trakt.tv/activate` for TMDb Helper and Umbrella.
   - Debrid account pairing (Real-Debrid / AllDebrid / Premiumize) in Umbrella settings.
3. **Refine Liquid Glass Shader Polish (T-016 - T-019)**:
   - Hyprland blur, shadows, and smooth selector bubble animations per `CLAUDE.md`.
