# Where the project actually is

Rewritten 2026-08-15, replacing `CONTEXT.md`, `GLASS-CONTEXT.md`, `UX-ISSUES.md`
and `.claude/RESUME.md`. Those four overlapped, contradicted each other on
workspace order, and carried long superseded investigations as if they were live.

---

## Right now

### The board cleared out — 2026-08-21

Seven tickets closed in one day: **T-055** (the critical grab bug), **T-068**
(dock input region), **T-054**, **T-047**, **T-048**, **T-072** and — that
evening, across three passes — **T-060**, the polish pass. All confirmed by the
user on the real hardware, not by a measurement taken here.

**What is actually left**, and it is short:

| | | |
|---|---|---|
| **T-073** | ambient music doesn't duck for app audio | raised 2026-08-21, not started |
| ~~T-060~~ | polish pass, PC + util | **CLOSED 2026-08-21** — "ok its fine as is". Full arc in the archive |
| ~~T-028~~ | boot-to-shell | **CLOSED 2026-08-23** — "t-028 verified". Cold boot to the shell, no login prompt, 26.2s |
| T-029 / T-030 | Phase 6 hardening, what is left of it | resilience, perf audit |
| **T-076** | migrate to the Peladn WO4 | raised 2026-08-22, not started. The pre-swap fallback initramfs is the blocker |

**The glass over running apps is real glass now (T-060, 2026-08-21).** The
notice toast and the volume OSD were the last two surfaces refracting the
shell's own copy of the wallpaper instead of what was on screen — the same
fault T-072 found in the PC dock, and for the same reason: they are the only
two surfaces deliberately mapped in `app_running`, so they were the only two
that were wrong all of the time. Both wear hyprglass now and their two
quarter-scale blur plates came out of `shell.qml`. The general rule is in
`docs/GLASS.md`: **a `LiquidGlass` caller must unmap in `app_running`.**

**The PC workspace's UI is rofi, and it was never treated as one of our
surfaces (T-060, 2026-08-21).** `PCWorkspace.qml` is `visible: false` — the
launcher replaced it — so the rasi *is* the PC page. It was painting 90%-opaque
rows over glass hyprglass was already drawing (the T-072 fault again), wearing a
solid bone slab as its focus, opening underneath the selector bar, and it was
the only surface in the shell sized in raw screen pixels rather than authored at
4K through `Theme.s()`. `system/app-launcher.sh` is that scaling step now, so
**the rasi and the script have to move together.**

**The box is now reproducible from the repo — mostly (T-074, T-075,
2026-08-21).** `system/manifest/` holds the generated truth: every explicit
pacman package, every AUR one, the flatpaks with their origins, and the hyprpm
plugin commits. `packages.txt` is the curated bootstrap list and says so; where
they disagree the manifest wins. Two things it turned up that would have made a
rebuilt box quietly different: **quickshell comes from `noctalia-qs`**, not the
AUR `quickshell-git` the list named, and the **Kodi that launches is the
flatpak**, whose profile was never being backed up.

