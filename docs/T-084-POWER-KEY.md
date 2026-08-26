# T-084 — the power key opens a menu

**Handover context, written 2026-08-25.** It was written while the work was
still untested, and then the user tested it — so the "not verified" list below
is now much shorter than it was. Kept because the failure mode involves the
keyboard grab, and everything needed to test it, recover from it, or rip it out
is here.

Branch: `t-084-power-key-menu`. **Not committed** — the tree also carries
unrelated pre-existing dirt (`quickshell/config.json`,
`system/testing/t028-boot-log.txt`, two new icons under `quickshell/icons/`)
that was there before this ticket started.

---

## What it does

Pressing the power key on the Rii used to suspend the box on a single press.
Now:

- **One press** opens a centred glass card over whatever is on screen, offering
  **SLEEP**, **REBOOT** and **POWER OFF** — Left/Right to choose, Enter to take,
  Escape to dismiss. SLEEP is focused when the card opens.
- **Two presses inside 3 seconds** sleep the box outright, no menu and no
  confirmation.

The split is the user's call, revised 2026-08-25 after a first pass in which the
double-tap was `poweroff` and the menu held only SLEEP and REBOOT. The everyday
action gets the fast gesture, and because the menu carries all three anyway, a
mistimed second press now costs a keystroke instead of shutting the TV down.
Nothing is unreachable and nothing destructive is on a gesture.

`icons/power-glyph.svg` was in the tree unused through that first pass. It is
the POWER OFF option's glyph now.

## The chain, and where each link lives

Five things have to hold. They were built in this order and each one is
independently checkable.

| # | Link | File | How to check it |
|---|---|---|---|
| 1 | The key is `KEY_SLEEP`, not `KEY_POWER` | (hardware) | `journalctl -b \| grep -i "key pressed"` → `Suspend key pressed short.` |
| 2 | logind stops acting on it | `system/power-key-inhibit.sh` | `systemd-inhibit --list \| grep "nuc-tv-shell power key"` |
| 3 | Hyprland catches it | `hyprland/config/binds.lua` | `hyprctl binds \| grep -A 3 XF86Sleep` |
| 4 | Quickshell receives it | `quickshell/shell.qml` (GlobalShortcut) | `hyprctl globalshortcuts` → `quickshell:powermenu` |
| 5 | The menu paints | `quickshell/components/PowerMenu.qml` on surface `nuc-tv-shell-power` | `hyprctl layers \| grep nuc-tv-shell-power` |

**Link 2 is the one that is easy to forget.** logind opens the sleep button
device itself and acts on it *regardless of what the compositor binds*, so
without the inhibitor running the box suspends and links 3–5 never get their
moment. It is started from `hyprland/config/autostart.lua` on `hyprland.start`,
and it holds a `--mode=block` inhibitor on `handle-suspend-key` only.

**No part of this needs root.** The obvious fix — `HandleSuspendKey=ignore` in
`/etc/systemd/logind.conf.d/` — does, and hard rule 1 forbids it. polkit grants
`org.freedesktop.login1.inhibit-handle-suspend-key` to an active local session,
which was probed on-hardware (exit 0) before the script was written. The
inhibitor is also better behaved than the config edit: it dies with the session,
so if the shell is not running the power key reverts to an ordinary suspend key
rather than going dead.

## What was verified, and what was not

**Verified on the live box**, by external state rather than by logging
(hard rule 3):

- `journalctl` names the key: `Suspend key pressed short.` — it is `KEY_SLEEP`.
- `systemd-inhibit --list` shows the block inhibitor held (`handle-suspend-key`).
- `hyprctl binds` lists `XF86Sleep` as a `bindl` with a `__lua` dispatcher.
- `hyprctl globalshortcuts` lists `quickshell:powermenu`.
- `hyprctl layers` shows `nuc-tv-shell-power` at `0 0 1920 1080`.
- The shell hot-reloaded clean: both new icons resolved in the qslog, no QML
  errors after `Configuration Loaded`, all 7 `nuc-tv-shell-*` surfaces mapped.
- `system/testing/test-hyprland-config.sh` → ALL PASS; `hyprctl configerrors`
  empty.
- `qmllint` reports no syntax errors in the three changed QML files.

**Verified on the physical key**, by the user, 19:25 on 2026-08-25. The qslog
walked the entire chain twice:

```
[GlobalShortcut] powermenu triggered!
POWER-MENU: opened over state=app_running
POWER-MENU: closed, back to state=selector
[GlobalShortcut] powermenu triggered!
POWER-MENU: opened over state=app_running
POWER-MENU: closed, back to state=app_running
```

