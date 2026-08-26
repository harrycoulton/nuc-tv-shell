# Backlog — future & separate-project tickets

> Split out of `TICKETS.md` on 2026-08-15. None of this is part of finishing
> the TV shell.
>
> - **T-031..T-035** — nice-to-have polish, deliberately deferred.
> - **T-036..T-042** — the `crate-dig` / Vibesort / Autodig music-tooling
>   project. A different product that happens to share this ticket numbering.

## Phase 7: Stretch Goals (Future)

### [ ] T-031: Dynamic Steam game tiles
Parse `~/.steam/steam/steamapps/` to list installed games. Show each as a tile with cover art on the Gaming workspace. Launch games directly via `steam steam://rungameid/XXXXX`.

### [ ] T-032: Music visualiser
Ambient audio visualiser on the DJ workspace background when Mixxx is playing. Use PipeWire to capture audio output and drive a shader-based visualisation.

### [ ] T-033: Screensaver / ambient mode
After N minutes of idle, dim the UI and show a slow ambient visual (drifting noise, album art, clock). Any key press returns to the shell.

### [-] T-034: Bluetooth management
**Superseded by T-048** (built 2026-08-16), which shipped the Util workspace's
Bluetooth scan / connect / disconnect lists. Left here marked rather than
deleted because the number is easy to mistake for live work. Current bluetooth
work lives in `TICKETS.md` as T-048 (list usability) and T-057 (the connection
popup).

### [ ] T-035: System updates
Add a tile on Util workspace that checks for and installs system updates. Shows available updates count, runs `pacman -Syu` with a progress display. Requires careful handling (don't update mid-stream).


### [ ] T-061: Replace the terminal's CachyOS splash

> Raised 2026-08-20. **The user's explicit call: backlog, not now.**

"There's graphical issues with the cachy terminal at this resolution and zoom. I
want something that looks better and is clean and matches the terminal. Maybe an
ascii camel? Stick it in the backlog."

**What it actually is** (checked 2026-08-20): the login shell is fish
(`getent passwd` -> `/bin/fish`), and `~/.config/fish/config.fish:1` sources
`/usr/share/cachyos-fish-config/cachyos-config.fish`, which runs **fastfetch**
with the CachyOS logo on every new terminal. The artefacts are fastfetch's logo
rendering at this resolution and kitty font size — not a kitty bug, and not
anything this repo owns yet. (`.zshrc` sources the zsh equivalent, but fish is
the login shell, so fish is the one that matters.)

**What to do when it comes up**: a custom `~/.config/fastfetch/config.jsonc`
with an ASCII camel as the logo and the module list cut down to what is worth
reading on a TV, in the project palette. Or drop fastfetch and just print the
camel. `system/blinking-eye/eye-loop.sh` is the existing precedent for terminal
ASCII art on this box — match its approach rather than inventing a second one.

**Note (corrected 2026-08-21)**: this used to say "T-059 changes what the left
terminal pane runs, and the splash appears in every pane — do that first."
Both halves are dead. **T-059 is `[-]`, superseded by T-064**, which deleted the
3-pane terminal workspace outright; there is ONE terminal now and one splash.
Nothing blocks this ticket any more.

⚠ `system/blinking-eye/` is still named above as the precedent for terminal
ASCII art, and it still is — but **nothing calls it** since T-064. It is kept
deliberately, not dead code. Read it for the approach; do not assume it runs.


### [ ] T-062: PC dock nice-to-haves — minimise-on-Home, tile-to-fit

> Raised inside T-053 and **explicitly deprioritised by the user, 2026-08-20**:
> "We can leave things open when going home tbh, it's fine as it is. Maybe
> leave it as a ticket that's in the backlog and not essential."

Two behaviour changes that were part of T-053's original wish list. Neither is
a bug — the dock works, and these are refinements.

- **Home minimises every window on the PC workspace**, rather than leaving them
  open behind the bar. ⚠ Weigh this against **UX-001**, which deliberately
  exempted the PC workspace from Home closing anything, on the grounds that its
  taskbar exists to switch between apps that stay open. The user has now
  independently landed on the same answer. If this is ever built, it should
  minimise (park on the shelf), never close.
- **Open windows tile to fit** — however many are open, they share the screen.
  The PC workspace has no tiling policy today; windows land wherever Hyprland's
  dwindle layout puts them.

Both are cheap to attempt now that the dock's pointer path works and
`window-manager.sh` can move a window by address without focusing it first
(T-053) — that primitive is what a tiling pass would be built on.

---

### [ ] T-050: Play to a WiiM Plus from the Audio Output list

> **Moved here from `TICKETS.md` on 2026-08-20 at the user's call** — "wiim
> tickets put in backlog". It was sitting at `[U]`; it is not accepted and not
> abandoned, just not queued.
>
> It is one rename away from working: the blocker is the `&` in "Camel & Pigeon
> HiFi", which PipeWire escapes to `\038` in the node name so no selection path
> can address the sink. **Rename the device in the WiiM Home app to drop the
> `&`** and re-test before writing any code for this.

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

---

### [ ] T-070: PCSX2 has GPU headroom it isn't using

Raised 2026-08-21, after the user reported Need for Speed "ran the best it ever
did" following T-066's move to 1080p — the first hard evidence of what this box
can do with PS2 emulation.

**Read from the live `PCSX2.ini`** (`~/.var/app/net.pcsx2.PCSX2/config/PCSX2/inis/`):

- `upscale_multiplier = 1` — rendering at the PS2's own native 512x448 and
  letting the display stretch it. The GPU is doing almost nothing.
- `Renderer = 14` — Vulkan, i.e. the hardware renderer, so upscaling is
  available and cheap.
- `EECycleRate = -1` — the EE is underclocked one notch. That is a speedhack:
  it buys speed in some games and breaks timing in others.

**Why this is worth doing**: PCSX2's bottleneck on an i5-7260U is the CPU (the
EE and VU recompilers, on 2 physical cores), and internal upscaling is **GPU**
work. So raising `upscale_multiplier` to 2x or 3x should cost almost nothing in
frame rate while making everything dramatically sharper — 3x is 1536x1344,
which suits a 1080p output well. The Iris Plus 640 has 64MB of eDRAM and was
never the limit here.

