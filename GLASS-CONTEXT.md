# Liquid Glass — working context (2026-08-15)

Handoff for the glass/animation workstream. `CONTEXT.md` is the older, broader
handoff and is still valid for everything outside this topic — this file does not
replace it.

Branch: `t-024-skin-visual-pass`. All work below is committed.

---

## The one thing to understand first

**hyprglass works per Wayland SURFACE.** That single fact decides what is
possible where, and most of the confusion in this workstream came from not
holding it in mind.

| Thing | Its surface | Can hyprglass touch it? |
|---|---|---|
| Terminal / Kodi / browser windows | one surface each | **Yes** |
| The selector pill | `nuc-tv-shell-bar` | **Yes** (whole pill only) |
| The ws6 dock | `nuc-tv-shell-taskbar` | **Yes** (whole dock only) |
| Rofi | `rofi` | **Yes** |
| Selector **icons** | inside `nuc-tv-shell-bar` | **No** — 7 icons, 1 surface |
| Content **tiles** | inside `nuc-tv-shell-grid` | **No** |
| **Util menu** rows | inside `nuc-tv-shell-grid` | **No** |
| Page transitions | both pages, same surface | **No** — compositor sees no change |

Everything in the "No" rows has to be done with a QML shader inside our own
surface. That is task **A** below.

---

## Why the terminals still read as "just semi-transparent" — verified, not theory

The glass IS rendering. A `grim` capture shows the tinted, blurred backdrop
inside the terminal and a lit rim down its left edge. Three things smother it:

1. **kitty paints 55% opaque black on top of it.** hyprglass draws the glass in
   the region *behind* the window (`manage_window_blur` sets `noblur` and it
   replaces Hyprland's own blur), so it is only visible through the window's
   transparency. `system/kitty-tv.conf` has `background_opacity 0.55`, so more
   than half of every pixel is flat `#0A0A0A` laid over the effect. Refraction,
   tint and dome all arrive at under half strength.
   → **Fix: drop to ~0.25.** `dynamic_background_opacity yes` is already set.

2. **What is behind is nearly uniform.** Refraction bends the image behind the
   glass. A smooth dark gradient, bent, is still a smooth dark gradient. The
   animated background (which the user likes and wants kept) has large flat
   regions at any given moment.

3. **The rim has no room to be seen.** The rim is the most legible part of the
   effect. `edge_thickness = 0.11` of a 1263px pane asks for ~139px of bezel,
   but ws5/ws7 use `gaps_in 5 / gaps_out 10` (`hyprland/config/workspaces.lua`),
   so each pane's bezel is rendered hard against the next pane's bezel instead
   of against open background.
   → **Fix: bigger gaps on the terminal workspaces.**

Note `general:gaps_in/gaps_out` in `decorations.lua` are **0** globally; the
11px inset seen on ws7 comes from the per-workspace rule, not from those.

---

## Task A — `LiquidGlass.qml` (agreed next step, NOT started)

Do inside Quickshell what hyprglass does outside it, so tiles, selector icons
and util-menu rows can be real glass.

- Sample the backdrop with a `ShaderEffectSource` over the existing `Backdrop`
  item, then run hyprglass's own model over it. Any element sits inside it.
- `quickshell/shaders/glass.frag` exists as an **empty stub** reserved for this.
- The model to port is already extracted — see below.
- **Gate `live:` on visibility.** A live `ShaderEffectSource` rebuilds a render
  target every frame for as long as it exists. This shell has paid ~30% of a
  core once already for leaving full-surface work running at rest.

Decided with the user: build A first, keep the animated background as-is.

---

## hyprglass's refraction model (extracted from the binary)

hyprpm builds in an ephemeral `/run/user/1000/hyprpm/` and deletes the source,
so **the .so is the only copy of the GLSL on this machine**:

```
strings /var/cache/hyprpm/camelandpigeon/HyprGlass/hyprglass.so \
  | sed -n '/Thick-glass refraction model/,/^}/p'
```

The three parts worth reusing:

1. `edgeProximity = exp(cornerSdf / bezelWidthPx)` — refraction concentrated at
   the rim, exponential falloff inward. Not a linear ramp.
2. Chromatic aberration as a **per-channel scale of ONE offset** (blue refracts
   furthest), not three independently warped samples. This is why its fringes
   hug the geometry instead of smearing.
3. A centre dome lens that fades out near the rim so it does not fight the edge
   refraction — this is what gives apparent thickness.

`getRoundedBoxSDF` uses an `lpNorm` (superellipse) rather than `length()`, which
is where the squircle corner comes from.

---

## Config facts

`hyprland/config/hyprglass.lua`.

- **⚠ Resolution order is preset → theme → global → default. THE PRESET WINS.**
  The first version set everything globally while leaving
  `default_preset = "clear"` (the subtlest built-in) and the preset silently
  overrode all of it. Tuning now lives in the `nucglass` preset.
- Built-in presets: `default`, `clear`, `subtle`, `glass`, `high_contrast`.
- Lua API is `hl.plugin.hyprglass` → `.config()`, `.layer(ns, {...})`,
  `.preset(name, {...})`. Guarded with `if not hl.plugin.hyprglass then return end`
  so a plugin failure cannot take down the whole compositor config.
- `mask_threshold` on a layer is an **alpha cutoff**. At 0.12 it visibly sliced
  the top off the selector pill, whose upper edge fades rather than ending hard.
  **0.02.**
- `hl.window_rule`'s `tag` field is **not** in the autogenerated Lua stub, which
  on this build usually means a silent no-op. It was verified empirically with a
  throwaway probe rule (a fresh kitty came back carrying `['probe_tag*']`), so
  the `hyprglass_disabled` tags on Kodi/Chromium/Steam/fullscreen do work.
- Window rules apply **at map time**. Reloading does not retag existing windows.

Measured cost with glass on: Hyprland ~8.2% of one core with the grid on screen.
`blur_strength` is the expensive lever — wind it back first.

---

## Animations

`hyprland/config/animations.lua`.

- `windowsIn`/`windowsOut` (popin) and `workspaces` (slidefade 12%) are **on**.
  Window **resize** (`windows`) stays **off** — that is the mechanism behind the
  Kodi black screen. Open/close is renderer-side: the window gets its final size
  immediately and only its drawn output is scaled, so the client never
  renegotiates. If Kodi ever black-screens on launch again, turn these off first
  to rule them out.
- **Hyprland cannot animate page changes.** Its `workspaces` leaf moves windows;
  the tiles are not windows. Going Media → Audio moves nothing.

### The page transition

`quickshell/shaders/glass_dissolve.frag`, driven from `NavigationController`
(`dissolvePhase`, `transitioning`, `dissolveDirection`, `pageSwapPoint()`).

Modelled frame-by-frame on the user's reference mp4 (the hyprglass window-opening
post; **reddit.com is not fetchable from this session**, the uploaded file was —
`ffmpeg -ss 22.3 -t 1.1 -vf fps=30`). What that clip actually does:

