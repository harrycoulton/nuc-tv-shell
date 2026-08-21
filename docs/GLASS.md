# Glass & shaders — working knowledge

Everything learned the hard way about making this shell look like glass. Read
before touching a shader, a transition, or hyprglass config.

---

## The one thing to understand first

**hyprglass works per Wayland SURFACE.** That single fact decides what is
possible where, and most of the confusion in this workstream came from not
holding it in mind.

| Thing | Its surface | Can hyprglass touch it? |
|---|---|---|
| Terminal / Kodi / browser windows | one surface each | **Yes** |
| The selector pill | `nuc-tv-shell-bar` | **Yes** — whole pill only |
| The ws6 dock | `nuc-tv-shell-taskbar` | **Yes** — whole dock only |
| Rofi | `rofi` | **Yes** |
| Selector **icons** | inside `nuc-tv-shell-bar` | **No** — 7 icons, 1 surface |
| Content **tiles** | inside `nuc-tv-shell-grid` | **No** |
| **Util menu** rows | inside `nuc-tv-shell-grid` | **No** |
| Page transitions | both pages, same surface | **No** — compositor sees no change |

Everything in the "No" rows must be done with a QML shader inside our own
surface. There is no way around this.

---

## The mercury is liquid glass, and it crosses surfaces

`mercury.frag` used to fill its metaball union with a flat tint. It had the
right motion and none of the substance — a coloured smudge sliding under the
icons. It now runs the same thick-glass model as `liquid_glass.frag`, with the
metaball SDF standing in for that shader's rounded box. Two consequences:

- The refraction direction is the FIELD's outward normal (a weighted blend of
  the three body directions, so no extra field evaluations), which means the
  bridge between two merging bodies refracts along its own curvature. That
  moment is what reads as two droplets pulling into one.
- The bezel is measured from the union's edge, so the rim travels around the
  merged silhouette rather than around either body.

