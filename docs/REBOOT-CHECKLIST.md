# Reboot checklist

Everything that could only be proven by a real reboot, in the order worth
checking. Written 2026-08-16.

Four tickets were waiting on this: **T-021** (hyprglass persistence), **T-028**
(boot-to-shell), and the boot halves of **T-049** (land on Media) and the ws5
layout fix.

> **T-028 closed 2026-08-23** — the autologin below is applied and the box boots
> straight to the shell. The manual instructions are kept as the record of what
> was changed, but `system/t028-apply.sh` is now the way to do it (and
> `--revert` is the way to undo it). After any cold boot,
> `system/t028-verify.sh` checks the whole chain in one go — autologin, VPN,
> the shell processes, a real output, hyprglass, six workspaces, boot time —
> and appends the result to `system/testing/t028-boot-log.txt`. Run that first;
> the list below is for whatever it flags.

> **Read the escape hatches at the bottom first.** `Super+1`..`Super+6` were
> removed today (T-020), so the only way to a given workspace is now through the
> shell. If the shell doesn't come up, you want to already know how to get in.

---

## Optional: do the autologin edit in the same pass

If you want to kill the login prompt while you're rebooting anyway. **Needs
root**, and a mistake here boots to nothing — so read the recovery note.

`/etc/greetd/config.toml` currently has no autologin. Add an `initial_session`
block, leaving everything else exactly as it is:

```toml
[terminal]
vt = 1

[initial_session]
command = "/usr/bin/start-hyprland"
user = "camelandpigeon"

[default_session]
command = "/usr/bin/noctalia-greeter-session"
user = "greeter"
```

```bash
sudoedit /etc/greetd/config.toml
```

`initial_session` runs once at boot; `default_session` still takes over on
logout, so you keep a way back in.

`/usr/bin/start-hyprland` is not a guess — it's the `Exec=` line in
`/usr/share/wayland-sessions/hyprland.desktop` and it matches the live process
tree.

**If it boots to a black screen afterwards**: `Ctrl+Alt+F2` for a TTY, log in,
and either fix the file or comment the `[initial_session]` block back out.

---

## Check in this order

### 1. Did it boot straight to the shell?

Only meaningful if you did the autologin edit above. No login prompt, and:

```bash
loginctl | head -3          # session should be owned by camelandpigeon, not greeter
```

### 2. Did it land on the Media page?

This is the T-049 fix. **Just look at the TV** — you should see the Media
tiles (Kodi / YouTube / Channel 4 / Mubi), not the terminal panes.

```bash
ID=$(quickshell list --all | grep -m1 Instance | sed 's/Instance //;s/://')
quickshell ipc -i "$ID" call nav dump | python3 -c "import json,sys;d=json.load(sys.stdin);print(d['state'], 'ws', d['workspace'])"
```

Want: `selector ws 1`.

If it says `app_running ws 5`, the fix didn't survive boot — the check runs
1.6s after start and terminal-layout.sh is throwing focus around at the same
time, so the likely cause is that it fired too early. Say so and I'll widen it.

### 3. Is hyprglass loaded?

**The main event.** See the next section if it isn't.

```bash
hyprctl plugin list
```

Want: a block naming `hyprglass by Hyprnux`, version 1.0.0.
`no plugins loaded` means the persistence fix didn't work.

Sanity check by eye: the terminal panes on ws5 should look glassy — blurred
background showing through, a lit rim down the edges. If they look flat, the
plugin may be loaded but running its stock `clear` preset (see 3b below).

### 4. Is the ws5 terminal layout right?

```bash
hyprctl clients -j | python3 -c "
import json,sys
for c in sorted([c for c in json.load(sys.stdin) if c['workspace']['id']==5], key=lambda c:(c['at'][0],c['at'][1])):
    print(f\"  {c['title']:22} at {str(c['at']):14} {c['size']}\")"
```

Want, roughly:

```
  nuc-ai-terminal        at [21, 280]    [1246, 1139]   <- Claude, FULL-HEIGHT LEFT
  nuc-user-terminal-1    at [1293, 280]  [1246, 557]    <- blinking eye, top right
  nuc-user-terminal-2    at [1293, 863]  [1246, 556]    <- plain shell, bottom right
```

Three roughly-equal **columns** means it came out wrong. Rebuild it:

```bash
kill $(hyprctl clients -j | python3 -c "
import json,sys
[print(c['pid']) for c in json.load(sys.stdin) if c['title']=='nuc-user-terminal-1']")
~/nuc-tv-shell/system/terminal-layout.sh
```

It now reports its own verdict — watch for `Layout OK` or a `WARNING: layout is
MIRRORED` line at the end.

### 5. Does the physical remote work?

**This is the one I could never test.** Today's work touched the keyboard-grab
handover twice. Press a few arrow keys on the Rii, then:

```bash
ID=$(quickshell list --all | grep -m1 Instance | sed 's/Instance //;s/://')
strings /run/user/1000/quickshell/by-id/$ID/log.qslog | grep -c RII-KEY-DETECTED
```

Want: a number greater than 0. **Zero means the remote is not reaching the
shell**, however well it responds over IPC — those are different paths.

### 6. VPN up, and does the meter read right?

```bash
cat /tmp/vpn-status.json | python3 -m json.tool | head -12
```

Want: `"connected": true`, and `latency_ms` around **30-40**. If it reads in
the 300s the measurement fix didn't take.