**Still NOT in the repo, deliberately**: the PS2 BIOS and PCSX2 memory cards
(the user's call — "bios and memcards dont worry"), and root-owned config
(`/etc/greetd/config.toml`, T-028's target). The memcards are the irreplaceable
ones; an SSD swap carries them, a dead SSD does not.

**T-065 closed 2026-08-21**, and the threshold is **2 minutes** now, not 22 —
the user's call once they had watched it work. It closed on a bug the original
verification could not have found: a DualShock resting untouched emits ~144
events/second of ±1 stick jitter, `drain()` counted any event as use, and that
pad could never idle out while the user's other pad worked from identical code.
**The virtual `/dev/uinput` gamepad it was verified against is silent when idle,
because it only emits what the test tells it to.** Full arc in the archive.

### T-028 is closed — 2026-08-23, on a real cold boot

**The box now boots straight to the Media tile with no login prompt.** greetd's
`initial_session` runs `/usr/bin/start-hyprland` as `camelandpigeon`;
`[default_session]` is untouched, so logging out still lands on the greeter and
this is an autologin rather than a one-way door. The root edit was applied by
the user via `system/t028-apply.sh` (which also has `--revert`, restoring from
its own timestamped backup).

`system/t028-verify.sh` checks one boot against the acceptance criteria and
appends the result to `system/testing/t028-boot-log.txt`. The recorded boot —
2026-08-23 12:39 — passed all 11: autologin config, session owner, VPN
connected to `uk2339` in the UK, quickshell + nord-monitor + watchdog alive, a
real output (`DP-1`, not the headless placeholder), hyprglass loaded, 6
workspaces, **26.249s** total.

Two hedges worth keeping:

- **One clean boot is logged, not the three the ticket asked for**, and "no
  login prompt appeared" plus "the Rii i8 navigates all six workspaces" are
  eyeball criteria the user confirmed rather than anything recorded. Nothing
  post-hoc distinguishes an autologin from a manual login completed seconds
  earlier — the config check is as close as a script gets. Run
  `system/t028-verify.sh` after any future cold boot; it counts the clean ones.
- **11.3s of the 26.2s is firmware.** Over 40% of the boot is the NUC's own
  POST and no change in this repo touches it. T-076's box swap will move that
  number more than anything software can.

The util page's first-paint beat, carried into T-028 from T-060, was **not**
part of what was verified — it was never measured. If it still shows on
arrival at ws4 it needs its own ticket.

### T-055 is CLOSED — 2026-08-21, confirmed on the physical remote

The user: **"Works!!"** It took **three** proposed mechanisms, two of which they
disproved on hardware, and the full arc is in `docs/TICKETS-ARCHIVE.md` under
T-055. The one-line version: **`WlrLayershell.keyboardFocus` is a binding, and
`state = "selector"` re-asserts nothing when the state is already `"selector"`.**
Nothing ever asked Hyprland for the keyboard back. `regrabKeyboard()` now forces
the binding's value to change, hooked to the compositor's own `closelayer>>rofi`
so it does not care which of rofi's three entry points was used.

Three things from it worth carrying forward:

- **`vinput.py` never reproduced the user's failure** — not before the fix, not
  after. It is the libinput path and it is still not the Rii. Every claim on
  this ticket that rested on it was wrong.
- **The user's workaround was better evidence than any local measurement.**
  "Only click launch app, open an app, then close or minimise the app" is what
  condemned a 1ms re-grab pulse: what works for them is a state change lasting
  many frames, and QML coalesces sub-frame property writes into no net change at
  all. **Ask how they recover, not just what breaks.**
- The bar's debug readout now carries `grab:Y|n` and `rg:N`, deliberately kept.

### The earlier write-up of the same ticket — 2026-08-21

The critical one. **The bar never asked for the keyboard grab back**, and the
reason it looked unfixable is that every test had been driving the one path
where the old code happened to be right.

`appLauncherProcess.onExited` decided whether to restore the bar with
`liveWindowCountOnActiveWorkspace() === 0`. That answers "did the launcher start
something?" only when the launcher was opened over an **empty** workspace. Open
it the way the user actually does — `PCTaskbar`'s `+ LAUNCH APP` button, with an
app already up — and the count is non-zero whichever thing happened, so the
shell stayed in `app_running`, `keyboardFocus` stayed `None`, and the arrows
were dead until a click. It now compares against a `windowCountAtLaunch`
baseline taken in `beginAppLaunch()`, and on dismissal does the light demote
(`state = "selector"` + `requestBarFocus()`) rather than `returnToBar()`, which
would close every app on the workspace.

**Why it survived so long, and the lesson.** Down on the PC workspace with a
window open *focuses that window* instead of opening rofi, so the broken path is
reachable only through the dock's mouse button — and no automated test had ever
clicked it. `vinput.py` had been used for keys since T-053 but never for this
button. **The reproduction was the hard part; the fix was six lines.** When a
bug "does not reproduce", check whether the test can even reach the code path
the user is on.

Three stale workspace literals came out with it, all from the order in which
**6 meant PC** — `beginAppLaunch()` dispatched `hl.dsp.focus({workspace = 6})`
and really did move the compositor onto the Terminal workspace on every launcher
open (`Workspace 6 activated on "DP-1"`, then `activewindow>>kitty,nuc-terminal`
in the compositor's own event stream); the `openwindow` handler retired rofi on
`wsName === "6"`, so on the PC workspace it never retired it at all; and the
`pendingAppLaunch` match still named `"5"`/`"6"`. `app-launcher.sh`'s own
compensating dispatch back to the PC workspace is the only reason the first of
those was intermittent rather than constant — a good fit for T-054's
"**sometimes** opens in other spaces", which is now `[~]` with four consecutive
launches landing correctly.

⚠ **T-055 is `[U]`, not closed.** It is verified through `vinput.py`, which is
the libinput path but is not the physical Rii — and that exact distinction is
what disproved the previous theory. The user still has to press the key.

### The workspace order changed, and ws5 is gone — 2026-08-20 (T-064)

Six workspaces, contiguous, no scratch: **Media, Audio, Gaming, Util, PC,
Terminal**. Util moved 6→4, PC moved 4→5, and **the 3-pane terminal workspace
that was 5 was removed outright**; the old ws7 "dev" scratch took its key and
its place at the end, so `dev` no longer exists as a workspace or as a key.

Three things went with ws5, and they matter more than the renumbering:

- **The blinking eye is gone.** It ran in ws5's top-right pane and was half of
  the CPU cost `apps/freeze-background.sh` was written to shed around a game
  launch — this was the "process that breaks when opening a gaming app" the
  user reported. `FREEZE_PATTERNS` is now Chrome alone.
- **T-063** (ws5 comes up in the wrong shape) and **T-059** (the AI pane's trust
  prompt) are **superseded** — both were about panes that no longer exist. The
  "Workspace 5's layout is asserted now" investigation below is history, not
  live guidance.
- **`system/terminal-layout.sh` and `system/blinking-eye/` are still in the tree
  and nothing calls them.** The user said "for now", so they were kept rather
  than deleted. Do not remove them as dead code; do not wire them back up
  without a ticket.

One real hardcoded id turned up and was fixed: the selector's Right clamp was
`Math.min(7, ...)`. It now reads `workspaces.length`. Everything else in QML
already branched on the stable `key`, which is what made the rest of this a
config change.

⚠ The terminal window autostart spawns is now `nuc-terminal`, but a shell that
has been running since before this change still has `nuc-dev-terminal` on that
workspace. `NavigationController`'s focus-by-title uses the regex
`nuc-(dev-)?terminal` so Down works either way — verified live on the old
window. Drop the `(dev-)?` once the box has been rebooted.

**Verified live**, not just edited: `hyprctl configerrors` clean after reload,
six persistent workspace rules and no ws7, selector bar shows six bubbles in
order, Left/Right clamps at Media and Terminal, the Util page and the PC dock
both work on their new ids, and Down on Terminal focuses the kitty.


### The UAT passes of 2026-08-20 — two of them, same day

**Evening pass (the second one).** The user tested the seven tickets that had
been sitting at `[U]` and gave verdicts on six:

| | | |
|---|---|---|
| T-064 | workspace reorder | **"all good"** — closed |
| T-057 | bluetooth connect toast | **"all good"** — closed |
| T-058 | volume keys + popup | **"all good"** — closed |
| T-052 | terminal band corruption | **"seems fine"** — closed, see the hedge below |
| T-055 | bar doesn't take the keyboard back after rofi | **"still an issue. Critical bug."** — **REOPENED** |
| T-047 | util menu activation model | **"I do not remember"** — no verdict, needs a guided demo |
| T-050 | WiiM as an audio output | moved to `docs/BACKLOG.md` at the user's call |

Three things that matter more than the tally:

- **T-055 is the top of the board now.** The theory that `f9b5441` fixed it as a
  T-053 side effect is **disproven on the real remote** — which is exactly the
  trap this project keeps falling into: it measured fine on a virtual keypress
  down the libinput path, and that has never been proof. The user deferred it
  ("let's come back to it"), so it is `[ ]` and not in progress, but it strands
  them in a dead shell needing a mouse on a box with no mouse.
- **T-052's "seems fine" is weaker than the other three verdicts**, and that band
  has now been fixed three times and regressed twice. If it corrupts again,
  raise a new ticket and re-diagnose — do not assume the old cause.
- **T-047 could not be tested cold.** "Activation model and feedback" is too
  abstract to evaluate from the sofa without being walked through the specific
  rows. That is a ticket-writing lesson, not a user failure.

**Also raised in that pass: everything that isn't the shell is too small on the
TV** — GeForce NOW, Chrome, the system apps, Dolphin. Now **T-066** (the global
display-scale decision) and **T-067** (the apps a global scale can't reach). The
shell itself is correctly sized, and that is the clue: it derives from a screen
fraction, and nothing else on the box has ever had any scaling set at all.

**T-065** (idle controller disconnect) and **T-028** (boot-to-shell) were not
covered by either pass and are still `[U]`.

### The earlier pass that day — the week's findings

The user sat down and tested the seven tickets that were waiting on them, then
handed over a list of issues from a week of real use. **Four tickets closed**,
one reopened, **ten new tickets raised** (T-052..T-060 in `TICKETS.md`, T-061 in
`docs/BACKLOG.md`).

**Closed** — moved to `docs/TICKETS-ARCHIVE.md` with the user's verdicts:

- **T-004** VPN monitor — "VPN monitor works". No systemd unit and no
  latency-based rotation, both accepted as-is rather than built.
- **T-021** hyprglass — **it survives a reboot.** The user confirmed they did not
  load it by hand, and it was checked independently on a box booted at 12:30
  that day. `system/load-hyprglass.sh` from `hyprland.start` does its job. This
  closes the last of Phase 5.
- **T-045** util actions — "UTIL reboot logout and poweroff all work great."
- **T-051** GeForce NOW / Mubi VPN-free — "geforce is looking good", launched
  from its own tile. ⚠ The user spoke only about GeForce NOW; **Mubi was not
  separately confirmed**.

**Still open from the old set**: T-028 (boot-to-shell — "isn't there yet"),
T-047, T-050 ("revisit"), T-029, T-030. **T-048 reopened** at `[~]` — the
bluetooth lists shipped but "selecting bluetooth devices is difficult and
feedback isn't good". The Network half drew no complaint.

**The ten tickets that pass raised** were T-052..T-060 plus T-061 in the
backlog. Six are already resolved — T-053 and T-056 were built and closed that
afternoon, T-052/T-057/T-058 were accepted in the evening pass above, and T-059
was superseded when T-064 deleted the pane it was about. **What is still live
from that queue is T-054, T-055 and T-060**, and their current state is in
`TICKETS.md`, not here.

### HDMI audio: there is no HDMI sink to select (2026-08-20)

The user asked why they cannot switch output to HDMI with a 3.5mm cable plugged
in. **The util menu is not at fault.** This box has one sound card,
`alsa_card.pci-0000_00_1f.3`, and its active profile is
`output:analog-stereo+input:analog-stereo`. A profile exposes one output at a
time, so while analog is active **PipeWire has no HDMI sink at all** — and the
Audio Output list enumerates sinks, so it structurally cannot show one.

The hardware is fine: `aplay -l` reports `card 0 device 3: HDMI 0 [SAMSUNG]`,
and `pactl list cards` reports `hdmi-output-0` as available with
`output:hdmi-stereo` profiles available. The switch is a **card profile**
change, not a sink change:

```bash
pactl set-card-profile alsa_card.pci-0000_00_1f.3 output:hdmi-stereo+input:analog-stereo
```

Full detail and the design question (should HDMI be the boot default?) in T-056.

### Where the code lives

**The working tree is clean and `master` is current** as of 2026-08-20. The
chain of ticket branches that had accumulated since Phase 5 was fast-forwarded
into `master` that evening (112 commits, no merge commit needed — every branch
was contained in the next). The one branch deliberately left outside is
`agy-dissolve-shelved`.

Work continues on `t-066-display-scale`.

### The transitions got faster, and the diagnosis was wrong twice — 2026-08-21 (T-069)

The user reported the Terminal and Util pages as slow. Util stopped being slow
on its own once T-066 halved the GPU's pixel load. Terminal needed a real change
and got two:

- **`window-manager.sh list` is jq, not python3** — 55ms to 15ms. Only 6ms of
  that 55 was `hyprctl clients -j`; the rest was interpreter startup. It backs
  the first terminal visit after a shell start, every app-window reveal, and
  every PC dock refresh.
- **`Theme.revealInTerminal` is 180ms** against the shared 280ms, and nothing
  else moved. A grid page is a row of small tiles landing in their own places; a
  terminal page is ONE full-screen cover opening over the panes, and the same
  curve reads as deliberate on the first and as a wait on the second.

⚠ **There is a hard ceiling on that number**, documented in `Theme.qml`:
`ContentGrid`'s backdrop only exists while `nav.transitioning` is true, so the
droplets must finish inside the 578ms transition or the cover vanishes mid-reveal
and the panes pop.

**The part worth remembering** is how the diagnosis went wrong, twice, before it
went right — once blaming a timer that never runs for terminal workspaces, once
proposing a cache that had been implemented all along. Both wrong turns came
from **trusting a comment instead of reading the code**, including one comment
claiming a fetch fires at the start of a transition when it fires 60ms after the
swap. The full arc is in `docs/TICKETS-ARCHIVE.md` under T-069.

### The TV runs 1080p now — 2026-08-20 (T-066)

`hyprland/config/monitors.lua` drives DP-1 at **1920x1080@60**, down from
1440p. This is not a performance change, though it is one: every app that is
**not** the shell was too small to read from the couch, because nothing on this
box has ever had a scale factor set and foreign apps therefore draw at 1:1
logical pixels. The shell alone looked right, since it derives from screen
height — that asymmetry is what identifies the cause.

Two things were learned doing it, both verified rather than assumed:

- **The shell really does rescale itself.** That was a claim in `monitors.lua`
  and had never been tested at a non-default mode. The bar's reserved strip
  moved 244px -> 173px in the same beat and held its physical size.
- **`hyprctl keyword monitor` does not work on this box** — *"keyword can't work
  with non-legacy parsers. Use eval."* The config is native Lua. Use
  `hyprctl eval 'hl.monitor({ ... })'`. Second time this project has been caught
  assuming Hyprlang syntax.

**T-066 and T-067 are both closed** (2026-08-21). The full shape of it:

- **1080p fixed the system apps and both Dolphins.** That was the majority.
- **Chrome and GeForce NOW needed a per-app factor on top** —
  `--force-device-scale-factor=1.5`. Chrome's lives in
  `system/chrome-flags.conf` (symlinked to `~/.config/`) because nothing in
  this repo launches Chrome: it comes off rofi's drun list via the system
  .desktop, which execs a wrapper that greps exactly that file. GeForce NOW's
  is on its `flatpak run` line; the client is CEF and forwards the switch.
- **The three TV kiosks needed theirs taken DOWN to 1.** YouTube, Mubi and
  Channel 4 had been carrying `=2` since the box drove the panel at 4K, and
  were laying out at 960x540 once it didn't.

⚠ **`--force-device-scale-factor` here is a function of the display mode, not a
preference.** Five places carry one: the four launchers above plus
`chrome-flags.conf`. **A mode change invalidates all five at once** — each says
so in place, and this is the trap the kiosks fell into for two mode changes
running.

### GeForce NOW and Mubi now launch VPN-free (T-051 — closed 2026-08-20)

Everything else on the box stays on VPN; these two get a per-launch exception
because a real IP-based split tunnel isn't possible for either of them —
GeForce NOW has no published fixed server ranges, Mubi's CDN ranges aren't
published either. `vpn/vpn-exception.sh` is the new coordination point,
sourced by both launch scripts, and `nord-monitor.sh` (which otherwise
reconnects any disconnect within ~30s by design) was given a guard so it
backs off during an active exception instead of fighting it.

Verified live from a terminal — real `nordvpn status`, a real kill-switch
toggle, a real exit-IP change under `curl`, and the monitor daemon actually
restarted so it's running the patched guard, not just the old code with a new
file on disk next to it.

Also added a visible glass-toast notice (`components/Notice.qml`, same
`GlassReveal` material as everywhere else) for the drop/restore transition,
since the existing status block lives in `ContentGrid` and is unmapped for
the entire time an app is actually running — it was never visible for the one
moment this ticket is about. Building it live found two real bugs, both
reproduced before AND after the fix, not just reasoned about: `vpn-exception.sh`'s
reference count wasn't liveness-checked, so a holder that dies without
reaching `end()` (crash, or a one-shot invocation with nothing left alive to
call it) permanently wedged VPN off; and `nord-monitor.sh`'s own
dropped-tunnel fallback reconnected the VPN but left the kill switch
disabled, because that path pre-dates anything ever legitimately turning it
off. Both fixed. Also: a QML signal added during Quickshell's live hot-reload
didn't wire up until a full `pkill -x quickshell; setsid quickshell &`
restart, despite the file watcher clearly re-scanning it — logged in T-051 so
it doesn't cost the next person the same afternoon of blind-timing retries.

**Verified from the tile on 2026-08-20** for GeForce NOW — the user's UAT
closed T-051. ⚠ **Mubi was not separately confirmed**; it shares the same
mechanism, but nobody has said it works.

**Phase 5 (visual polish) is fully closed.** T-022 through T-027 and T-021 are
all done or dropped and have moved to `docs/TICKETS-ARCHIVE.md`. Three of the
six turned out to be already satisfied by earlier work and had simply never been
marked, so the pass was mostly an audit; the real build was T-025.

**The liquid-glass dissolve is in and working**, per-element rather than as one
fullscreen pass: tiles, selector bubbles, util cards, the terminal panes and now
**app windows** all materialise on the shared `GlassReveal` curve. The selection
droplet is real liquid glass too, and it flows between the bar and the grid.

### App windows materialise now (T-025, 2026-08-16)

Opening an app used to be a hard CUT, and the cut was ours rather than the
compositor's: on `openwindow` the state went to `app_running` in the same tick
and `contentHidden` dropped `ContentGrid.visible` instantly, so the backdrop
vanished in one frame and nothing Hyprland was doing underneath was ever visible.

The fix reuses the terminal panes' mechanism instead of inventing one. That
mechanism is now `components/WindowReveal.qml` — a list of rects, a growing
rounded-rect hole punched in the grid's backdrop per rect, a khaki meniscus
riding each hole's edge. `TerminalWorkspace` is a caller of it rather than a
fork, and dropped from 238 lines to 135 in the process.

What is new for app windows is the phase and the seed:

- **`nav.revealingWindow`** sits between `launching` and `app_running` and holds
  the hard cut open. `shell.qml`'s `contentHidden` is false throughout it.
- **The droplet is seeded at the launched TILE's centre**, so the app grows out
  of the thing that was pressed. A window arriving from outside the shell has no
  seed tile and grows from its own centre.
- **The rect comes from `hyprctl clients`** via `window-manager.sh list`, once,
  off the critical path — never from `Hyprland.toplevels[].lastIpcObject`, which
  is not refreshed when the compositor resizes a window.
- **Fullscreen windows get rounding 0.** Hyprland does not round a fullscreen
  window, and a hole rounded when the window is not leaves backdrop slivers in
  the corners at rest.
- **Close contracts, concurrently with the close, never gating it.**
  `returnToBar` is the user's escape hatch; making it wait on an animation is how
  you build a shell that traps someone in an app.

⚠ **`syncWorkspace` now ignores compositor events while `revealingWindow` is set,
not just while `launching` is.** This was a real defect caught on hardware, not
caution: the handover clears `launching` and sets `revealingWindow` in the SAME
tick, so the existing ignore-window closed exactly when the reveal opened, and a
workspace event landing mid-reveal moved `displayedWorkspace` — the droplet then
cut its hole in the wrong page's backdrop.

### Workspace 5's layout is asserted now, not predicted (2026-08-16)

> **HISTORY — ws5 was removed on 2026-08-20 (T-064).** Kept because it is
> the only written record of what `dwindle.split_width_multiplier` does
> and does not control on this box, which will matter again if a multi-pane
> workspace ever comes back. It is not live guidance.

ws5 kept coming out wrong — Claude in a top-left QUARTER, the decorative
blinking eye given the whole full-height right column, the exact opposite of
`terminal-layout.sh`'s own header. It had been "fixed" three times without
sticking, each attempt retuning `dwindle.split_width_multiplier`
(0.85 -> 1.0 -> 1.1).

**That lever does not control this split.** Rebuilding ws5 at 1.1 and again at
0.75 produced the identical wrong result — three columns of 1246 / 604 / 616 —
and no aspect-ratio model explains both. `preserve_split = true` is the likely
reason: the right half inherits its parent's orientation whatever the
multiplier says. `misc.lua` is therefore left alone at 1.1, and its comment
still describes the split rule in a way that does not match observed behaviour;
**do not trust that comment, and do not retune the multiplier for this.**

Two real causes, both fixed in `system/terminal-layout.sh`:

- **The focus that orders the splits was fire-and-forget** — dispatched with
  its output discarded, failure swallowed by `|| true`, and a blind `sleep 0.1`.
  dwindle splits the FOCUSED window's node, so when that had not landed the
  third pane split whatever was still focused. `focus_and_confirm` polls until
  the compositor agrees and warns when it never does.
- **The shape is now asserted.** If the two right panes land on the same row,
  the script focuses one and dispatches `hl.dsp.layout('togglesplit')`.

⚠ **Focus has to be REAL for that toggle to hit the right node.** `hyprctl
activewindow` reports the last-focused *window* even while Quickshell holds the
exclusive grab in selector state, so it will report success against a window on
a different workspace — which is how the first attempts silently toggled the
split of the dev terminal on ws7. This is the same trap
[[nuc-verify-remote-input]] records for grab probing.

The post-build check tests the SHAPE, not just the count: three terminals in
the wrong places used to pass cleanly. The AI pane must be both the tallest and
the leftmost.

Verified end to end — a rebuild logs "Right pane came out side-by-side —
flipping it to stacked" then "Layout OK", and `hyprctl clients` reports AI
[21,280] 1246x1139, eye [1293,280] 1246x557, shell [1293,863] 1246x556.

### Two UI additions the user rejected on sight (2026-08-16)

Both were built, both worked, both were removed the minute they were seen.
Recorded so they are not helpfully re-added:

- **A VPN dot on the selector bar** (T-024) — "remove the dot from the bar I
  don't like it". The bottom-right status block is the only VPN readout.
- **A Power / Reboot / Reload action row on the util page** (T-046) — "these
  buttons aren't cool i don't like them". The Power *category* stays.

Both were additions to a surface that was already finished. Worth weighing
before proposing a third.

### hyprglass kept disappearing — solved, and T-021 is closed

**Resolved 2026-08-20: it survives a reboot now.** Kept here because the cause
is worth not re-deriving, and because the recovery command is useful.

`hyprctl plugin list` said **"no plugins loaded"** on 2026-08-16, hours after
this file and T-021 both recorded hyprglass as live. It is not an install
problem: hyprpm's state.toml still said `enabled = true`. **Nothing loads hyprpm
plugins at compositor start** — the plugin was only ever in the running
compositor because someone ran `hyprpm reload` by hand in that session.

`system/load-hyprglass.sh` now runs from `hyprland.start`. It uses
`hyprctl plugin load` on the .so hyprpm already built — **not `hyprpm`**, which
shells out to sudo and must never run from an agent session — then `hyprctl
reload`, because `hyprglass.lua` returns at its nil-guard when the plugin is
absent and would otherwise leave hyprglass on its stock `clear` preset.

The load path is verified (loaded live from an agent session, no sudo, preset
applied, `configerrors` clean). **Persistence across a real reboot is now
verified too** — checked 2026-08-20 on a box booted at 12:30 with the user
confirming they had not loaded it by hand.

### The VPN meter was stuck at one bar (2026-08-16)

`vpn/nord-monitor.sh` was reporting **300-330ms** latency while 30 consecutive
manual pings over the same tunnel in the same minute measured **30.7-40.9ms**.
The meter's bottom band is ">=150ms = 1 bar", so it sat pinned at one bar
permanently.

**The old pipeline could not be reproduced.** The identical code — same script,
same daemon environment, same PATH, same locale — returned a correct 31 every
time it was run outside the daemon. Locale, cold packets, `nordvpn status`
interference, a second writer and a stale script were each checked and ruled
out. Rather than keep guessing at a number that could not be reproduced, every
fragile part of the measurement was removed: `LC_ALL=C` (this box runs
`LC_NUMERIC=de_DE.UTF-8`, where the decimal separator is a comma), three packets
instead of one, the average read from ping's own `rtt min/avg/max` summary
instead of a scraped `time=` field, and integer truncation by cutting the string
at the dot so no locale-sensitive float conversion is left anywhere. Out-of-range
readings are published as 0 ("unknown") rather than as a number.

**After the fix the daemon reports 31-33ms and the meter shows four bars.**

Two UI bugs went with it, both visible in a capture:

- The bars were bottom-aligned with `anchors.bottom` **inside a `Row`**, which
  positioners do not support. They are positioned arithmetically now, so the
  meter reads as a rising staircase.
- **A single lit bar was rendered GREEN** — the colour rule lit "the topmost lit
  bar", which on a bad link is the only bar. Colour follows QUALITY now: green
  only at full strength, amber at one bar. Unknown latency reads as two bone
  bars rather than four, because four was the meter asserting a perfect
  connection out of no data at all.

**The user rejected a VPN dot on the selector bar** ("remove the dot from the bar
I don't like it"). Do not rebuild it — the bottom-right block is the only VPN
readout.

### The bar, as of 2026-08-15 evening (all the user's calls)

- **Only the selected icon has a bubble**, and that bubble is the mercury
  droplet itself. The per-icon glass spheres are gone — see `docs/GLASS.md`.
- **No focus ring.** A hard khaki circle around the selected icon is a second
  selection marker competing with the droplet. What is left is a soft
  khaki/green pool with no edge, which also covers the ~250ms the droplet is in
  flight and marks the workspace once focus has dropped into the grid.
- Icons are brighter (they carry the bar's legibility now that the bubbles are
  gone), the dimmed pill is taller (`barHeightDimmed` 200 → 240), and the grid's
  app bubbles are larger (`gridBlobFraction` 0.68 → 0.86).

Quickshell measures **20.5%** of a core sitting on a grid page — slightly
*below* the old baseline, because seven per-icon ShaderEffects came out of the
bar and one mercury went in.

### Switching snappiness (2026-08-15, user reported lag on 4/5/6/7)

Three separate causes, all fixed:

- **Two shell-outs per arrow press.** `window-manager.sh list <ws>` and
  `list minimized` were fired on every workspace change — measured 54ms each
  (bash → python3 → two hyprctl calls) landing mid-transition on a two-core
  box. `openApps` / `minimizedApps` / `activeWorkspaceWindowCount` are now
  bindings over `Hyprland.toplevels`, and focus comes from the
  `activewindowv2` event. **Measured after: 10 workspace switches spawn three
  processes in total, where they used to spawn thirty.**
  This also fixes the PC dock listing ws5's terminals on arrival — that was the
  async list arriving 54ms after the page had already swapped.
- **The dock's layer surface was mapped and unmapped on every entry to and exit
  from the PC workspace.** It is permanently mapped and click-through now, like
  the bar and the grid.
- **`pkill -x rofi` ran on every switch.** Guarded — rofi can only be up on the
  PC workspace.

### The terminal panes

- They no longer flash to the top of the screen on a switch. The bar's
  exclusive zone re-tiles every window on the workspace when it changes, so it
  is now reserved EARLY (keyed to the selected workspace) and released LATE
  (keyed to the displayed one). Both edges verified by polling
  `hyprctl clients` across a switch: there is no frame where a visible pane is
  at the wrong height.
- Their top edge now lands on the same line as the util page's cards
  (`Theme.contentTopPx()`). The focused pill no longer overlaps them.

### What changed, and what it fixed

- **The grid layer surface no longer respects the bar's exclusive zone**
  (`exclusionMode: ExclusionMode.Ignore` on `gridWindow`). It was being pushed
  to `0 179 2560 1261` on the terminal workspaces, which caused two separate
  visible faults: its backdrop composed for a 179px-shorter screen and so drew
  a misaligned, differently-scaled duplicate of the animated background over
  the real one during a page change (the "top bar distortion" — a tear right
  under the bar), and every coordinate inside `ContentGrid` was 179px out.
  **Do not add an `exclusiveZone` back to that window** — writing that property
  switches the mode back to Normal and the offset returns.
- **The terminal pane animation now reveals instead of overdrawing.**
  The old one expanded a gradient box on top of panes that were already fully
  drawn, 171px away from where they actually were. The panes are real Hyprland
  windows on a lower layer, so they are *uncovered* instead: `ContentGrid`'s
  backdrop covers the screen during the transition and `TerminalWorkspace`
  punches an expanding droplet-shaped hole per pane in it, with a liquid rim on
  the hole's edge. Symmetric — the droplets close over the panes on the way out.
- **Pane geometry comes from `hyprctl clients`** via `window-manager.sh list`
  (now emits `x/y/w/h`), cached per workspace in `nav.paneRectCache`.
  Quickshell's `Hyprland.toplevels[].lastIpcObject` is **not** usable for this:
  it is not refreshed when the compositor resizes a window, and reported the
  pre-bar geometry.
- **The util page had no glass at all.** `ContentGrid` passed
  `backdropSource: backdropSource`, a self-binding that stayed null, and every
  `LiquidGlass` there is gated on it being non-null. Fixed, and the page was
  reskinned into the app-bubble language: glass pills, mercury selection, the
  droplet materialise, blob markers.
- **All four `.qsb` shader binaries were rebuilt.** The committed ones fail to
  link on a cold start; the shell had been running since before they landed, so
  nothing showed it until a restart turned the whole background black. See
  `CLAUDE.md`.

Nothing else is in flight from the visual pass.

### Phase 6, the Util menu (2026-08-16, status corrected 2026-08-20)

**Where this stands now**: T-045 is **closed** (the user tested reboot/logout/
poweroff on 2026-08-20), T-046 was **rejected on sight** and is not coming back,
T-047 is still `[U]` and T-048 has been **reopened** for the bluetooth half. New
util work from the same UAT pass: T-056 (HDMI output) and T-057 (the bluetooth
popup). The scoping notes below are still accurate history.

The user's call: the util menu "doesn't really work that well, isn't really
hooked up that well, and the activate isn't that good", plus a request for
**Power / Reboot / Reload Quickshell** buttons along the top of it. Scoped into
**T-045** (things that are actually broken), **T-046** (the top action row) and
**T-047** (activation model and feedback), in that order. (T-025, which used to
be queued after these, is done — see "Right now".)

**hyprglass went live on 2026-08-16** — the user ran `hyprpm add`/`enable`
themselves and `hyprctl plugin list` now reports it (v1.0.0). `hyprglass.lua`
needed no change; it started applying the moment the plugin loaded. The
terminal panes visibly improved. T-047's visual pass was deliberately held
until this landed, at the user's call.

**The launch flash is fixed.** Pressing Enter on a tile used to show the
TERMINAL page for a beat before the app appeared. It was a real compositor
switch, not a modelling error — proven by polling `hyprctl activeworkspace`
next to `nav dump` across a launch. `launching` drops the bar's keyboard grab
before the app starts (the Kodi black-screen fix — do not touch it), Hyprland
must then hand focus to some real window, the only ones alive are the
terminals, so it follows them to workspace 5 until the app maps.
`syncWorkspace()` now ignores workspace events while `launching` is set, so the
page stops following that wander; the compositor still blips, invisibly, behind
the grid backdrop that a launch keeps up on purpose. Only reproduces when a
window exists on another workspace, which is why it looked intermittent.
Verified on a Chromium kiosk launch, which also came up at the full 2560x1440
fullscreen=2 — the grab handover is still healthy.

Two findings from that scoping worth not re-deriving:

- **Every `settings.sh get` is correct.** All eight sections were exercised from
  a terminal on 2026-08-16 and return live, sane JSON. The util menu's problems
  are in the *writes* and in the QML, not in the backend reads.
- **`hyprctl keyword` does not work on this build.** It answers "keyword can't
  work with non-legacy parsers. Use eval." and exits 0, so every write in the
  util menu's System section and all of Display had never applied anything. The
  working form is `hyprctl eval 'hl.config({ decoration = { rounding = 24 } })'`
  — nested options nest as tables. Fixed in `settings.sh`, each one checked
  against `hyprctl getoption`.
- **A bad `hyprctl dispatch` errors loudly**, it does not silently return ok —
  `CLAUDE.md` rule 7 said the opposite and has been corrected. The string form
  is evaluated as Lua: `dispatch workspace 5` is a syntax error and
  `dispatch exit` is `hl.dispatch(nil)`. What *is* silent is an unknown window
  rule key. Don't conflate them.

---

## Build status

**Working and hardware-verified**: repo skeleton, Hyprland base config
(live-symlinked, `configerrors` clean), the 3-pane terminal workspace layout, the
Quickshell layer-shell surface, nav state machine, selector bar, content grid,
app launching and return, the PC/taskbar workspace, the Util workspace's volume
and VPN widgets, and the monitor-hotplug watchdog.

**Real but incomplete** — tracked as `[~]` in `TICKETS.md`: the CachyOS install
script (written, never run end-to-end), the NordVPN *script* (though the actual
VPN is live and configured — see `docs/SYSTEM.md`), the VPN monitor (no
latency-based rotation, no systemd unit), window rules (class regexes derived
from docs, not captured from live `hyprctl clients`), and the Media/DJ/Gaming
workspace content.

**Not started**: T-028 onward (Phase 6 system hardening). Phase 5 visual polish
is closed — see "Right now" above and `docs/TICKETS-ARCHIVE.md`.

### Architecture deviations — intentional, don't "fix" them

- `SelectorBar` and `ContentGrid` are **embedded regions inside `shell.qml`'s
  single `PanelWindow`**, not separate `PanelWindow`s as the original spec text
  said. Separate windows would each want their own keyboard grab.
- `ContentGrid.qml` is **config-driven from `config.json`'s `workspaces[].tiles`**.
  The per-workspace files (`MediaWorkspace.qml`, `DJWorkspace.qml`,
  `GamingWorkspace.qml`, and friends) are 5-line dead stubs that nothing imports.
  Don't add logic to them — that would create two competing implementations.
  Delete them or leave them, but don't wire them up.

### Known open threads

- ~~**Workspace 7 ("dev") is temporary scaffolding**~~ — **resolved 2026-08-20
  (T-064).** The scaffolding became the product: ws7 was renumbered to 6 and
  took over as the one Terminal workspace. There is no scratch workspace now.
- **The DJ workspace's third tile was never decided.** RekordBox has no Linux
  build. Options are Mixxx's own library management, a dedicated library tool, or
  RekordBox under Wine/Bottles. Flag it, don't invent an answer.
- **`asciiquarium` is not installed** — needs a hand-off, see `docs/SYSTEM.md`.
- **hyprpm can't be driven by an agent** (it shells out to sudo), which gates
  every plugin INSTALL. It does **not** gate loading an already-built plugin:
  `hyprctl plugin load /var/cache/hyprpm/$USER/<Plugin>/<name>.so` needs no
  privilege and was used from an agent session on 2026-08-16 to put hyprglass
  back. So "add a new plugin" still needs the user; "the plugin vanished after
  a restart" does not. See `system/load-hyprglass.sh`.
- **Caer font not purchased**; `inspo/reference/` never populated.

### Ticket-number hazard

Ticket numbers have been **reused for different things** across informal
renumbering passes. An old doc's "T-014 audio sink switcher" is T-016's
acceptance criteria in the current file; a memory note's "T-018 blinking eye" is
a completely different ticket from the current T-018. **Always resolve a T-0XX
against the current `TICKETS.md` *title*, never trust a bare number from an older
doc or from memory.**

---

## UX issues

Bugs that were built and behaved wrongly from the couch. **None currently open.**

<details>
<summary><strong>UX-001 — Home didn't close the app, it just drew over it</strong> (fixed)</summary>

`returnToBar()` ran `pkill -9 -f kodi`, so Chromium kiosks survived. It was also
a blunt pattern match (`-f kodi` matches the launcher script's own path) and `-9`
denied Kodi any chance to save state.

**Fix**: `closeAppsOnActiveWorkspace()` closes every window on the active
workspace by pid from `hyprctl clients`, using **SIGTERM** so Kodi saves state and
Chromium doesn't show a crash-recovery prompt next launch.

**Deliberately excluded**: the terminal workspaces (they hold the user's
terminals and possibly a live Claude session — Home there means "show me the
bar", not "destroy my work") and ws6/PC (its taskbar exists to switch between
apps that stay open).

**Verified**: Chromium kiosk on ws1, pressed Home, zero windows left.
</details>

<details>
<summary><strong>UX-002 — Picking an app opened the previous app instead</strong> (fixed)</summary>

`launchFocusedTile()` checked `countWindowsOnActiveWorkspace() > 0` and, if
anything was already open, just focused the workspace instead of launching.
Combined with UX-001 (apps never closed) the previous app was always still there,
so selecting a tile reliably showed the *last* app rather than the chosen one.

**Fix**: selecting a tile is an explicit instruction to open THAT app. A
non-empty workspace gets closed (SIGTERM) and the chosen app launches once it has
exited, behind the existing "Opening…" overlay.

**Verified**: launched YouTube, pressed Home, selected Kodi → got Kodi at
`fullscreen=2`, not YouTube.
</details>

<details>
<summary><strong>UX-003 — BBC iPlayer 403s on some NordVPN servers</strong> (external, self-healing now)</summary>

Not a shell or Kodi bug. BBC's mediaselector replies 403 with
`{"result":"geolocation"}`. The VPN was genuinely UK at the time — BBC blocks
known commercial VPN/datacentre ranges regardless of nominal country, so a UK IP
is not sufficient; that *particular server* was blacklisted.

**Confirmed per-server, not per-provider** — same request, same moment: uk2012
403'd while uk1911, uk1999 and uk2039 all returned media. All four mediasets
failed on the bad server, so it wasn't a deprecated endpoint either.

**Fixed**: `vpn/nord-monitor.sh` probes the endpoint every 5 minutes and rotates
the exit automatically on a `geolocation` result. Two deliberate safety rails —
**never rotates while Kodi is playing** (rotation tears down every connection and
would kill playback; a BBC-blocked exit still serves debrid content fine), and
**backs off 30 minutes after 3 failed rotations**. `bbc` state is published in
`/tmp/vpn-status.json`.

Quick diagnostic, no Kodi needed:
```bash
curl -s "https://open.live.bbc.co.uk/mediaselector/6/select/version/2.0/mediaset/pc/vpid/bbc_one_hd/format/json/cors/1" | head -c 200
```
`"result":"geolocation"` = blocked exit. Anything else = fine.

Note BBC's blocking is dynamic (uk2012 was blocked at 18:09 and serving by
18:20), so verification used a local endpoint returning a fixed `geolocation`
response rather than waiting for a real block.
</details>

<details>
<summary><strong>UX-004 — The dock's minimize button ate windows</strong> (fixed)</summary>

A live `agy` session vanished with no way back — found on `special:minimized`,
still running. Two separate real bugs:

1. **`special:*` workspaces are a one-way trip on this build.** `focus` silently
   refuses (dispatcher still returns `ok`), `toggle_special` ignores table args
   and takes a positional name — and even with the workspace shown, focus still
   won't go to a window on it. `change_id` refuses: "cannot change id of
   workspace with a managed id".
2. **Focus and move as two separate dispatches moves the WRONG window.** This bit
   for real during the fix — a focus-then-move pair moved the *visible terminal*
   to another workspace.

**Fix**: minimized windows park on **workspace 99** — normal and still
addressable. Every targeted move is a **single Lua expression** that focuses,
re-reads `hl.get_active_window()`, and refuses to move unless it got the window
it asked for. The dock also grew a minimized tray — minimize without a way back
should never have shipped.

**Verified on hardware**: round-tripped a throwaway window ws7 → shelf → ws7 with
the view staying on ws7. The stranded `agy` session was recovered alive.
</details>

<details>
<summary><strong>UX-005 — The dock listed the previous workspace's windows</strong> (fixed)</summary>

`syncWorkspace()` "recounted" via a function that just returned `openApps.length`
— re-reading the same stale list it was meant to refresh. Nothing re-ran the
window query on a workspace change, because a switch fires no open/close event.

**Fix**: `syncWorkspace()` now calls `refreshOpenApps()`.
</details>

---

## Resolved investigations — recorded so they aren't repeated

**The black screen was Quickshell, not Kodi.** Quickshell survived an HDMI cable
move as a live process with no layer surfaces: `monitorremoved>>FALLBACK`,
`There are no outputs - creating placeholder screen`. It never re-binds to the
real output when the monitor returns — the process keeps handling IPC events and
looks perfectly healthy to `pgrep`, but never maps a bar or grid again. Fixed by
`system/quickshell-watchdog.sh` (T-043).

Two lessons: **`pgrep` is not a health check** — check
`hyprctl layers | grep nuc-tv-shell-bar`. And the direct-scanout theory was
**wrong**; `grim` was accurate the whole time, the screen really was black. Don't
spend time on `no_direct_scanout`.

**The 4K@30 problem was a cable in the wrong TV port**, not a colour-depth
toggle. Full write-up in `docs/SYSTEM.md`.

**Audio visualizer: removed entirely, do not re-litigate.** `SoundwavePlayer.qml`,
`system/audio-visualizer*`, `waveform.json`, `system/audio-monitor.py` all gone.
The last leaked one polling process per shell reload — ten were live at ~3.5% of a
core each with load average 5–6 on a 2-core box.

Qt media gotchas found along the way: **`MediaPlayer.position` is read-only in
Qt6**, use `setPosition()`. **`duration` arrives progressively** — seeking off
`onDurationChanged` picks an offset inside a zero-length window (always 0) while
logging a plausible-looking value. Seek off `mediaStatus` instead.

**The minimize/restore feature on the ws6 taskbar was tried and reverted once**
before UX-004 reintroduced it properly with a tray. It works now.

---

## Related repos

| Path | What | Status |
|---|---|---|
| `~/nuc-tv-shell` | **The live implementation.** This is what you edit. | Active |
| `~/Projects/kodisetup` | Reference assets only — `inspo/`, `openclaw/`, PREFLIGHT, research, style-decisions. Its duplicate `CLAUDE.md`/`TICKETS.md` were deleted 2026-08-15; they had drifted before. | Read-only |
| `~/Projects/tellybox` | The OLD Mint/XFCE/X11 system — Chrome kiosk hub, `server.py` on port 7788, NordVPN automation. | Archival |
| `~/nuc-tv-shell-cube` | An early fork. Not live. | Dormant |

**Still worth mining from `tellybox`**: its Kodi userdata + skinshortcuts
backup/restore pipeline (handles the Arctic Horizon 2 skin-shortcuts-cache-hash
wipe on restore) — nothing equivalent exists here, and the AH2 setup was fiddly
to get working. Already ported: `extensions/force-h264`, 16+ SVG icons, the
kiosk launcher scripts.

**Superseded, don't resurrect**: the whole Chrome-kiosk `dashboard/` web hub,
`rii_volume_daemon.py` (native Hyprland `wpctl` binds replaced it), and
`set_tv_display.sh` (xrandr — `monitors.lua` handles this natively).