That is the real key, over a running app, twice, closing cleanly both times —
so the bind, the global shortcut, the grab handoff and Escape all work, and the
grab is handed back to the state it interrupted rather than to a fixed one. The
user's verdict on the card itself: **"it looks good"**.

⚠ **The user's first test appeared to fail and did not.** They pressed the key
at 19:22:53 and the box slept; the inhibitor did not start until 19:23:28, 35
seconds later. The journal is unambiguous about the difference:

```
19:22:53  Suspend key pressed short.   <- and then: Suspending...
19:25:19  Suspend key pressed short.   <- and then: nothing
19:25:26  Suspend key pressed short.   <- and then: nothing
```

If this ever looks broken again, check that first: `systemd-inhibit --list`
before believing anything else.

**Still NOT verified:**

- **No power action has ever been fired from here** — not sleep, not reboot,
  not poweroff, and not the double-tap. Everything below this line is reasoned,
  not observed.
- **Sleep is the interesting one**, because it is the only action the box comes
  back from. BOTH routes into it — `powerMenuActivate()` and the double-tap in
  `openPowerMenu()` — call `closePowerMenu()` *before* suspending, so the shell
  is not holding the keyboard grab on resume. If the TV ever comes back from
  sleep frozen with the card up, those are the two lines that failed.
- The **3s double-tap window** and its wall-clock comparison are untested.
- `systemctl reboot` / `poweroff` from this call site. They are the same
  commands `system/settings.sh do_power` uses, and the user's UAT closed T-045
  with "UTIL reboot logout and poweroff all work great", so the mechanism is
  proven — just not from here.

## How to test it, in the safe order

Do these in order and stop at the first one that fails — each isolates one link.

1. **Confirm the inhibitor is up.** If it is not, start it:
   `setsid nohup ~/nuc-tv-shell/system/power-key-inhibit.sh &`
2. **Press the power key once.** Expect: the card appears, SLEEP focused.
   Expect *not*: the box suspends (link 2 is down) or nothing at all happens
   (link 3, 4 or 5 — walk the table above).
3. **Press Escape.** Expect the card to go and the shell to behave exactly as
   before. **This is the important one** — see the risk below.
4. **Press the power key again** to reopen, then Right twice, and check the
   khaki fill slides to REBOOT and then to POWER OFF, with each label
   brightening as it arrives. Right a third time must do nothing — that is
   `powerMenuCount` clamping, and it is the check that the count matches the
   number of options actually drawn.
5. Only then take an action for real.

To drive it without the physical key — this goes through libinput exactly like
the Rii does, unlike `nav key` IPC:

```bash
# vinput.py does not know KEY_SLEEP yet; it lists what it knows with `keys`.
./system/testing/vinput.py keys
```

Adding `sleep` to its key table is a small job and is the honest way to test
link 1→5 without touching the hardware.

## The risk, and the way out

**The failure mode worth knowing about**: the menu takes the keyboard grab
(`taskbarWindow` re-asserts `WlrKeyboardFocus.Exclusive` while
`nav.powerMenuOpen` is set, because in `app_running` it has deliberately
dropped it and there would otherwise be nobody to catch Escape). If the menu
opens and Escape does *not* close it, the grab is held and the TV looks frozen.

**The way out is `Super+Shift+Escape`** (`quickshell:release`), and it was made
to work here on purpose: `releaseKeyboard()` clears `powerMenuOpen` before
setting `keyboardReleased`. Without that line the power menu's override — which
sits *above* `keyboardReleased` in shell.qml's binding — would have outranked
the one documented escape hatch in CLAUDE.md hard rule 4. **If you ever
reorder that binding, re-check this.**

Second way out, from any terminal:

```bash
ID=$(quickshell list --all | grep -m1 Instance | sed 's/Instance //;s/://')
quickshell ipc -i "$ID" call nav key escape
```

Third: `pkill -x quickshell; setsid quickshell &` — throws the shell away to
solve a focus problem, so it is the last resort, not the first.

## Design decisions that are not obvious

- **`powerMenuOpen` is a flag beside `state`, not a fourth `state` value.**
  `state` decides which surface holds the grab, whether the grid is mapped and
  what Down means. The menu changes none of that and must return to the state
  it interrupted. Making it a state would silently falsify every
  `state === "app_running"` test in `NavigationController.qml`, and there are
  many.
- **The menu's own surface never takes the grab.** It is `keyboardFocus: None`
  and painted-only; keys arrive through `taskbarWindow`'s existing grab and
  `NavKeyCatcher`. Exactly one surface holds the grab, ever — T-053 established
  that two surfaces trading it silently drops every key.