On screen, bottom right: four bars with a **green** tip. One **amber** bar
means it thinks the link is bad.

### 7. Does an app still materialise properly?

Launch Kodi from the Media tile. You should see it grow in through an expanding
rounded hole with a khaki rim — not a hard cut. Then:

```bash
hyprctl clients -j | python3 -c "
import json,sys
[print(c['class'], c['at'], c['size'], 'fullscreen', c.get('fullscreen')) for c in json.load(sys.stdin) if c['workspace']['id']==1]"
```

Want: `[0, 0] [2560, 1440] fullscreen 2`. **`2550x1397` is the black-screen
regression** — tell me if you see it.

Press Home to close it.

---

## If hyprglass is NOT loaded

Work down this list; stop as soon as `hyprctl plugin list` names it.

### a. Load it by hand — no sudo, works immediately

```bash
hyprctl plugin load /var/cache/hyprpm/$USER/HyprGlass/hyprglass.so
hyprctl reload
hyprctl plugin list
```

**The `hyprctl reload` is not optional.** `hyprland/config/hyprglass.lua` opens
with a nil-guard and returns early when the plugin is absent, so at boot none
of the tuning is applied. Loading without re-running the config leaves hyprglass
on its stock `clear` preset — the subtlest built-in — which looks loaded while
doing almost nothing.

If that works, the plugin is fine and only the **autostart hook** failed. Which
means:

### b. Find out why the hook didn't fire

`system/load-hyprglass.sh` runs from `hyprland.start` in
`hyprland/config/autostart.lua`. Easiest check is to just run it and read it:

```bash
~/nuc-tv-shell/system/load-hyprglass.sh
```

It prints what it did. `already loaded, nothing to do` means it works and
something about boot timing beat it — it sleeps 1s before talking to the
compositor, which may not be enough on a cold boot.

Its boot-time output should also be in the Hyprland log, though I couldn't
confirm the destination:

```bash
grep -i load-hyprglass /run/user/1000/hypr/*/hyprland.log
```

### c. The .so is missing or won't load

If step (a) says the file doesn't exist, or the load fails with a version or
hash mismatch, the plugin needs rebuilding against the running Hyprland.
**`hyprpm` needs sudo and cannot be driven by me** — this is yours:

```bash
hyprpm update                  # rebuild headers for the RUNNING Hyprland
hyprpm reload
hyprctl plugin list            # <- hyprpm list is NOT proof, this is
```

Full reinstall if that isn't enough:

```bash
hyprpm add https://github.com/hyprnux/hyprglass
hyprpm enable hyprglass
hyprpm reload
hyprctl plugin list
```

If it complains about an API version mismatch, the documented escape is
`HYPRGLASS_SKIP_VERSION_CHECK=1` — but it has to be in **Hyprland's own
environment**, not the shell you type it in.

### d. It's loaded but the shell drops frames

Wind the blur back. `hyprland/config/hyprglass.lua`, in the `nucglass` preset:

```lua
blur_strength   = 3.0,   -- try 2.0
blur_iterations = 3,     -- then 2
```

These two **multiply** into the real cost, and blur is the single most
expensive lever in the whole effect on this iGPU. Then `hyprctl reload`.

This has never actually been measured under load — the plugin has only been
genuinely running since 2026-08-16. It's the main thing left on T-030.

---

## If the shell doesn't come up at all

`Super+1`..`Super+6` are gone as of today, so write these down:

| key | what it does |
|---|---|
| `Super+Shift+Escape` | hands the keyboard grab back to Hyprland without killing the shell |
| `Super+7` | the dev scratch workspace — always has a terminal, and the shell can't reach it, so a shell bug can't hide it |
| `Super+Return` | a fresh terminal wherever you are |
| `Ctrl+Alt+F2` | a TTY, if the compositor itself is the problem |

From any terminal:

```bash
hyprctl layers | grep nuc-tv-shell-bar    # missing = the shell is not rendering
~/nuc-tv-shell/system/reload-shell.sh     # proper restart

hyprctl dispatch "hl.dsp.focus({workspace = 1})"   # go to a workspace by hand
```

**`pgrep quickshell` is not a health check.** The shell can sit there as a live
process with no layer surfaces, looking perfectly fine while rendering nothing.
Always check `hyprctl layers`.

---

## Also worth doing while you're in there

**Rename the WiiM to drop the `&`** — in the WiiM Home app, "Camel & Pigeon
HiFi" → **"Camel and Pigeon HiFi"**. That `&` becomes a literal backslash in
the PipeWire node name, which is why selecting it as an output silently
switches to the DualShock instead. Full write-up in T-050.

Afterwards:

```bash
systemctl --user restart pipewire pipewire-pulse wireplumber
~/nuc-tv-shell/system/reload-shell.sh    # ^ that command KILLS the shell
~/nuc-tv-shell/system/settings.sh get audio
```

⚠ Restarting Pipewire takes Quickshell down with it — it holds Pipewire sockets
for the volume widget. Restart the shell yourself rather than waiting on the
watchdog.

---

## Report back

Worth telling me either way:

- [ ] Booted without a login prompt (if you did the greetd edit)
- [ ] Landed on Media
- [ ] `hyprctl plugin list` names hyprglass
- [ ] ws5: Claude full-height on the left
- [ ] Rii remote produces `RII-KEY-DETECTED`
- [ ] VPN latency reads ~30-40ms, four bars, green tip
- [ ] Kodi materialises through the droplet and comes up at 2560x1440
