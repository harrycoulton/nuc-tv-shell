# Visual design spec

Read before any visual work. For the *shader implementation* side — what
hyprglass can and cannot touch, the refraction model, the page transition — see
`GLASS.md` instead.

## Palette

```
Primary Background:  #0A0A0A   near-black — the desert night sky
Secondary Surface:   #1A1A18   very dark warm grey, khaki undertone — dark sand
Khaki Accent:        #BDB76B   active elements, borders
Khaki Light:         #D4C98A   hover states, highlights
Green Accent:        #4ADE80   status indicators, active states
Green Glow:          #22C55E   glow effects
White:               #F5F5F0   warm white — icon highlights, text
White Dim:           #A0A090   inactive text, secondary labels
Refraction Orange:   #E8A04C   warm amber — light refraction on glass edges
Refraction Purple:   #9B72CF   soft violet — prismatic light catches
Deep Orange:         #C4753B   burnt sienna — subtle gradients
Dusk Purple:         #6B4D8A   muted dusk — background accents, distant glow
```

**Orange and purple are never flat fills.** They only ever appear as the result
of light passing through something — edge glows, refraction halos, prismatic
shifts. Sunset through a glass of water on dark sand.

## Aesthetic direction

> **"Desert at night. The OS is Arrakis — the interactive elements are the rare water."**

The background is desert: vast, dark, still. The UI elements are water: precious,
rare, glowing. Every interactive surface behaves like liquid in a glass vessel.

Transitions are ripples, not slides. Focus changes are liquid flowing between
vessels, not a highlight jumping. Every animation should have real physics —
wobble, settle. **But fast.** Crisp and snappy, not floaty. Pouring water in
fast-forward.

Key principles:

- **Dark neumorphism** — surfaces feel pressed *into* a dark material, not
  floating above it. Soft shadows top and bottom, no hard edges.
- **Ribbed/frosted glass** — like textured bathroom glass. Organic warping of
  what's behind, not clean transparency.
- **Softened mechanical** — Steam's technical grid density, every sharp corner
  rounded, every hard edge beveled. Precision worn into organic curves.
- **Ultra clean** — despite the texture, the layout is minimal. Generous
  spacing. Every element earns its place.
- **Readable at 2–3 m** — large, high contrast. Warm white on near-black.
- **Typography** — Caer (paid, not yet purchased). Fallback: Space Grotesk.
  Uppercase with generous letter-spacing for the bar and tile labels.

## The animated background

Set in `quickshell/config.json`'s `background` block, which the shader
(`animated_background.frag`) reads directly. **Live setting, the user's own
call, 2026-08-20:**

```json
"variant": "Moiré", "ink": "Mono", "pitch": 2,
"speed": 0.25, "grain": 0, "brightness": 0.5, "warp": 0.16
```

This replaced `Drape` / `Heatmap` at `speed: 1`, `grain: 0.5`. The direction of
the change is worth keeping in mind if it is ever retuned: **quieter and
slower**, with the grain off entirely. The background is the desert — vast,
dark, still — and it should not compete with the water.

Available variants: Drape, Moiré, Photocopy, Hexfield, Warp, Vortex, Weave.
Inks: Mono, Duotone, Sand, Riso CMY, Heatmap.

## Component specs

### Selector bar
Thin top bar (~60–80px at 1080p), semi-transparent dark glass. Circular icon
bubbles, one per workspace — an icon floating inside a glass sphere, not a flat
glyph. Active: khaki/green glow, brighter glass, icon fully materialised.
Inactive: dimmer, icon partially dissolved. Always visible (layer-shell top).

### Tiles
Rounded rects, ~16–20px radius. Semi-transparent glass, subtle background blur.
Icon centred ~96–128px, name below in warm white. Focused: khaki border glow,
1.05x scale, liquid bleed highlight. ~200–300px wide at 1080p.

### Focus animation — "water flow"
The highlight **flows** between tiles like water poured between vessels. Liquid
drains from the current tile and floods into the next, in the direction of
movement. Mid-flow the shapes distort and a wobbly bridge connects them —
thicker at the leading edge, thinner at the trailing. The bridge pinches off as
the new tile settles full. **250–350ms**, spring easing with slight overshoot.

Implementation: `ShaderEffect`, SDF metaball. Smooth polynomial blend of two
shapes; the bridge is a smooth union of two SDFs. Animate the blend weights and
wobble the SDF edges mid-transition. Glow in khaki/green.

### Workspace transition — glass dissolve
Current content dissolves through thickening refractive glass; new content
materialises out of it. ~300–400ms, like heat shimmer resolving into focus.
**See `GLASS.md` for what this actually does** — it was built, studied
frame-by-frame against the reference clip, and the naive "radial chromatic
ripple" reading of this paragraph is known to be wrong.

### App launch / close
Launch: a ripple emanates from the tile, the tile expands through it to
fullscreen. Close: the reverse, contracting back to the tile as the ripple
settles.

### Util workspace widgets
Not desktop widgets — huge, TV-remote friendly. Volume as a large arc or slider
with the value displayed big in the centre. Audio output as a large selectable
list. VPN status with server, latency, and a clear warning overlay when the kill
switch is active. Arrow-navigable: up/down changes a value, left/right moves
between controls.

## Reference material

In `~/Projects/kodisetup/inspo/`:

- `inspo.mp4` — fluidity reference for animation
- `smokeEffect.mp4` — niri-style smoke dissolve
- `ribbedGlass.jpg` — the ribbed/lenticular surface treatment
- `uiInspo1.jpg` — neumorphism, soft embossed cards (use the depth language, darkened)
- `uiInspo2.jpg` — dark frosted glass, monospace, cinematic — **closest to the target**
- `midjourney-prompts.md`, `v0-prompts.md`, `links.md`
- `pinterest/` — the glassarch board

External: Apple Liquid Glass (WWDC 2025); Dune (2021/2024) UI; Steam's layout
density; 6TM's [textured glass](https://shop.6tm-magazine.com/products/textured-glass-effect)
and [refraction distortion](https://shop.6tm-magazine.com/products/refraction-distortion-glass-effect)
effects — Photoshop, but exactly the right material language.

Shader sources worth mining:
- [Smoke Noise](https://www.shadertoy.com/view/MsdGWn) — ambient background smoke
- [Xansidev/nirimation](https://github.com/Xansidev/nirimation) — niri animation shaders
- [liixini/shaders](https://github.com/liixini/shaders) — the exact dissolve from
  `smokeEffect.mp4`. **Author states zero performance consideration — profile it.**
