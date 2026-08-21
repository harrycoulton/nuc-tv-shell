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

### [~] T-060: Polish pass — the PC workspace and the util menu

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