Cost is controlled by an early-out on the SDF: the item is usually far larger
than the blob inside it (the grid's mercury spans the whole screen), so
everything expensive is skipped for pixels more than ~1.5px outside the union.

**Do not use `edgeProximity²` for the fresnel here.** `liquid_glass.frag` does,
and on a still hard-edged element it is a correct crisp lit rim — but on the
droplet it concentrates into a hard bright circle that reads as a *focus ring*
sitting on top of the body. `pow(edgeProximity, 1.35)` spreads the same light
across the whole bezel, which is what a meniscus looks like.

### The bar-to-grid handoff

The selector bar and the content grid are different Wayland surfaces, and a Qt
item cannot span them — so the droplet that appears to fly from a bar bubble
down into a tile is two bodies, not one:

- The grid's mercury is **parked on the active bar bubble** whenever focus is in
  the selector, at the bubble's size, with alpha 0. It can be, because the grid
  surface covers the whole output including the strip under the bar.
- Pressing Down re-targets it at the tile and takes it to alpha 1, while the
  bar's own body goes to alpha 0 from the same point at the same rate.

The cross-fade is invisible because both bodies are the same size, shape and
material in the same place at the moment of the swap. `Theme.barBubbleCenterX/Y`
and `barBubbleBodySize` exist so the two surfaces cannot disagree about where
that place is.

---

## Animating something we do not own: reveal by uncovering

The terminal panes are real windows on a layer BELOW our grid surface. We
cannot scale them, fade them or mask them — but we sit on top of them, so we
can **cover** them and animate the cover.

`ContentGrid`'s backdrop is the same wallpaper as the background layer,
composed for the same full-output rect, so painting it across the screen hides
the panes completely and is indistinguishable from what is behind them.
`TerminalWorkspace` supplies a mask of one rounded rect per pane, growing on
the shared droplet curve from a circle to the pane's own rounded rectangle, and
`ContentGrid` applies it **inverted** — so each rect is a hole. A khaki rim
rides the hole's edge and fades out as it completes.

Two things this depends on, both of which have already gone wrong once:

- **The cover must be pixel-aligned with what is behind it.** Our surface used
  to be pushed down 179px by the bar's exclusive zone while still composing its
  background for the full screen — a misaligned, differently-scaled duplicate,
  visible as a tear under the bar on every terminal-workspace switch. Fixed by
  `exclusionMode: ExclusionMode.Ignore` on `gridWindow`.
- **The hole's end state must exactly equal the window's geometry**, rounding
  included (Hyprland's `rounding = 18`, in raw output pixels — Hyprland knows
  nothing about `Theme.s()`). Any mismatch leaves a sliver of backdrop over the
  pane corners at rest.

The same pattern works for anything the compositor owns and we merely sit over.

---

## hyprglass's refraction model

hyprpm builds in an ephemeral `/run/user/1000/hyprpm/` and deletes the source, so
**the .so is the only copy of the GLSL on this machine**:

```bash
strings /var/cache/hyprpm/camelandpigeon/HyprGlass/hyprglass.so \
  | sed -n '/Thick-glass refraction model/,/^}/p'
```

The three parts worth reusing:

1. **`edgeProximity = exp(cornerSdf / bezelWidthPx)`** — refraction concentrated
   at the rim with exponential falloff inward. Not a linear ramp.
2. **Chromatic aberration as a per-channel scale of ONE offset** (blue refracts
   furthest) — not three independently warped samples. This is why its fringes
   hug the geometry instead of smearing.
3. **A centre dome lens that fades out near the rim** so it doesn't fight the
   edge refraction. This is what gives apparent thickness.

`getRoundedBoxSDF` uses an `lpNorm` (superellipse) rather than `length()` — that
is where the squircle corner comes from.

---

## Why the terminals read as "just semi-transparent"

Verified with a `grim` capture, not theory: the glass **is** rendering — there's
a tinted blurred backdrop and a lit rim down the left edge. Three things smother it:

1. **kitty paints 55% opaque black over it.** hyprglass draws in the region
   *behind* the window (`manage_window_blur` sets `noblur` and replaces
   Hyprland's own blur), so it's only visible through the window's transparency.
   `system/kitty-tv.conf` had `background_opacity 0.55` — more than half of every
   pixel was flat `#0A0A0A` over the effect. **Dropped to 0.25.**
2. **What's behind is nearly uniform.** Refraction bends the image behind the
   glass; a smooth dark gradient, bent, is still a smooth dark gradient.
3. **The rim has no room.** The rim is the most legible part of the effect.
   `edge_thickness = 0.11` of a 1263px pane asks for ~139px of bezel, but the
   terminal workspaces used `gaps_in 5 / gaps_out 10`, so each pane's bezel
   rendered hard against the next pane's instead of against open background.
   **Fix: bigger gaps on the terminal workspaces.**

---

## hyprglass config

`hyprland/config/hyprglass.lua`.

- **⚠ Resolution order is preset → theme → global → default. THE PRESET WINS.**
  The first version set everything globally while leaving
  `default_preset = "clear"` (the subtlest built-in), and the preset silently
  overrode all of it. Tuning now lives in the `nucglass` preset.
- Built-ins: `default`, `clear`, `subtle`, `glass`, `high_contrast`.
- Lua API: `hl.plugin.hyprglass` → `.config()`, `.layer(ns, {...})`,
  `.preset(name, {...})`. Guarded with
  `if not hl.plugin.hyprglass then return end` so a plugin failure can't take
  down the whole compositor config.
- **`mask_threshold` is an alpha cutoff.** At 0.12 it visibly sliced the top off
  the selector pill, whose upper edge fades rather than ending hard. **Use 0.02.**
- `hl.window_rule`'s `tag` field is **not** in the autogenerated Lua stub, which
  on this build usually means a silent no-op. It was verified empirically with a
  throwaway probe rule (a fresh kitty came back carrying `['probe_tag*']`), so
  the `hyprglass_disabled` tags on Kodi/Chromium/Steam/fullscreen do work.

`blur_strength` is the expensive lever — wind it back first.

---

## ⚠ The shader has no time uniform — the animation is GEOMETRY

The single most important fact in this file, established 2026-08-15 by
extracting the full GLSL and checking it frame-by-frame against the reference
clip.

**hyprglass's fragment shader takes no time input at all.** It is a static
material. The "dissolve in / dissolve out" is that material painted on a
rectangle whose **geometry is animating**. In the reference clip the window's
rect grows on open and shrinks later; as it moves, the rim — with its
exponential refraction and chromatic fringing — sweeps across whatever is
behind it. That sweep *is* the effect.

So: **animate `width`, `height`, `x`, `y` and `glassOpacity`. Never add a phase
uniform.** The reverted implementation drove a `dissolvePhase` through a
time-based wipe, and no amount of tuning a wipe will produce this, because it is
not what the reference is doing.

Frame evidence (`ffmpeg -ss 22.30 -t 1.10 -vf fps=30`): frames 1–3 wallpaper
only; frame 4 catches the rect part-grown with a hard horizontal boundary,
compressed content just inside it; frames 5+ fully open; the tail shows the rect
*shrinking* to a smaller centred window with strong blue/orange fringes on the
left and right rims where the accretion disk crosses. Mean luminance jumps from
~28 to ~61 the instant the glass appears, then settles — that is the milky lift,
and it is `adaptiveBoost`, not an animation.

## The blur pre-pass is not optional

hyprglass **never samples the raw desktop.** Every read goes through
`sampleBlurred()`, which reads an already-blurred texture produced by a separate
two-pass Gaussian (the second shader in the .so). Refracting a sharp image just
bends it — you get a warped mirror. Refracting a blurred one is what the eye
reads as thickness and frost. Our port was missing this entirely.

We blur the **whole backdrop once** (`GlassBackdrop.qml`) and let each element
sample its own region, instead of hyprglass's per-window `uvPadding` trick.
Cross-boundary colour bleed comes free and N glass elements cost one blur.

## Refraction must be computed in PIXEL space

hyprglass: `refractionPx = refractionStrength * 50.0`, then
`baseOffset = inwardDir * refractionMag / fullSize`. Magnitude in pixels, *then*
divided by size. This is why a 90px bubble and a 1300px page refract
proportionally without any per-element tuning.

Our first port used a raw scalar in aspect space, which massively
over-refracts small elements — **this, not the icon size itself, is what killed
the effect on the selector icons.** It was all rim and no body because every
pixel was inside the bezel.

## Which glass is which: hyprglass vs LiquidGlass

**Not every glass surface in this shell is `LiquidGlass.qml`, and the bar is
not.** `SelectorBar`'s pill is a plain translucent gradient — its own comment
says it "genuinely does not refract anything behind it". It refracts on screen
because **hyprglass** does it at the compositor, keyed on the layer surface's
namespace in `hyprland/config/hyprglass.lua`.

Which to reach for:

- **A layer surface** (bar, dock, notice, volume OSD, rofi) — hyprglass.
  Register the namespace in `hyprglass.lua` and keep the QML fill TRANSLUCENT.
  It refracts what is really behind the surface, including running app windows,
  and costs this shell nothing.
- **An element inside a surface** (tiles, the selector bubbles) — the compositor
  cannot see those, so they use `LiquidGlass` against the shell's own blurred
  wallpaper copy.

⚠ **`LiquidGlass` never samples what is on screen.** A Wayland client cannot
read what the compositor drew behind it, so every `LiquidGlass` is refracting a
copy of the WALLPAPER whatever is actually on the display.

**The rule that makes that acceptable: a `LiquidGlass` caller must unmap in
`app_running`.** All the remaining ones do. Three surfaces did not, and all
three were found looking like dark slabs over a running app:

| Surface | Why it stays mapped over an app | Fixed by |
|---|---|---|
| PC dock | the PC workspace is mostly apps | T-072 |
| `Notice.qml` | VPN/bluetooth toasts must be visible while an app runs (T-051) | T-060 |
| `VolumePopup.qml` | the OSD must appear over media players | T-060 |

All three now wear hyprglass and the QML is a plain translucent plate. **If you
are adding a surface that stays mapped in `app_running`, it goes in
`hyprglass.lua` — do not reach for `LiquidGlass`.**

So: **check `hyprglass.lua` before adding a shader to a layer surface.** The
effect may already be there, hidden under an opaque fill — which is precisely
what T-072 turned out to be.

## It needs something to refract

Refraction of a uniform field is invisible: a smooth dark gradient, bent, is
still a smooth dark gradient. Over a flat region of #0A0A0A the only layers that
survive are the fresnel rim, the specular and the adaptive boost — all of which
add their own light and do not depend on the backdrop.

This is the same root cause as the terminals reading as "just semi-transparent"
(below). It is not fixable by raising `refractionStrength`.

**For the selector icon bubbles the answer is to refract the ICON**, not the
backdrop behind the bar — composite the glyph into the texture the bubble
samples, so the dome lens magnifies it and the rim wraps it. That is also what
`DESIGN.md` has always asked for: *"an icon that appears to float inside a glass
sphere, not a flat glyph."*

## Verifying shader work on this box

**`qml -platform offscreen` silently uses the software renderer and draws NO
`ShaderEffect` at all** — controls and text render fine, so it looks like your
shader is broken when nothing is wrong. All Qt logging is swallowed too, so
there is no error to find. `QSG_RHI_BACKEND=vulkan` fails outright; `opengl`
gives a context but grabs unreliably.

Use a real GPU context: `QT_QPA_PLATFORM=wayland /usr/lib/qt6/bin/qml test.qml`
with a `grabToImage` + `Qt.exit` timer. A plain QtQuick `Window` is **not**
layer-shell, so it takes no keyboard grab and is safe to flash on screen for a
second — unlike running Quickshell itself.

## The page transition

**Status: reverted 2026-08-15.** Three commits of dissolve work were shelved to
the `agy-dissolve-shelved` branch and `main` reset to `11d804b`. The knowledge
below survives the revert and still applies; the implementation is being redone.

`quickshell/shaders/glass_dissolve.frag`, driven from `NavigationController`
(`dissolvePhase`, `transitioning`, `dissolveDirection`, `pageSwapPoint()`).

Modelled frame-by-frame on the user's reference mp4 — the hyprglass
window-opening post. **reddit.com is not fetchable from this session**; the
uploaded file was (`ffmpeg -ss 22.3 -t 1.1 -vf fps=30`). What the clip actually
does:

1. A **wipe** — a soft boundary sweeps across. Sharp ahead, frosted behind. A
   travelling front, **not** a radial ripple.
2. Heavy **milky** blur behind the front — it lifts toward white, like breath on
   a window. Not a fade.
3. Organic **wave** distortion, so hard edges go lumpy as through reeded glass.
4. **No chromatic aberration.** Essentially monochrome frosting.

An earlier version built it as a radial chromatic ripple. That was the wrong
effect and was replaced. Don't re-derive it from `DESIGN.md`'s prose — this
section is the accurate reading.

Consumers must swap content on **`pageSwapPoint()`** (emitted at full cover),
never on `activeWorkspaceChanged`.

### Prior finding on icon-sized dissolves — now being revisited

The dissolve was previously removed from the selector icons on the user's call:
across a 1300px page it reads as glass, but across a 90px icon there was no room
for rim, lip and body to be distinct, so only rainbow fringing survived.

**The user has since asked for the effect on the icon bubbles again** (2026-08-15),
so this is being reopened rather than treated as settled. The finding stands as a
constraint, not a veto: an icon-scale version needs its own parameterisation —
proportionally thinner rim, no aberration, more of the milky lift — not the page
shader with a smaller viewport.

---

## Shader mechanics on this box

- Uniforms must be declared in the QML `ShaderEffect` as properties with matching
  names, in a `std140` block **after** `qt_Matrix` and `qt_Opacity`.
- `qsb` is at `/usr/lib/qt6/bin/qsb`, not on PATH. `.frag` files are compiled to
  `.frag.qsb` and it's the `.qsb` that ships.
- `glow.frag`, `metaball.frag` and `smoke.frag` are **empty stubs** (~72 bytes) —
  reserved names, no implementation.