**What to do**: raise it a notch at a time with the same game, and check whether
`EECycleRate` can go back to 0 now that the display is lighter — an underclock
that is no longer needed is just an accuracy loss.

---

## The two things that are probably worth more than any PCSX2 setting

Measured 2026-08-21 while answering the user's question about what could make
PS2 gaming better. Both are about the CPU keeping its clocks, which is what
PCSX2 actually runs on — the EE and VU recompilers are single-thread bound and
this is a 2-core / 4-thread i5-7260U, soldered BGA, so there is no upgrade path.
Everything below is about getting the most out of the chip that is there.

**1. The governor is `powersave`, and nobody has checked that GameMode changes it.**

    cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor   -> powersave

`apps/launch-pcsx2.sh` (and the Dolphin and GeForce NOW launchers) pass
`LD_PRELOAD=libgamemodeauto.so`, and `gamemoderun` is supposed to switch the
governor to `performance` for the duration. **That has never been verified on
this box.** If `gamemoded` is not running, or lacks the permission to set the
governor, then every emulation session so far has run on the power-saving
profile. Check `gamemoded -s` and read the governor again *while a game is
actually up*, not before or after.

**2. The package idles at 73°C, on a 15W part.**

    sensors -> Package id 0: +73.0°C  (high = +100.0°C)

That is warm for an idle NUC, and it matters more here than it would almost
anywhere else: PCSX2 lives on **sustained turbo** (3.4GHz on this chip), and a
part already at 73°C doing nothing will fall out of turbo quickly under load.
On a NUC7i5BNK that reading usually means a dust-clogged blower and eight-year-
old thermal paste. **Cleaning the fan and repasting is the one hardware fix
available on this machine, it is cheap and well documented, and it could
plausibly be worth more than every software setting in this ticket combined.**

