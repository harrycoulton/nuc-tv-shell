# NUC TV Shell — design handoff (from HTML mockup)

Companion to the project `CLAUDE.md`. This folder is the **visual source of truth**: an
interactive HTML mockup of the Quickshell TV shell, plus the tokens and motion spec to
port into QML. Read `CLAUDE.md` for architecture; read this for look and feel.

## Read this first — this is a SKIN, not a rewrite

**The existing application's plumbing stays exactly as it is.** It already works: the
Quickshell/Hyprland wiring, the workspace model, the IPC calls, the navigation state
machine, the file structure, the launch/close logic, the VPN monitoring — none of that
changes. This handoff describes only the **surface**: geometry, colour, shape, type, and
the selection animation.

So, concretely:
- **Do not** restructure QML files, rename components, change how workspaces are switched,
  or alter how apps are launched.
- **Do** change styling values, layout numbers, shapes, and the focus/selection visuals
  inside the components that already exist.
- Where this document and the current code disagree about *behaviour*, the **code wins**.
  Where they disagree about *appearance*, this document wins.
- If applying a visual change appears to require a structural change, stop and ask rather
  than refactoring.

## What is in here

| File | What it is |
|---|---|
| `Quickshell TV.dc.html` | The design doc. Turns stack newest-first: turn 3 = current spec-aligned shell, turns 2/1 = earlier explorations (kept for reference only). Open in a browser. |
| `ShellNUC.dc.html` | **The shell mockup.** All six workspaces, arrow-key navigable, mercury selection animation, launch ripple / glass dissolve / kill-switch overlays. |
| `ShellMercury.dc.html`, `Shell.dc.html` | Earlier iterations. Reference only — do not port. |
| `icons/*.png` | The six selector icons, sliced from the source sheet as **white-on-transparent masks**. Use as masks/tint sources, not as coloured sprites. |
| `config.json` | Palette, geometry, workspace/tile definitions, motion constants. Mirror this into `~/.config/quickshell/config.json`. |
| `support.js` | Runtime for the mockup files. Not part of the shell. |

Open `Quickshell TV.dc.html`, click a mockup, then arrow around: ← → moves, ↓ drops into
the workspace grid (top bar retracts + dims), ↑ returns.

## Authoring scale

The mockup is authored at **3840 × 2160**. The NUC outputs **1920 × 1080** — **halve every
number** in `config.json` and in this document's px values. Nothing depends on 4K; it was
drawn at 2× so the type and blob edges stay crisp when scaled down.

## Visual language (current, supersedes earlier notes)

- **Palette**: bone white `#ECE7DC` on near-black `#070807`. Khaki `#BDB76B` for meta text
  and small state dots, green `#4ADE80` for live/connected status only. Amber `#E8A04C` and
  violet `#9B72CF` appear **only as edge refraction at ~26% strength** — never as fills.
- **Blobs, not squircles.** Every interactive shape is an off-round organic blob; each one is
  a *different* blob. See `blobs[]` in `config.json` for the twelve shapes used (CSS
  `border-radius` 8-value form; in QML express as a superellipse/SDF or a shader mask).
- **No ribbed glass in the mockup.** It was removed — CSS can't do it convincingly. Do it
  properly with `hyprglass` / a QML shader at the compositor and UI layer.