- **hyprglass, not `LiquidGlass`.** This surface is mapped in `app_running` —
  that is most of what it is for. `GLASS.md`'s rule for that case is absolute:
  a surface that stays mapped in `app_running` goes in `hyprglass.lua`, because
  `LiquidGlass` samples the shell's own copy of the *wallpaper* and reads as a
  dark slab over a running app. Registered as `nuc-tv-shell-power` with
  `mask_threshold = 0.02`.
- **There is no dimming scrim behind the card, and that is deliberate.** A
  scrim dark enough to see puts every pixel of a fullscreen surface above
  hyprglass's alpha cutoff, so the compositor would glass the whole screen — a
  full-screen blur pass on an Iris Plus 640, which `GLASS.md` names as the most
  expensive lever in the shell. Raising the cutoff above the scrim instead
  would slice the card's own soft top edge off, which is the bug `GLASS.md`
  records against the selector pill at `mask_threshold 0.12`. If the user asks
  for a dimmed background, that is the tradeoff to put to them, not a two-line
  change.
- **No `WlrLayershell.exclusiveZone` on `powerMenuWindow`.** It was written
  with one at first and `hyprctl layers` reported the surface at
  `0 173 1920 907`, pushed down by the bar's exclusive zone. `STATE.md` already
  records why against `gridWindow`: writing `exclusiveZone` at all switches the
  mode back to Normal and defeats `exclusionMode: ExclusionMode.Ignore`. The
  two are alternatives, not partners. Removing it fixed the geometry on a hot
  reload, no restart needed.
- **`PowerMenu.centreY` compensates for that offset dynamically** rather than
  assuming the surface is full-height. It is zero when the surface is
  full-height (which it now is) and self-corrects if anything ever shortens it
  again. Harmless to keep, and it means a bad exclusion can never put the card
  86px low without anyone noticing.
- **The double-tap is wall-clock, not a Timer.** A Timer would have to be
  cancelled on every other path out of the menu, and getting that wrong leaves a
  live poweroff armed. `lastPowerKeyMs` is compared against `Date.now()` on each
  trigger instead, so there is no armed state to leak.
- **Sleep closes the menu before suspending; reboot does not.** The box returns
  from sleep, so the shell must not still be holding the grab when it does. It
  does not return from a reboot, and closing the card first would flash the
  desktop back for the moment before it goes, which reads as "nothing happened".
- **`systemctl suspend` is not affected by the inhibitor.**
  `power-key-inhibit.sh` blocks logind's handle-suspend-**key** handler only —
  the button. An explicit `systemctl suspend` still suspends, which is exactly
  why the menu's Sleep option works at all.
- **No confirm step.** T-046 — a Power/Reboot/Reload button row on the util
  page — was rejected on sight ("these buttons aren't cool i don't like them"),
  and the archived notes on it record a two-press arm/confirm gate that could
  never be satisfied. An explicit key press, an explicit selection and Enter is
  already three deliberate acts. If the user wants a confirm, add it as its own
  ticket rather than reviving that gate.

## Files touched

```
quickshell/components/PowerMenu.qml           new
quickshell/icons/sleep-glyph.svg              new   white 48x48 line glyph (moon)
quickshell/icons/power-glyph.svg              new   white 48x48 line glyph (unused since the swap)
quickshell/icons/reboot-glyph.svg             new   white 48x48 line glyph
quickshell/shell.qml                          GlobalShortcut, grab override, surface
quickshell/components/NavigationController.qml  powerMenuOpen/Index, key routing, action
hyprland/config/binds.lua                     XF86Sleep -> quickshell:powermenu
hyprland/config/hyprglass.lua                 nuc-tv-shell-power layer
hyprland/config/autostart.lua                 starts the inhibitor
system/power-key-inhibit.sh                   new
```

The existing `icons/power.svg` and `icons/reboot.svg` were left alone — they are
*tile* icons, with a coloured background plate and a baked-in text label, and
the user asked for white icons here. The new ones follow the selector-bar
convention (48×48, stroke-only, `stroke-width 3`, round caps) with `#F5F5F0`,
the palette's warm white, instead of the bone `#D4C5A9` the bar glyphs use.

## How to revert the whole thing

```bash
git checkout main            # the branch is where all of it lives
for p in $(ps -eo pid,args | grep 'power-key-inhibi[t]' | awk '{print $1}'); do kill $p; done
hyprctl reload
```

Killing the inhibitor is what hands the key back to logind. Without that the
key stays inert until the next Hyprland start, because the bind goes away with
the reload but the inhibitor does not.