⚠ This is a physical job on the user's own hardware — hand it to them, do not
try to work around it in software.

**Also settled while looking**: peripherals are not a gap. Two DualShock-style
controllers are already paired (`90:FB:A6:BD:C6:02`, `7A:E4:9D:05:06:07`) and
the PS2's layout *is* the DualShock layout. The only upgrade worth considering
is running one over USB, which removes Bluetooth latency and sidesteps T-065's
idle-disconnect logic entirely.

⚠ **Correction to the record**: `docs/TICKETS-ARCHIVE.md` (T-017) says PCSX2's
"BIOS not configured — first real launch will hit PCSX2's setup wizard". That is
**stale**. The BIOS dumps are in place (dated July 2024) and PCSX2 has really
been played.

---

### [ ] T-071: The util category column ignores the stagger cap

Split out of T-069 when that closed, so it is not lost with it. **Not a live
complaint** — the user reported the util page as slow on 2026-08-20 and did not
after T-066's move to 1080p, so this is a latent mismatch rather than something
anyone can feel.

`NavigationController` caps its reveal stagger queue at `revealSlots: 4`, with a
comment explaining why: a held arrow fires a workspace change every ~150ms, so a
queue longer than the budget never finishes and reads as a stutter rather than
an animation. `UtilWorkspace`'s category cards do not honour that cap — they
pass `index: catCard.index`, the real index, against a **14-entry** list, so the
last card starts at `13 x 26 = 338ms` and lands at 618ms after the page swap.

**Fix if it ever resurfaces**: `Math.min(index, Theme.revealSlots)`, or compress
the stagger once the queue is longer than the budget. Do NOT shorten
`revealStagger`/`revealIn` globally — they are shared with the bar, the tiles
and every grid page, all of which are inside budget. The fault is one page
ignoring the cap, not the constants.

---

### [ ] T-085: Killing a hung app needs to be one keypress, not a debugging session

**Investigation, not a build ticket.** Answer the questions below before
implementing T-029's "Hung app recovery" bullet, which assumes a simpler world
than the one observed.

**Why this exists**: on 2026-08-25 Kodi hung twice in one evening. Both times
the only way out was an agent session finding PIDs by hand. There is no route
from the remote, and the user is sitting in front of a TV with a Rii i25.

**What actually happened** (`~/.var/app/tv.kodi.Kodi/data/temp/kodi.log`):

- Kodi *accepted* the quit, then blocked in shutdown waiting on the Umbrella
  addon's service thread:
  `CPythonInvoker(4, .../plugin.video.umbrella/service.py): waiting on thread ...`
  repeating two to three times a second for five minutes. An earlier run
  logged `script didn't stop in 5 seconds - let's kill it`.
- **SIGTERM was ignored both times.** The app was already mid-shutdown, so
  there was nothing left to ask. Only SIGKILL moved it.
- The Flatpak runs as *two* processes — the `/bin/sh /app/bin/kodi` wrapper and
  `/app/lib/kodi/kodi.bin`. Killing one leaves the other.

**Trap worth keeping**: `pkill -f 'kodi.bin|/app/bin/kodi'` **killed the
invoking shell**, because `pkill -f` matches against its own command line,
which contains the pattern. Never pattern-match a string that appears in the
killing command itself. Use PIDs from `pgrep`, `pkill -x`, or
`flatpak kill <app-id>`.

**Hard constraint — the i25 has no Super key.** Confirmed by the user
2026-08-25. Every `Super` chord in `hyprland/config/binds.lua` is therefore
**unreachable from the remote**: the four focusbar binds (`Super+Space`,
`Super+Escape`, `Super+H`, `Super+BackSpace`) and, more seriously,
`Super+Shift+Escape` — the only documented way to hand a stuck Quickshell
keyboard grab back to Hyprland. From the sofa, that escape hatch does not
exist; the fallback is `pkill -x quickshell` from a terminal, which means a
keyboard. The remote reaches the bar only via the `XF86*` cluster keys.

