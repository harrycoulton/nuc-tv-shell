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
- **Hung app recovery**: **see `docs/BACKLOG.md` T-085 first.** The design
  below assumes SIGTERM works and that `Super+Escape` is free. Neither held
  when Kodi actually hung on 2026-08-25: it ignored TERM because it was
  already mid-shutdown, and `Super+Escape` is bound to `quickshell:focusbar`.
  Worse: **the Rii i25 has no Super key**, so every `Super` chord here is
  untypeable from the sofa. Any panic key must live on the i25's QWERTY face
  (Ctrl/Alt/Shift + letter) or an `XF86*` cluster key.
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



## Audio

Every ticket under the old "Phase 6: Util Menu" heading is closed — T-045..T-048,
T-057 and T-060 — so the heading and its 2026-08-16 preamble moved to
`docs/TICKETS-ARCHIVE.md` with them on 2026-08-21. The finding worth carrying
out of it: **`settings.sh get <section>` reads were all verified correct on
hardware; the faults were always in the writes and in the QML.**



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
### [ ] T-076: Migrate to the Peladn WO4 (Ryzen 5 5600H / Vega 7)

Raised 2026-08-22. The user has bought a **Peladn WO4, Ryzen 5 5600H, 6c/12t,
45W, Radeon Vega 7 (7 CU)** to replace the NUC7i5BNK (i5-7260U, 2c/4t, 15W,
Iris Plus 640). This ticket is the swap itself. What to *do* with the extra
headroom afterwards is T-070 and T-030, both of which need rewriting against
the new chip — see "Downstream" below.

**The plan is a straight SSD transplant**, not a reinstall. The install is far
more portable than it looks, and this was verified rather than assumed:

- `/etc/fstab` is **entirely UUID-based** — no `/dev/` paths anywhere.
- The kernel cmdline carries **no Intel-specific parameters**: `nowatchdog
  nvme_load=YES splash loglevel=3`. Nothing to strip.
- `MONITOR1 = ""` in `hyprland/config/variables.lua` — the Hyprland wildcard.
  `monitors.lua` and `workspaces.lua` both key off it, so **no live config
  names `DP-1`**. Every `DP-1` in the tree is a comment or the `edid-decode`
  path. The shell does not care which connector the TV lands on.
- `linux-firmware-amdgpu` is **already installed**.
- Everything is on the one NVMe (btrfs `@`/`@home`/… subvols, plus the ESP on
  `nvme0n1p1`), so the disk carries the bootloader with it.

⚠ **Physical check first**: the NUC's drive is an M.2 2280 NVMe (Samsung
MZVL8256HFJD, 238GB). Confirm the WO4's slot is also M.2 2280 NVMe before
committing to this plan.

⚠ **CORRECTED 2026-08-26: the WO4 is barebones — it ships with NO drive.**
This ticket previously said it came with its own 512GB SSD and built the
rollback story on that. It does not. Consequences:

- **The Samsung is the only drive there is.** The transplant is therefore not
  one option among several; it is the only way to have a working box on
  arrival day without buying hardware first.
- **The rollback is no longer "an untouched spare".** The Samsung *will* be
  written to on first boot (journal, pacman, mkinitcpio). The rollback is
  instead that **this install stays bootable on the NUC** — nothing in the
  swap is NUC-specific-destructive, so putting the drive back in the NUC
  recovers the working system.
- ⚠ **That rollback has an expiry.** Once you run `mkinitcpio -P` on the WO4,
  `autodetect` rebuilds the default image around AMD hardware and it will no
  longer boot the NUC cleanly. **Keep the fallback entry (Part 1 step 1) until
  you are certain you are not going back** — the fallback image is built with
  `-S autodetect`, so it boots either machine.
- **A clean install now costs money and a wait.** It would mean either buying
  an SSD first, or wiping the Samsung — which destroys both the rollback and
  the ~70GB of data the repo does not capture. Neither is an arrival-day
  option.

⚠ **Confirm the WO4 takes M.2 2280 NVMe before ordering anything else.** With
no bundled drive there is no second chance here: if the slot is a different
form factor, the box cannot boot at all until a matching drive arrives.

---

#### Part 1 — Do these BEFORE the swap, while the old box still boots

This is the part that actually matters. All three of these are things the
running system cannot fix for itself once it is inside the new box.

**1. Add a fallback initramfs — this is the real blocker.**

`/etc/mkinitcpio.conf` has `autodetect` in `HOOKS`, and
`/etc/mkinitcpio.d/*.preset` lists `PRESETS=('default')` only. **There is no
fallback image.** So the only initramfs on the box contains modules for *this*
hardware: `kms` pulled `i915` and nothing else, and `plymouth` expects early
KMS to work. Booting that on a Vega 7 risks a black screen with no console to
fix it from.

Both preset files already carry the fallback lines, commented out, so this is
an uncommenting job rather than an authoring one:

    sudo sed -i \
      -e "s/^PRESETS=('default')$/PRESETS=('default' 'fallback')/" \
      -e 's/^#fallback_image=/fallback_image=/' \
      -e 's/^#fallback_options=/fallback_options=/' \
      /etc/mkinitcpio.d/linux-cachyos.preset \
      /etc/mkinitcpio.d/linux-cachyos-lts.preset

    sudo mkinitcpio -P
    sudo grub-mkconfig -o /boot/grub/grub.cfg

`fallback_options="-S autodetect"` is the whole point of the exercise — `-S`
**skips** the autodetect hook, so the fallback image carries every module
instead of only the ones this box happens to need. Leave `#fallback_config` and
`#fallback_uki` commented: the first correctly defaults to
`/etc/mkinitcpio.conf`, and the second would build a unified kernel image, which
is not how this box boots.

`grub-mkconfig` is not optional here — without it GRUB never generates the
fallback menu entries, and the image exists with no way to select it.

⚠ **Verify before shutting down**: `/boot/initramfs-linux-cachyos-fallback.img`
exists and is **substantially larger** than the default image (if it is the same
size, `-S autodetect` did not take and the image is worthless for this
migration). Then confirm the fallback entry is really in the GRUB menu, under
Advanced options. Boot **that entry** on the new box for the first boot;
regenerate normally once it is up.