1. A **wipe** — a soft boundary sweeps across. Ahead sharp, behind frosted. A
   travelling front, **not** a radial ripple.
2. Heavy **milky** blur behind the front — lifts toward white, like breath on a
   window, not a fade.
3. Organic **wave** distortion, so hard edges go lumpy as through reeded glass.
4. **No chromatic aberration.** Essentially monochrome frosting.

An earlier version built it as a radial chromatic ripple. That was the wrong
effect and was replaced.

Consumers must swap content on `pageSwapPoint()` (emitted at full cover), never
on `activeWorkspaceChanged`.

**The dissolve was removed from the selector icons on the user's call.** The
effect needs AREA: across a 1300px page it reads as glass, across a 90px icon
there is no room for rim, lip and body to be distinct, so only rainbow fringing
survived. Do not reintroduce it there.

---

## Audio (settled, do not re-litigate)

- Visualizer removed entirely — `SoundwavePlayer.qml`, `system/audio-visualizer*`,
  `waveform.json`, `system/audio-monitor.py`. The last one **leaked one polling
  process per shell reload**; ten were live at ~3.5% of a core each and load
  average was 5–6 on a 2-core box. Any helper spawned from a Quickshell `Process`
  needs an explicit kill path — it does not die with a config reload.
- **`MediaPlayer.position` is read-only in Qt6.** Use `setPosition()`.
- **`duration` arrives progressively.** Seeking off `onDurationChanged` picked a
  random offset inside a zero-length window — always 0 — while logging a
  plausible "Random seek to: 8 s". Seek off `mediaStatus` instead.
- Verified across three real restarts: 1918s / 2885s / 3330s of 3590s.

---

## Session gotchas

- **`touch` does NOT force a quickshell reload** — it logs "Ignoring file change
  with unchanged content". Append a changing comment, or edit real content. A
  test that relied on `touch` silently measured one continuously-running
  instance three times.
- Live instance id: `quickshell list --all`, then read
  `/run/user/1000/quickshell/by-id/<id>/log.qslog`. Check errors only since the
  last `Configuration Loaded` — the log keeps every previous run's errors and
  they look current.
- Drive the UI headlessly:
  `quickshell -p /home/camelandpigeon/nuc-tv-shell/quickshell/shell.qml ipc call nav key left|right|down|…`,
  plus `dump` and `soundStatus`. Note the `-p` path here is the **shell.qml
  file**, matching how the live instance was launched.
- `grim` is too slow (~250ms) to reliably catch a 520ms transition. Burst 5–6
  captures and check them, or extend the durations while testing.
- `qsb` is at `/usr/lib/qt6/bin/qsb`, not on PATH.
- Shader uniforms must be declared in the QML `ShaderEffect` as properties with
  matching names, in a `std140` block after `qt_Matrix` and `qt_Opacity`.