- ~~**Halftone dither**~~ **REMOVED, 2026-08-23.** The doc argued to keep it ("it is what
  stops the glass reading as Apple"), and it was built: a 7px bone dot grid over the frame
  and an 8px one into each tile blob. On the actual 55" panel at couch distance it reads as
  a CRT shadow mask, not as print texture — the user rejected it on sight on 2026-08-14 and
  again on 2026-08-23. It was switched off in 2026-08-14 and *stayed visible* for nine days
  because `ContentGrid` rebound the frame instance's `visible`, overriding the kill switch;
  the code, the `Theme` knobs and the two textures are now gone. Do not re-add it.
- **Top bar**: floating pill, glass, hairline border. Height 276px focused → 200px dimmed,
  blur 42 → 68px, saturate 1.1 → 0.6, and it lifts 16px on dim. Icons sit **bare in the bar**
  — no bubble container. Selected icon inverts to near-black `#0A0C0B` (140ms delay, so the
  mercury arrives first).
- **Tiles**: blob tiles for Media / DJ / Gaming / Apps; plain rounded rects for the Util
  widgets. **No tile labels and no workspace title/count header** — the grid renders directly
  beneath the top bar (standard grids at y620, Apps launcher at y600, authored scale). Each app
  supplies its own icon; the mockup shows a centred placeholder blob where that icon goes.
- **Backdrop**: lower ~62% is a **dune-horizon image plate** (placeholder in the mockup —
  drop a render in), with a 1px khaki/bone horizon line, a soft green bloom above it and a
  slow drifting haze band. Everything else is flat near-black.

## Motion — mercury selection

The selection highlight is a **bone-white mercury body** that flows between targets. It is
not a moving rectangle and not a CSS transition: it is **three overlaid soft bodies under a
gooey blur+threshold filter**, each spring-driven with different stiffness, so the group
stretches into a bridge, pinches off and settles. The mockup runs it at 60fps off a
`requestAnimationFrame` loop writing transforms directly (no per-frame re-render).

Per body: `v += (k * (target - x) - c * v) * dt` with `c = 2 * sqrt(k) * damping`.

| Body | Stiffness k | Damping | Size |
|---|---|---|---|
| lead | 210 | 0.74 | 1.00 |
| mid | 130 | 0.82 | 0.82 |
| trail | 88 | 0.90 | 0.62 |

- Squash/stretch is velocity-derived: `s = min(|v| / 2600, 0.42)`, applied as
  `scale(1 + sx - sy*0.5, 1 + sy - sx*0.5)`, plus `rotate(vx * 0.0022deg)`.
- The blob `border-radius` differs per body (index offset 4), which is what makes the
  bridge read as organic rather than as two circles.
- Goo filter: `feGaussianBlur` σ=26 (bar) / σ=34 (tiles) then
  `feColorMatrix` alpha row `0 0 0 26 -11`. In QML: SDF smooth-union of the three bodies
  (`smin`) is the cheaper, better equivalent — the shader wants
  `k ≈ 0.35 * bodyRadius` for the same pinch.
- Settle time is ~450–650ms end to end but reads fast because the lead body arrives in
  ~220ms; do not slow the lead down.
- **The same mercury runs in the workspace grid**, travelling between app blobs in 2D
  (including diagonal jumps in the Apps grid). Selected tile glass goes fully transparent so
  the mercury *is* the tile fill, and its placeholder icon inverts to near-black.

Other motion: bar geometry and tile lift use `cubic-bezier(.22,1,.28,1)` over 550–600ms.
Launch ripple is two blob rings scaling 0.35 → 2.4 over 1.4s. Glass dissolve is a 340ms
blur+chromatic pass with an amber→violet sweep.

## Deliberately unresolved

- **Util workspace (WS 4)**: three placeholder rects only. Volume / audio-out / VPN widget
  design is a later ticket.
- **Terminal workspace (WS 5)**: left half = Claude terminal, upper-right quarter = plain
  terminal running `asciiquarium` (the blinking-eye idea is shelved), lower-right = `btop`.
  The two right quarters must stay **equal height**.
- **App icons**: placeholders. Real icons come from each app.
- **Dune plate**: placeholder. Needs a real render.
- **Fonts**: mockup uses Space Grotesk + IBM Plex Mono. `CLAUDE.md` wants **Caer** as
  primary — swap it in once purchased and re-check couch-distance legibility.

## Porting notes for QML

- Mercury lives in Quickshell (UI layer), as specified in `CLAUDE.md` — one `ShaderEffect`
  covering the bar and one covering the grid, fed the three body positions/radii as
  uniforms. Springs in QML: an `Animator`-driven property loop or a small `Timer`-less
  `FrameAnimation` doing the same integration above.
- Do **not** rebuild the glass, ribbing, refraction or smoke in QML — those are hyprglass /
  hyprfx / hyprglaze at the compositor. Quickshell draws layout, mercury, and type.
- Icon masks: `icons/*.png` are alpha masks. Tint them; never draw them as-is.
- Keyboard: bare arrows only, no modifiers — matches the mockup's handler exactly
  (← → within row, ↓ into grid, ↑ out, Enter launches).