**2. Install the AMD microcode and Vulkan driver.**

    sudo pacman -S amd-ucode vulkan-radeon lib32-vulkan-radeon radeontop

Only `intel-ucode` and `vulkan-intel` are installed today. `vulkan-radeon` is
not optional — **PCSX2 is on `Renderer = 14` (Vulkan)** and will not start
without it, and there is no network-free way to install it after the swap.
Leave the Intel packages installed; they cost nothing and preserve the rollback.

**3. Regenerate GRUB so it picks up `amd-ucode`.**

    sudo grub-mkconfig -o /boot/grub/grub.cfg

**4. Give the ESP a removable-media boot path — the NVRAM entry does not
travel with the disk.** *(Added 2026-08-26. This was missing and is fatal on
its own.)*

`efibootmgr` shows this install's only entry is
`Boot0001* cachyos  HD(1,GPT,038864e9-…)/\EFI\cachyos\grubx64.efi`. That
variable lives in the **NUC's firmware**, not on the SSD, so it does not move
with the drive. And the ESP has **664K used of 511M** — it holds
`\EFI\cachyos\` and nothing else. With no `\EFI\BOOT\BOOTX64.EFI` there is
no path for the WO4's AMI firmware to fall back to, and it reports **no
bootable device** with the disk perfectly intact and the transplant blameless.

    sudo grub-install --target=x86_64-efi --efi-directory=/boot/efi \
      --removable --recheck

`--removable` writes `\EFI\BOOT\BOOTX64.EFI` and **does not touch NVRAM**, so
`Boot0001` and the put-it-back-in-the-NUC rollback survive unchanged.

⚠ Verify: `sudo ls -R /boot/efi/EFI` shows **both** `BOOT/BOOTX64.EFI` and
`cachyos/grubx64.efi`.

**5. Raise the GRUB timeout, or step 1's fallback entry cannot be selected.**
*(Added 2026-08-26.)*

`/etc/default/grub` has `GRUB_TIMEOUT=0` with `GRUB_TIMEOUT_STYLE=menu` — the
menu is drawn for zero seconds and the default entry boots immediately. So the
fallback image would exist, have a menu entry, and still be **unreachable on
the new box** — which is the one boot it was built for.

    sudo sed -i 's/^GRUB_TIMEOUT=0$/GRUB_TIMEOUT=10/' /etc/default/grub
    sudo grub-mkconfig -o /boot/grub/grub.cfg

Put it back to `0` once the WO4 boots clean; the 0 is deliberate, a menu on a
TV is not wanted.

**6. Drop NordVPN's autoconnect and kill switch — last thing before
shutdown.** *(Added 2026-08-26.)* Confirmed live on the box: `Kill Switch:
enabled`, `Auto-connect: enabled`, `Firewall: enabled`. On first boot the NIC
has a new name and no profile; if the kill switch arms before anything is up,
the box has no network and no way to fix it except the TV's own keyboard. This
belongs in Part 1 because it is the same class as the rest — the new box
cannot undo it from inside.

    nordvpn set autoconnect off
    nordvpn set killswitch off

⚠ **This drops the link the session is attached to.** Run it from the TV's own
keyboard, or accept losing the SSH/remote session at that moment — it is the
last step before powering down anyway. Re-enable both once the WO4 has network.

**7. Disable Secure Boot in the WO4's firmware** before the first boot. This
install is not signed.

⚠ Per the project's hard rule, **hand every `sudo` line above to the user** —
do not run them.

#### Part 2 — Expected on first boot, in the order it will bite

- **Network interfaces get new names.** `eno1` / `wlan0` today; the WO4 has
  **dual 2.5GbE plus WiFi 6**, so expect `enp*`/`wlp*`. ⚠ **NordVPN's kill
  switch is on and autoconnect is UK** — if it binds before the new NIC is up,
  the box can come up with no reachable network. Have the WiFi credentials to
  hand as the second path in, and be ready to `nordvpn set killswitch off`
  from the TV's own keyboard. Check whether the 2.5GbE is Realtek and whether
  the in-tree `r8169` claims it.
- **The two DualShock controllers need re-pairing.** `/var/lib/bluetooth` is
  keyed by the *adapter* MAC and the adapter is new, so the pairings recorded
  in `docs/BACKLOG.md` (`90:FB:A6:BD:C6:02`, `7A:E4:9D:05:06:07`) will not
  carry over.
- **`intel_pstate` becomes `amd_pstate`.** The box currently sits on governor
  `powersave` with EPP `performance`. That combination does not transfer, and
  BACKLOG's open question — *does GameMode actually take the governor while a
  game is running* — has to be re-asked from scratch. Check `gamemoded -s` and
  read the governor **mid-session**.
- **The `card1-DP-1` sysfs path will renumber.** Anything doing `edid-decode
  /sys/class/drm/card1-DP-1/edid` needs the card index re-read, not assumed.
- **`intel_gpu_top` is gone** — T-030's profiling commands need `radeontop`.

#### Part 3 — Decisions to re-open once it is stable

- **The display mode is no longer forced by the GPU.** 1080p was chosen for
  legibility (T-066) but was *also* carrying a 44% cut in pixel load. Vega 7 is
  roughly 2x the Iris Plus 640, so 1440p is back on the table on legibility
  grounds alone. ⚠ **If the mode changes, all five
  `--force-device-scale-factor` sites invalidate together** — the four
  launchers plus `system/chrome-flags.conf`. This is the trap the kiosks fell
  into twice; do not make it three.
- **Check the RAM.** Vega 7 is memory-bandwidth-starved and some WO4 configs
  ship DDR4-2666. Confirm speed *and* that it is genuinely dual-channel
  (`sudo dmidecode -t memory`) — single-channel roughly halves the iGPU. Unlike
  the NUC's soldered BGA this is a SODIMM socket, so 3200 is an actual option.
- **`extensions/force-h264` stays.** Vega 7 has no hardware AV1 decode, so the
  reason it exists is unchanged.
- **Kodi's VAAPI switches were tuned around the Iris Plus 640 and are wrong for
  Vega 7.** Read out of the live flatpak profile 2026-08-23 — these four are
  the only non-default `videoplayer.*` values in `guisettings.xml`:

  | setting | now | on the WO4 |
  |---|---|---|
  | `videoplayer.usevaapimpeg2` | true | keep |
  | `videoplayer.usevaapivp9`   | **false** | **true** — Vega 7 decodes VP9 |
  | `videoplayer.usevaapihevc`  | **false** | **true** — and HEVC |
  | `videoplayer.usevaapiav1`   | false | **stays false**, no AV1 on Vega 7 |

  Left as they are, the new iGPU's decoder sits idle and the 5600H software-
  decodes everything. Change them in the FLATPAK profile
  (`~/.var/app/tv.kodi.Kodi/data`) — that is the one the tile opens — then
  re-run `system/capture-config.sh` so the repo carries the new values.
- **`audiooutput.passthroughdevice` is `ALSA:hdmi:CARD=PCH,DEV=1|HDA Intel PCH`
  — an Intel string that will not exist on the WO4.** Passthrough is currently
  `false`, so nothing breaks on day one; it just has to be re-picked before
  passthrough is ever turned on.

**Acceptance criteria**:
- [ ] Boots from the transplanted SSD to the Quickshell bar with no manual step
- [ ] `lsmod | grep amdgpu` loaded; `vulkaninfo --summary` reports Vega 7
- [ ] Shell renders correctly on the TV — bar reserved strip, grid, mercury,
      animated background, all glass shaders
- [ ] All six workspaces reachable **using the Rii remote itself**, not just
      via IPC (see the standing rule — IPC passing is not evidence)
- [ ] Network up, VPN reconnects UK with kill switch on, `nordvpn status` clean
- [ ] Both controllers re-paired and working in PCSX2
- [ ] Kodi, Chromium kiosks, Steam, PCSX2, Dolphin all launch
- [ ] Kodi opens the FLATPAK profile with the skin and sources intact, and
      `./system/testing/test-kodi-probe.sh` passes (the webserver password has
      to be re-entered by hand — the repo redacts it)
- [ ] Sustained-load clocks checked — a 45W H-part in a mini-PC chassis is a
      real thermal question, just a different one from the NUC's
- [ ] The install still boots the NUC if the drive is put back (verified by
      keeping the `-S autodetect` fallback entry until the WO4 is trusted)

**Downstream**: **T-070 needs rewriting** — its whole premise is "GPU headroom
the CPU cannot use", which inverts on a 6-core Zen 3 part. On the 5600H the
order becomes `EECycleRate -1 -> 0` first (reclaim the accuracy, the underclock
is no longer needed), then MTVU (newly viable with 6 cores; it was never
realistic on 2), then `upscale_multiplier 1 -> 3`, then
`accurate_blending_unit 1 -> 2/3`. **T-030's targets are also stale** — they
were written against "consistent 60fps on the Intel Iris Plus 640 at 1080p".

**Dependencies**: none. Blocks T-070, T-030.

---
### [ ] T-077: Workspace order is a number, in five files at once

Raised 2026-08-25. Umbrella diagnosis for T-078..T-081. The user's report:
"rearranging workspaces and adding programs is clunky and hard to change,
I'm thinking there's a lot of hardcoded values rather than clean software."

The diagnosis came back slightly different from that. `config.json` is already
a reasonable data model and the QML already reads it. The problem is that the
**same workspace list exists in five places, and three of them key by NUMBER**:

| File | Holds | Keyed by |
|---|---|---|
| `quickshell/config.json` | order, key, label, type, tiles | `id` (number) |
| `hyprland/config/variables.lua:33` | `NUM_WPM`, `WORKSPACE_NAMES` | number |
| `hyprland/config/windowrules.lua` | app class -> workspace, 9 rules | **number** |
| `hyprland/config/autostart.lua:45` | `[workspace 6 silent] kitty` | **number** |
| `hyprland/config/binds.lua:34` | `SUPER+6` -> terminal | **number** |
| `quickshell/Theme.qml:327` | workspace key -> selector icon | key |

`variables.lua:30` already documents the hazard — *"All three move together or
none do"*. That comment is the ticket. A reorder that misses `windowrules.lua`
does not fail loudly; Kodi just opens on the wrong page, which is exactly the
silent breakage `workspaceIdForKey` was introduced to stop and only ever fixed
on the QML side.

**Root cause, stated once**: `id` in `config.json` simultaneously means the
Hyprland workspace number, the array position, and the sort order.
`NavigationController.qml:1800-1804` walks left/right with `activeWorkspace ± 1`
clamped to `[1, workspaces.length]`, and `:749` validates against the same
assumption. So ids must be contiguous 1..N **in array order** — which means a
reorder forces a renumber, and a renumber is precisely what desyncs the Lua.

**Not doing here**: anything. This ticket is the write-up. The work is:

- **T-078** — split identity from order (unblocks everything)
- **T-079** — generate the Hyprland Lua from `config.json`
- **T-080** — workspace icons + capability roles, kill the magic keys
- **T-081** — generic kiosk launcher
- **T-082** — the Util settings page (what the user actually asked for)

T-082 is near-worthless before T-078 and T-079: a reorder from the UI would
desync the Lua exactly the way a hand edit does today, only faster and more
often.

**Dependencies**: none. Blocks T-078..T-082.

---
### [U] T-078: Split workspace identity from workspace order

Raised 2026-08-25. First real step of T-077. **No visible change** — this is
the enabling refactor, and it should ship invisible.

Today `id` is overloaded three ways (see T-077). Split it:

- **Order** is the array position in `config.json.workspaces`. Nothing else.
- **`id`** stays the Hyprland workspace number. Stable for the life of a
  workspace, allocated once, never edited to reorder.
- **`key`** stays the stable semantic name. Unchanged.

**Changes**:

1. `NavigationController.qml:1800-1804` — `handleSelectorKey` steps the array
   **index**, not `activeWorkspace ± 1`. Left/right walk the list; the id comes
   out of the entry at that index.
2. `NavigationController.qml:749` — the `wsId >= 1 && wsId <= workspaces.length`
   guard becomes "is there an entry with this id", not a range check.
3. Add `indexForId()` / `idForIndex()` next to the existing `workspaceIdForKey`,
   and route every id<->position question through them. No arithmetic on ids
   anywhere.
4. `SelectorBar.qml:58` and `ContentGrid.qml:335` already scan for
   `id === activeWorkspace` — correct as written, leave them, but they become
   the pattern rather than the exception.

**Acceptance**: with ids left at 1..6 the shell behaves **identically** —
left/right through all six, tiles launch, Hyprland follows. Then, as the actual
test, swap two entries in `config.json` **without touching their ids** and
confirm the bar reorders, arrows walk the new order, and each page still shows
its own tiles. (Window *placement* will still be wrong at this stage — that is
T-079, not a regression.)

⚠ Do not renumber anything in this ticket. The point is that renumbering stops
being necessary.

**Progress 2026-08-25** — code done, static verification done, **hardware UAT
outstanding**:

- `NavigationController.qml` — added `indexForId()`, `idForIndex()` and
  `idForStep(delta)` beside `workspaceIdForKey()`. The clamp now lives in
  `idForStep` once, and clamps the INDEX, which is the genuinely bounded thing.
- `handleSelectorKey` left/right go through `idForStep(∓1)`. No arithmetic on
  ids anywhere in the tree — grepped, none left.
- `syncWorkspace`'s `1 <= id <= count` range guard is now `indexForId(id) >= 0`.
- `restoreApp`'s last-resort literal `1` is now `homeWorkspaceId()`; with ids
  decoupled from position there may be no workspace numbered 1 at all.
- `shell.qml`'s `gotoWorkspace` IPC now refuses an unknown id instead of parking
  `activeWorkspace` on a workspace that does not exist — this is the harness the
  reorder gets driven through, so it has to fail out loud.
- `homeWorkspaceId()` already read `list[0].id` and needed no change.

**Test**: `./system/testing/test-workspace-order.sh` — 25 assertions, ALL PASS.
Extracts the five functions verbatim from the QML by brace-matching and runs
them under Qt's own JS engine, so it cannot drift from the source. Headless
(`QT_QPA_PLATFORM=offscreen`), takes no keyboard grab, safe to run with the
shell up. Covers the live 1..6 config, a reorder with ids untouched, sparse ids,
empty/single-entry configs, and a stale `activeWorkspace`.

⚠ That test proves the **navigation maths**, not the compositor.

**Hardware verification 2026-08-25** — driven through the `nav` IPC harness
against the live shell, with Gaming temporarily moved to the front of
`config.json` and **its id left at 3**:

| From | Key | Expected | Got |
|---|---|---|---|
| gaming (3), now first | left | 3 (clamp) | 3 |
| gaming (3) | right | 1 (media) | 1 |
| media (1) | left | 3 (back to gaming) | 3 |
| media (1) | right | 2 (audio) | 2 |
| audio (2) | right | 4 (util) | 4 |

Config restored afterwards and confirmed semantically identical to the
pre-test backup.

⚠ **Still [U], not [x]**: this was IPC, and IPC passing is not evidence the
physical remote works — the standing rule. Needs one walk left/right along the
bar with the Rii in hand.

**Found and fixed on the way: config.json live-reload never worked.**

The reorder was correct on disk and the new navigation code was correct, and the
shell still walked the OLD order until it was restarted. Cause: `FileView`'s
`watchChanges` emits `fileChanged` but does **not** refresh the cached content.
`reloadConfig()` called `configFile.text()` with no `configFile.reload()` first,
so it re-read the copy loaded at startup for the life of the process.

This hid for as long as it did because the only thing editing `config.json` was
the util menu, and every one of those paths goes through
`setBackground()`/`setFont()`/`setAmbience()` — which set the QML properties
directly and write the file as a **side effect**. The live UI was updating from
the property write, never from the file reload. So every section with a mutator
looked fine, and the one part with no mutator — `workspaces` — was unreachable
without a restart.

Fixed by calling `configFile.reload()` in `onFileChanged` before the debounce.
Verified live: with the shell started on one order, rewriting `config.json`
externally now re-orders navigation **with no restart**.

⚠ This was a hard blocker on T-082 that was not visible from reading the code —
a settings page that writes `workspaces` would have saved correctly and appeared
to do nothing.

**Dependencies**: T-077. Blocks T-079, T-082.

---
### [U] T-079: Generate the Hyprland workspace config from config.json

Raised 2026-08-25. The de-duplication. After this, `config.json` is the single
source of truth and the Lua is a build product.

    config.json ──► system/generate-hyprland-workspaces.sh ──► hyprland/config/workspaces.generated.lua

**What gets generated**: `NUM_WPM`, `WORKSPACE_NAMES`, the persistent
`workspace_rule` loop, the per-workspace gaps, the autostart line for the
terminal workspace, and the window rules.

**Window placement moves onto the tile.** Today `windowrules.lua:69` binds Kodi
to workspace `"1"` while the Kodi *tile* already lives in the Media workspace —
the same fact in two languages, one positional. Add to each tile:

    "match": { "class": "^([Kk]odi.*)$" }

and let the generator emit the rule from the workspace the tile sits in. The
regexes are all already written in `windowrules.lua` — this is a move, not an
authoring job. Keep the title-based Chromium fallback rule; it matches three
apps at once and does not belong to a single tile.

⚠ `windowrules.lua`'s header records that **unknown window-rule keys are
silently accepted and dropped** on this build. The generator must therefore emit
only keys already proven to work in the current file, and the acceptance test
has to be a real window landing on a real workspace — `hyprctl` state, not the
generator's own output. (Hard rule 3.)

⚠ Do not generate over `windowrules.lua` wholesale. It carries non-workspace
rules and a lot of hard-won commentary about what silently does nothing on this
build. Generate a **separate** file and leave the rest hand-maintained.

**Reload path**: saving `config.json` must run the generator and `hyprctl
reload`, or the two halves desync until the next restart. Note that a live
Claude Code session may be on the Terminal workspace (hard rule 2) — verify
that `hyprctl reload` does not disturb it before wiring this to an automatic
save.

**Acceptance**: move Gaming above Media in `config.json`, save, and Steam still
opens on the Gaming page. Nothing in `hyprland/config/` edited by hand. `hyprctl
workspacerules` matches the config. `hyprctl configerrors` clean.

**Built 2026-08-25.**

- `system/generate-hyprland-workspaces.sh` → `hyprland/config/workspaces_generated.lua`.
  Deterministic (no timestamps), so an unchanged config gives an empty
  `git diff`; `--check` exits 1 when the file is stale. Refuses to write on
  invalid JSON, an empty workspace list, or duplicate ids/keys, and syntax-checks
  the Lua with `lua -e loadfile` before installing it.
  ⚠ The output is `workspaces_generated.lua`, not `workspaces.generated.lua` —
  Lua's `require` maps dots to path separators, so a dot in the name breaks it.
- Each tile carries a `match` list; the generator emits the placement rule for
  whatever workspace the tile sits on. The combined regexes were split per tile
  (9 hand rules → 14 generated), so the Chromium title fallbacks now belong to
  their own service instead of matching three at once.
- `NUM_WPM`/`WORKSPACE_NAMES` out of `variables.lua`; `workspaces.lua` deleted;
  the ws1/2/3 placement rules out of `windowrules.lua`. Added `WORKSPACE_IDS`
  (bar order), `WORKSPACE_ID_BY_KEY`, `TERMINAL_WORKSPACE`.
- `binds.lua` and `autostart.lua` take `TERMINAL_WORKSPACE` instead of a literal
  6, both guarded for a config with no terminal workspace. Super+6 stays the
  keystroke — it is muscle memory for the escape hatch and needn't equal the id.
- `hyprland.lua` requires the generated file right after `variables` (it needs
  MONITOR1, and binds/autostart need TERMINAL_WORKSPACE from it).

⚠ **The class evidence was kept.** `windowrules.lua`'s comments recorded which
classes were confirmed live and when, which regex the Mixxx `.desktop` file gets
wrong, and the Lua-pattern-vs-regex gotcha that made `pcsx2%-qt` match nothing.
The rules moved; that evidence stayed, as a reference block. Do not "tidy" a
regex in `config.json` without re-reading it.

**Test**: `system/testing/test-hyprland-config.sh` — loads every file in
`hyprland.lua`'s real require order under a stub `hl`, outside the compositor,
and prints the rules it would install. Catches what `lua -e loadfile` cannot: a
nil global, a bad index, a `require` ordering mistake — exactly the risk this
ticket introduced by moving `TERMINAL_WORKSPACE` into a generated file that
`binds.lua` and `autostart.lua` consume. 6 assertions, all pass.

⚠ The stub must **invoke** function arguments, because the whole of
`autostart.lua` lives inside `hl.on("hyprland.start", function() … end)`. The
first version did not, so it tested an empty block and failed a correct config.

**Hardware verification** — `hyprctl reload`, config errors clean, Hyprland and
Quickshell PIDs unchanged, the live Claude session's kitty untouched on ws6:

1. A throwaway window (`kitty --title nuc-wstest`) with its tile on **Gaming**
   landed on **ws 3**.
2. Tile moved to **Media** in `config.json`, regenerate + reload → the same
   window landed on **ws 1**. Placement follows the tile.
3. **Gaming moved to the front of the bar, id left at 3** → the window still
   landed on **ws 3**, and the shell's own left/right agreed Gaming was first.
   One config edit, both halves in step, nothing renumbered.
4. Incidental: a real Kodi window opened from the couch mid-test landed on ws 1
   via the generated rule.

Config restored afterwards and confirmed identical to the pre-test backup.

⚠ **Still [U]**: Steam, PCSX2, Dolphin, GeForce NOW and the three kiosks have
**not** been launched against the generated rules — the throwaway proves the
mechanism, not each regex. GeForce NOW's class was already flagged UNVERIFIED
before this ticket and still is. Open each app once and check it lands right.

**Dependencies**: T-078. Blocks T-082.

---
### [U] T-080: Workspace icons in config, and roles instead of magic keys

Raised 2026-08-25. Two hardcoded tables, same fix.

**1. Workspace icons.** Tile icons are already config-driven — `icon: "kodi"`
resolves `icons/<name>.svg` at `Tile.qml:203`. Workspace icons are not: they go
through `Theme.selectorIcon` (`Theme.qml:327`), a literal six-entry key->name
map into `icons/skin/*.png`. Adding a workspace means editing `Theme.qml`.
Its own comment calls it "the seam between the two" — it should be a field.

- Add `"icon"` to the workspace object in `config.json`.
- Delete `Theme.selectorIcon`. Keep `iconFor()` as the resolver, with a
  fallback glyph for a missing file so a bad icon name degrades instead of
  rendering nothing.

**2. Magic keys.** Beyond the `type` enum, specific key *strings* carry
behaviour: `isPCWorkspace`, `isUtilWorkspace`, `isMainTerminalWorkspace`
(`NavigationController.qml:1593-1602`), `ContentGrid.qml:72` testing
`key === "util"`, `VpnStatusIndicator.qml:177` jumping to `"util"`. You can add
a grid workspace freely today; you cannot rename `util`.

Replace with a `role` field — `"settings"`, `"desktop"`, `"terminal"` — and test
the role. `key` goes back to being an identifier and nothing else. Keep
`switchToKey()`; add `switchToRole()` for the jumps that mean "wherever settings
lives" rather than "the workspace called util".

**3. Dead enum values.** `type === "apps"` is tested in three places
(`NavigationController.qml:1606`, `:1611`, `:1822`) and appears in no config.
Remove it, or if it is a deliberate alias for `app-launcher`, say so once.

**4. Delete the placeholder workspace files.** `MediaWorkspace.qml`,
`GamingWorkspace.qml` and `DJWorkspace.qml` are 5-line empty `Item {}` stubs
from a per-workspace-file design that was abandoned for config-driven grids.
They imply a new workspace needs a new QML file. It does not. (`DJWorkspace`
is doubly stale — `dj` stopped being a key at T-064.)

**Acceptance**: add a seventh workspace with a new icon by editing only
`config.json`. Rename `util` to something else and the settings page still
works and the VPN readout still reaches it.

**Built 2026-08-25. Both acceptance criteria met on hardware.**

- Workspaces carry `icon` (a path relative to `quickshell/`, any png/svg, or a
  bare name resolved as `icons/<name>.svg` like tiles) and `role`.
- `Theme.selectorIcon` deleted. `iconFor()` takes the workspace object; a
  missing file falls back to `Theme.fallbackIcon` via `onStatusChanged`, and
  warns, so a typo shows a wrong icon instead of a hole in the bar.
- Roles: `settings`, `desktop`, `terminal`. Added `currentRoleIs()`,
  `workspaceIdForRole()`, `switchToRole()`. **Only the three flag definitions
  changed** — `isPCWorkspace`/`isUtilWorkspace`/`isMainTerminalWorkspace` — and
  the ~35 call sites across the shell were already reading the flags, so they
  needed no edits at all. `isTerminalWorkspace` stays TYPE-based on purpose:
  "is this page a terminal layout" is a question about the type.
- `ContentGrid`'s `key === "util"` and `VpnStatusIndicator`'s
  `switchToKey("util")` now go by role.
- Dead `type === "apps"` removed from all three places; it appears in no config.
- `MediaWorkspace.qml`, `GamingWorkspace.qml`, `DJWorkspace.qml` deleted.

⚠ **`system/app-launcher.sh` and `system/window-manager.sh` also had to move.**
Both read `select(.key == "pc")` with jq — outside QML entirely, and a rename
from the settings page would have sent every launched app to the wrong
workspace. Now `select(.role == "desktop")` with the key as fallback. Uses
`first(...)` because jq prints every match on its own line otherwise and the
numeric guard rejects a multi-line result. **This is the coupling to check
before adding another role**: grep the shell scripts, not just the QML.

**Bug the tests caught**: `workspaceIdForRole(undefined)` returned the first
role-LESS workspace, because most workspaces have no `role` and
`list[i].role === undefined` is true for all of them. A caller passing a
missing value would have landed on an arbitrary page instead of declining.
Guarded at both ends.

**Hardware verification** (live, over IPC):

1. Baseline — Down on util → `grid` (settings), on pc → `app_running`
   (launcher), on terminal → `app_running` (kitty). All three role-gated.
2. **Renamed every role-carrying workspace** — `util`→`preferences`,
   `pc`→`workbench`, `terminal`→`console` — live, no restart. All three
   behaviours held, and `pc_workspace()` in the shell scripts still resolved 5.
   Under the old key-based code all three would have silently stopped working.
3. **Added a seventh workspace, config-only**, with a different icon and
   **id 7 in bar position 4**. The bar walked 1 → 2 → 3 → **7** → 4, and a
   window matching its tile landed on ws 7. A non-contiguous id sitting
   mid-order is precisely what the pre-T-078 code could not represent.

Config restored and confirmed identical to the pre-test backup.

⚠ **Still [U]**: the icons were verified as *files resolving*, not as pixels on
the TV. Confirm the bar looks right from the couch.

**Dependencies**: T-078.

---
### [U] T-081: One kiosk launcher instead of a script per streaming service

Raised 2026-08-25. `apps/launch-youtube.sh`, `launch-channel4.sh` and
`launch-mubi.sh` are the same Chromium flag block three times over. They differ
in four things: the URL, the `--user-data-dir` profile, whether a TV user-agent
is spoofed (YouTube only), and whether the VPN exception wrapper is sourced
(Mubi only). Everything else — the Vaapi feature list, the h264 extension path,
the autoplay policy, `--kiosk --app=` — is identical.

So adding a streaming service today is: copy a script, add a class regex to
`windowrules.lua`, source an SVG, add a `config.json` entry. Four files for
what is really one row of data.

Replace with `apps/launch-kiosk.sh` taking the four variables, driven from the
tile:

    { "id": "mubi", "label": "Mubi", "icon": "mubi",
      "launch": { "type": "kiosk", "url": "https://mubi.com",
                  "profile": "mubi", "vpnException": true } }

⚠ The `--user-data-dir` paths are live Chromium profiles with **the user's
logins in them**. `~/.config/chromium-youtube`, `-channel4`, `-mubi`. The
generic launcher must derive exactly those same paths from `profile`, or every
service silently logs out and the user has to sign in to all three again on the
TV. Verify the derived path against the existing directories before deleting
the old scripts.

Keep the three old scripts until the generic one is confirmed on hardware —
they are the rollback.

**Acceptance**: all three services launch, **still logged in**, still kiosk,
still hardware-decoding. Mubi still gets its VPN exception. Then add a fourth
service (ITVX — the icon is already in `quickshell/icons/`) with a config entry
and no new script.

**Built 2026-08-25.**

🔴 **THIS TICKET FOUND A LIVE BUG. MUBI AND CHANNEL 4 WERE BOTH BROKEN.**

Both scripts had an explanatory comment placed INSIDE the backslash-continuation
chain:

    --password-store=basic \
    # 1, not 2. The 2 was chosen when ...
    --force-device-scale-factor=1 \

Line continuation joins the lines *before* the `#` is considered, so everything
from the comment onward was cut off. Both launched Chromium with **four flags
and no `--kiosk --app=<url>` at all** — a bare browser window, no page, no
VA-API, no h264 extension, and a window class of plain `Chromium` that the
placement rules could not match. Bash then tried to execute the remaining flags
as commands. `bash -n` parses it happily and exits 0.

Introduced by `7de99da` ("kiosk launchers back to scale factor 1"), which
touched all three and only got away with it in `launch-youtube.sh`. Verified by
running each script's chromium invocation against a fake binary: youtube 14
args, channel4 **4**, mubi **4**.

This is the ticket's own argument. Three copies of one flag block meant three
chances to rot and no single place to notice.

**What shipped**

- `apps/launch-kiosk.sh` — one launcher, taking `--profile`, `--url`,
  `--user-agent`, `--vpn-exception`. Builds the flags as an **array**, so no
  comment can truncate it, and a missing `--url` or `--profile` is a hard error
  rather than a bare browser window.
- Kiosk tiles carry structured fields (`url`, `profile`, `userAgent`,
  `vpnException`) and **no `command` at all**. `NavigationController`'s new
  `commandForTile()` builds it — one function, two call sites.
- `shellQuote()` on every value from config.json. The command is interpolated
  into `sh -c "setsid … &"`, and after T-082 these fields are typed in from the
  couch — a URL with a `;` in it would otherwise run as a command.

⚠ **The profile paths are the user's logins.** `~/.config/chromium-{youtube,
channel4,mubi,geforcenow}` exist and hold live sessions; deriving anything else
signs them out of everything, recoverable only by typing credentials on a TV
with a remote. Asserted in the test.

⚠ The three old scripts are **kept as the rollback** and nothing references
them. Delete them only once the user has signed in to all three post-change.

**Test**: `system/testing/test-tile-launch.sh` — extracts `commandForTile()` and
`shellQuote()` verbatim and runs them under Qt's JS engine, then feeds the
generated command lines to a fake `chromium` and asserts the real argv: `--kiosk`
present, the URL passed, the **pre-existing** profile directory, hardware decode
on, injection quoted, and a URL-less kiosk refusing to launch. 30 assertions.

Cross-checked: the new launcher's argv for YouTube is **identical** to the old
`launch-youtube.sh` (the one script that still worked), order-insensitive diff.

**Hardware verification**

- **Channel 4** launched from its tile: class `chrome-www.channel4.com__-Default`
  (so the placement regex matches), title "Channel 4 | Stream & Watch Live TV",
  landed on ws 1, full 13-flag command line. **It could not do any of this
  before** — it opened a blank browser.
- **YouTube** launched: class `chrome-www.youtube.com__tv-Default`, title
  "YouTube on TV" — the TV UI, which YouTube only serves to the spoofed TV user
  agent, so the `--user-agent tv` path is confirmed end to end.

⚠ **Mubi was NOT launched, deliberately.** `--vpn-exception` drops the NordVPN
tunnel, which this agent session's own API traffic runs over — a transition
risked killing the session mid-change for marginal extra proof, since Mubi's
exact argv (including `--vpn-exception`) is asserted in the test and Channel 4
exercised the identical code path. **Mubi is the one thing the user must test.**

⚠ **Still [U]**: nobody has confirmed the services are still LOGGED IN, which is
the risk that matters. Open all three. The ITVX fourth-service test is also
outstanding.

**Dependencies**: T-079 for the window rule half.

---
### [U] T-082: Workspace editor in the Util settings menu

Raised 2026-08-25. What the user actually asked for. Everything above exists to
make this safe to build.

Add `{ key: "workspaces", label: "Workspaces" }` to `UtilWorkspace.qml`'s
`categories` (`:85`), in the SHELL group next to Wallpaper and Typography.

The write path already exists and is proven: `saveConfig()`
(`NavigationController.qml:246`) plus the `setBackground()`/`setFont()`/
`setAmbience()` mutator pattern. Add `setWorkspaces()` in the same shape.

⚠ That mutator pattern is load-bearing for a reason discovered under T-078: the
live UI updates from the **property write**, not from re-reading the file. Until
T-078 added the missing `FileView.reload()`, a page that only wrote
`config.json` would have saved correctly and changed nothing on screen. Write
`setWorkspaces()` to set the property AND save, like the other three — do not
rely on the file watcher alone.

**What the page does**:

- Reorder workspaces — left/right on a focused row
- Rename, and pick an icon (scan `quickshell/icons/` rather than a fixed list)
- Show/hide a workspace without deleting it
- Add / remove / reorder tiles within a workspace
- Pick a tile's app from the `.desktop` scan `PCWorkspace.qml` already does

**Arrow-key only.** No mouse, no text entry beyond what the on-screen keyboard
(`components/OnScreenKeyboard.qml`) already provides for renames.

⚠ **Every save must run the T-079 generator and reload Hyprland**, or the UI
becomes a faster way to produce the exact desync this whole workstream exists to
remove.

⚠ **Never let the editor renumber `id`.** Order is array position (T-078). A UI
that rewrites ids to match position rebuilds the original bug inside the tool
meant to fix it.

⚠ An empty workspace list, or deleting the workspace holding the settings page,
must not be reachable — that strands the user with no way back on a machine
with no keyboard shortcut out. Guard both.

**Acceptance**: from the couch, with the remote only — reorder two workspaces,
add a tile to Gaming, change a workspace icon, and have all three survive a
reboot with windows still landing on the right pages.

**Built 2026-08-25.**

`{ key: "workspaces", label: "Workspaces" }` in the SHELL group. Root lists the
workspaces in bar order with their position and program count; each drills into
Move up / Move down / Rename / Icon, then its programs, then "Add a program…".
Tiles drill again into Move earlier / Move later / Remove (confirm-gated). All
of it arrow-key only; rename uses the existing on-screen keyboard.

- `nav.setWorkspaces()` follows the `setBackground`/`setFont`/`setAmbience`
  shape — set the property AND save — then **regenerates the Hyprland side and
  `hyprctl reload`s**. Without that second half the bar would show the new order
  while windows kept landing by the old one: the exact desync this workstream
  removed, now reachable from a menu. `hyprctl reload`, never
  `reload-shell.sh` — the latter would tear down the menu the user is standing
  in.
- **Guards, all tested**: an empty list, a list with no `settings`-role
  workspace, a duplicate id, a missing id and a zero id are each refused and
  change nothing. Losing the settings page means losing the only way back on a
  machine with no keyboard shortcut out.
- **Ids are never renumbered** — the editor only ever reorders the array.
- Icons are **scanned** from `quickshell/icons/` on entry to the section, not
  listed in code; a fixed list would rot exactly like the `Theme.selectorIcon`
  table T-080 deleted. A workspace whose icon has been deleted recovers to a
  real one on the next press instead of sticking.
- "Add a program" reads `DesktopEntries`, strips Exec field codes (`%U`, `%f`,
  …) which arrive as literal arguments and stop some apps starting, and
  deliberately writes **no `match` list** — the window class is not knowable
  until the app has run once, and a guessed regex that silently matches nothing
  is worse than none.
- Only `type: "grid"` workspaces offer tile editing; settings/desktop/terminal
  pages build their own contents.

**Two bugs found while driving it**

1. The trailing "Changes apply immediately" footer was a **cursor trap**.
   Returning from a sub-page restored the remembered row index, which landed on
   that unselectable footer, and `seekRow` only moves between selectable rows —
   so Up and Down both did nothing and the page was stuck. Footer removed.
2. The underlying cause was more general and **predates this ticket**:
   `popPage()` restored `listReturnIndex` with only a length clamp, so any page
   that reshaped while you were away (a tile removed, a device gone) could drop
   the cursor on a header. Added `nearestSelectableRow()`, which searches
   outward, and used it on both pop paths.

**Test**: `system/testing/test-workspace-editor.sh` — extracts
`nav.setWorkspaces()` and the nine editor helpers verbatim and runs them under
Qt's JS engine against a stub nav. 44 assertions covering reordering, the
no-renumbering invariant, every guard, tile move/remove, add-a-program
(slugging, dedupe, no invented match), rename leaving key and role alone, and
icon cycling including a vanished icon.

**Hardware verification** — driven through the real menu over IPC, on the live
shell:

- Focused Gaming, activated **Move up**. `config.json` became
  `[1 Media, 3 Gaming, 2 Audio, …]` — **ids untouched** — the generator ran on
  its own, `workspaces_generated.lua` became `WORKSPACE_IDS = { 1, 3, 2, 4, 5, 6 }`,
  Hyprland reloaded, and the shell's bar then walked 1 → 3 → 2 → 4.
- **Move down** put it back. `--check` reports the generated file up to date,
  `hyprctl configerrors` clean, `config.json` byte-identical to the pre-test
  backup. Hyprland's PID never changed.

⚠ **Still [U]**, and this one genuinely needs the couch: everything above was
IPC, and the acceptance criterion is explicitly "with the remote only". Also
untested: survival across a **reboot**, and adding a program end-to-end (the
add path is unit-tested but no added tile has been launched).

**Deliberately not built**: adding or deleting a WORKSPACE from the menu, and
show/hide. Reordering, renaming, icons and programs are what the user asked
for; creating a workspace also needs an id allocator and a type picker, and
deleting one needs to decide what happens to its windows. Worth its own ticket.

**Dependencies**: T-078, T-079. T-080 and T-081 make it better but do not block.

---
### [U] T-083: Create a workspace, and pick icons from a list

Raised 2026-08-25, on the user's request after T-082 shipped: "i want to be able
to create a new ws and add an icon easily", then "icons for apps also plz".

T-082 deliberately left creation out. Two things made that the wrong call:
cycling ~50 icons one activate at a time to find the one you want is not
something anyone does twice from a sofa, and a create with no delete makes every
mistake permanent from the couch.

**Done**

- **Add a workspace…** on the section root. Names it through the on-screen
  keyboard, then walks straight into the new workspace's own page, where Icon
  and "Add a program" are one press away.
  - id is **max+1, never the smallest free gap** — a freed id can still be live
    in Hyprland (a persistent rule, a window that outlived the edit), and
    handing it straight back out would silently adopt whatever is there.
  - key is slugified from the name and **uniquified** (`media`, `media-2`, …);
    `workspaceIdForKey` returns the first match, so a duplicate would make the
    second unreachable by key forever.
  - type `grid`, no tiles, first scanned icon, and **no `role`** — a second
    workspace carrying a role would shadow the first.
- **Delete this workspace**, confirm-gated. Refuses any workspace with a role
  (settings strands this menu, desktop strands the launcher, terminal strands
  the escape hatch) and any workspace still holding programs.
- **Icon is now a drill-down picker**, not a cycle — a list of every file under
  `quickshell/icons/`, with the current one marked.
- `Tile.qml` resolves its icon through `Theme.iconFor` instead of hand-building
  `icons/<name>.svg`, so a TILE can use any scanned file including the PNGs
  under `icons/skin/`. Bare names still resolve exactly as before.

**Test**: `test-workspace-editor.sh` extended to 44 → 71 assertions covering
creation, id allocation, key uniquifying, blank/garbage names, and every delete
guard. It also now **fails instead of hanging**: a `ReferenceError` inside
`Component.onCompleted` aborts before `Qt.exit()`, so the engine idles forever
with a partial pass list — which is what happened when the extract list fell out
of step with the helpers. Timeout plus an error grep.

**Tile icons — the second half, done 2026-08-25**

An `Icon` row on the tile page, drilling into the SAME picker the workspaces
use. One rows block serves both: `panelPage === "tileIcon"` flips the subject
and the pick action, because the list, the keys and the marking of the current
one are identical and duplicating them is how two pickers drift apart.

⚠ `popPage()` from `tileIcon` returns to `wsTile` and **must not clear
`selectedTileIndex`**, unlike every other pop in this file — the tile page has
no tile without it.

`setTileIcon()` refuses an out-of-range tile index and an unknown workspace.

**Hardware verification — the user did it themselves, from the remote**, while
this was being written:

- Created a workspace named "models" from **Add a workspace…**: got `id 7`
  (max+1), `key models`, `type grid`, and picked `icons/power.svg` from the
  picker.
- Moved it to bar position 4 — so the order is Media, Audio, Gaming, **models**,
  Util, PC, Terminal with **ids `1, 2, 3, 7, 4, 5, 6`**. A non-contiguous id
  sitting mid-order, created and placed entirely from the couch.
- The generator ran on its own, `workspaces_generated.lua` matched, Hyprland
  had workspace 7 live, `hyprctl configerrors` clean.

That is T-082's and T-083's acceptance met with the remote, not over IPC.

Separately verified over IPC: the tile picker lists all 48 icons under
`quickshell/icons/`, marks the current one, writes the picked path to the tile
and pops back to it. Test residue (one tile icon) reverted; `config.json`
byte-compared against the pre-test backup, and the user's new workspace was
preserved.

**Still to do**

- [ ] Confirm a tile with a newly picked icon RENDERS right on the TV — the
      value is stored and `Tile.qml` resolves it, but nobody has looked at the
      grid since.
- [ ] Delete a workspace from the remote (create and icon are now confirmed).

**Dependencies**: T-082.

---
