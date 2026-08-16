# System, hardware & services

## Hardware (verified)

- **Intel NUC7i5BNK** — Core i5-7260U, Iris Plus 640, 238GB NVMe.
- **RAM: 16GB.** (Confirmed 2026-08-15 after the user fitted another 8GB —
  `MemTotal` 16250404 kB. Earlier docs saying 7.6GB are stale; that was the real
  reading before the upgrade, and the "spec says 16GB" note was aspirational.)
- **Display: DP-1, 3840x2160@60.** Not the 1080p the original spec assumed.
  - The long-running "HDMI UHD Color toggle" theory was **wrong** and was
    recorded as fact for days. The cable was in the TV's **HDMI 3**, an
    HDMI-1.4-only input: EDID reported max TMDS 300 MHz, no 4K@60 modes, no HDMI
    Forum data block. The `3840x2160@60` entry in `availableModes` was a
    kernel-synthesised phantom, which is why Hyprland accepted `@60` and quietly
    committed `@30`. Moving to **HDMI 1** fixed it.
  - **Lesson: `availableModes` is not a capability list.** Decode the EDID —
    `edid-decode /sys/class/drm/card1-DP-1/edid` — before theorising.
- **No hardware AV1 decode.** `extensions/force-h264` (ported from `tellybox`)
  is loaded into Chromium kiosk launches to block VP9/AV1 fallback.

## Stack

CachyOS · Hyprland 0.56.2 (Wayland, **Lua config**) · Quickshell (Qt 6.8+ QML
layer-shell) · Kodi · Chromium kiosk · Mixxx · Nicotine+ · Steam · kitty.

Quickshell autostarts via `exec-once` in `autostart.lua` — not a systemd unit, so
`pkill quickshell` is always safe; it won't relaunch until Hyprland restarts.
`system/quickshell-watchdog.sh` (T-043) handles the monitor-hotplug death case.

## Hyprland notes

**Dispatch must use the Lua expression form.** `hl.dsp.focus({workspace = N})`.
The classic `hyprctl dispatch workspace N` / `Hyprland.dispatch("workspace","N")`
string form returns `ok`, logs a WARN, and does nothing on this build.

`hl.dsp.window.close({address = ...})` silently only closes the **focused**
window regardless of the address passed. To close a specific unfocused window,
`kill` its pid from `hyprctl clients -j`.

**Focus + move in two separate dispatches moves the wrong window.**
`hl.dsp.window.move` ignores its target and acts on whatever is focused, and
focus can snap back between two calls. Send targeted moves as a **single Lua
expression** that focuses, re-reads `hl.get_active_window()`, and refuses to act
unless it got the window it asked for.

**Never park windows on a `special:*` workspace** — it is a one-way trip on this
build. `focus` refuses them, `toggle_special` only takes a positional name and
still won't focus into them, and `change_id` refuses managed ids. Minimized
windows go to **workspace 99** instead.

Window rules apply **at map time** — reloading does not retag existing windows.

`general:gaps_in/gaps_out` are **0** globally in `decorations.lua`; the terminal
workspaces set their own via a per-workspace rule in `workspaces.lua`.

### Animations
`windowsIn`/`windowsOut` (popin) and `workspaces` (slidefade 12%) are **on**.
Window **resize** (`windows`) stays **off** — that is the mechanism behind the
old Kodi black screen. Open/close is renderer-side, so the client never
renegotiates its size. If Kodi ever black-screens on launch again, turn these off
first to rule them out.

**Hyprland cannot animate page changes.** Its `workspaces` leaf moves windows;
tiles are not windows. Media → Audio moves nothing at the compositor level.

## Chromium kiosk

```bash
chromium --kiosk --app=URL --start-fullscreen --noerrdialogs --disable-infobars
```

YouTube uses `youtube.com/tv` — built for arrow-key/remote navigation. Channel 4
and Mubi are standard web UIs and need the Rii touchpad inside the app.

### LAN Discovery is ON, deliberately (2026-08-16)

`nordvpn set lan-discovery on`. It was `disabled`, and with the kill switch
enabled that made NordVPN's firewall drop **all** local-subnet traffic —
`avahi-browse -atp` returned nothing whatsoever, so no mDNS service on the
network was reachable: no AirPlay, no Chromecast, no printers, nothing.

Turned on so the shell can reach the **WiiM Pro** ("Camel & Pigeon HiFi",
192.168.178.183) as an audio output — see T-050.

**The trade**: hosts on the local subnet can now reach this box while the VPN
is up, and its traffic to them does not go through the tunnel. That is the
point — a speaker on your own LAN cannot be reached down a VPN tunnel — but it
is a real widening of what the kill switch covers. The kill switch itself is
untouched and still enabled. Revert with `nordvpn set lan-discovery off`.


## VPN

Always-on, UK-only, with a kill switch — the box streams debrid content.

**Live and configured already — do not redo the login.** NordLynx, kill switch
on, DNS `103.86.96.100`, autoconnect UK, logged in as hfcoulton93@gmail.com,
subscription active to 2026-09-10. To re-verify just run `nordvpn status` /
`nordvpn account`.

```bash
nordvpn set technology nordlynx
nordvpn set autoconnect on uk
nordvpn set killswitch on
nordvpn set dns 103.86.96.100
```

`vpn/nord-monitor.sh` polls `nordvpn status` every 10s and writes
`/tmp/vpn-status.json` for the shell to read. It also probes BBC's mediaselector
every 5 minutes and rotates the exit on a `geolocation` result — see the UX-003
entry in `STATE.md` for why, and for the two safety rails (never rotate during
Kodi playback; back off 30 min after 3 failed rotations).

Still missing vs. T-004: the latency-threshold auto-rotate, and a systemd unit.

## Packages

```
hyprland  quickshell-git(AUR)  kodi  mixxx  nicotine+  steam  chromium
kitty  wofi  pipewire  wireplumber  brightnessctl  playerctl
nordvpn-bin(AUR)  asciiquarium
hyprglass  hyprfx  hyprglaze  hyprshade      # Hyprland plugins, via hyprpm
```

**`asciiquarium` is not installed.** It's in Arch `extra`, not AUR:
`sudo pacman -S asciiquarium` — hand this to the user.

**hyprpm cannot be driven by an agent.** It attempts an internal `sudo` bootstrap
on *every* invocation, not just first run. Any plugin install is a hand-off.

## Performance

Iris Plus 640 does OpenGL 4.5 / Vulkan 1.0. Target 60fps at 4K, brief dips to 50
acceptable during transitions only.

Measured: Hyprland at ~8.2% of one core with glass on and the grid on screen.

Levers, by impact:
1. hyprglass `blur_strength` / blur radius — by far the biggest cost
2. Simplify any continuous background shader (drifting noise is cheap; particles are not)
3. Pre-compute noise as a texture instead of generating per-pixel per-frame
4. Render the metaball at half-res and upscale
5. Ribbed distortion is cheap (sinusoidal UV offset) — not worth cutting first

**Profile the combination, not individual shaders.** hyprglass + a background
shader + the Quickshell overlay is three layers of shader work per frame.

**Gate `live:` on `ShaderEffectSource` visibility.** A live source rebuilds a
render target every frame for as long as it exists. This shell has already paid
~30% of a core for leaving full-surface work running at rest.

**Any helper spawned from a Quickshell `Process` needs an explicit kill path** —
it does not die with a config reload. An audio-monitor helper once leaked one
polling process per reload; ten were live at ~3.5% of a core each, with load
average 5–6 on a 2-core box.