Whatever this ticket lands on must be typeable on the i25's 45-key QWERTY
face: Ctrl / Alt / Shift and letters, or an `XF86*` cluster key, or a
long-press. It must also be hard to fire by accident — a bare key is wrong
for something that SIGKILLs the focused app.

**Conflict to resolve**: T-029 proposes `Super+Escape` as the panic key. That
chord is both already taken (`quickshell:focusbar`) *and* untypeable on the
remote. Note that this cuts the other way too: the four Super focusbar binds
are dead weight from the sofa, and `Super+Shift+Escape` needs a
remote-reachable equivalent regardless of what happens to the kill gesture.

**Stopgap already in place** (2026-08-25, `hyprland/config/binds.lua`):
`Ctrl+Alt+K` -> `hl.dsp.window.kill()` (forcekillactive) and `Ctrl+Alt+R` ->
`quickshell:release`, both `locked`. That covers the common case from the
remote. It does **not** close this ticket: `window.kill` needs a focused
window, and the observed Kodi hang was mid-shutdown, where the process can
outlive its surface. The process-level route is the open part.

**What to investigate**:

- **Right target, right signal.** Compare `flatpak kill tv.kodi.Kodi`, SIGKILL
  to the process group (`kill -- -<pgid>`), and per-PID escalation. Establish
  which one leaves nothing behind, including `bwrap`.
- **Non-Flatpak apps.** PCSX2, Dolphin and Chrome are launched differently and
  may need a different route; a fix that only works for Flatpaks is half a fix.
- **Can the shell detect the hang itself?** Rather than making the user judge
  it: a Wayland frame-callback timeout, or `/proc/<pid>/stat` state, may be
  enough to mark a window "not responding" and offer the kill unprompted.
- **Where the affordance lives.** Long-press on the remote's Back or Home, a
  Util workspace entry, or an automatic prompt after N seconds. It has to be
  reachable with the remote alone and hard to fire by accident.
- **Whether the Kodi fault is separately fixable.** `plugin.video.umbrella`'s
  service thread is the actual culprit here. Updating or disabling that addon
  may remove the most common hang without any shell work — worth checking
  before building machinery to survive it.

**Acceptance criteria**:

- [ ] One documented gesture on the Rii force-closes the focused app, with no
      terminal and no agent session
- [ ] Verified on a Flatpak app (Kodi) *and* a native one
- [ ] Escalates TERM -> KILL on a timeout; never blocks waiting on a TERM that
      will not be answered
- [ ] No orphaned wrapper, `bwrap` or child processes afterwards
- [ ] Shell returns to the selector bar in a clean navigable state
- [ ] The `pkill -f` self-match trap is written down where the next person
      will hit it, not just in this ticket

**Tests**:

```bash
# A TERM-proof victim, so the escalation path can be tested without waiting
# for Kodi to misbehave again.
setsid sh -c 'trap "" TERM; exec sleep infinity' &
VICTIM=$!
kill -TERM $VICTIM; sleep 1; kill -0 $VICTIM && echo "OK: survived TERM, as intended"

# Whatever the shell ends up invoking should still clear it:
# <force-close command> $VICTIM
kill -0 $VICTIM 2>/dev/null && echo "FAIL: still alive" || echo "OK: gone"

# Flatpak two-process check - both must go.
flatpak run tv.kodi.Kodi & sleep 20
pgrep -a kodi          # expect the sh wrapper AND kodi.bin
# <force-close>
pgrep -a kodi || echo "OK: no survivors"
pgrep -a bwrap | grep -i kodi || echo "OK: no orphaned sandbox"
```

**Dependencies**: none to start. **Blocks** the "Hung app recovery" bullet of
T-029 — do not close that bullet without answering this.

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
