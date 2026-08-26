-- nuc-tv-shell — hyprglass (compositor-level liquid glass)
--
-- ---- Why this file exists ----
-- CLAUDE.md's whole visual language is "liquid glass", and until now every
-- glass surface in the shell was a FAKE: a flat translucent gradient, because
-- a Wayland client cannot blur or refract what is behind it. Only the
-- compositor can. hyprglass is that missing seam, and it was blocked for days
-- on hyprpm needing sudo (see the no-sudo rule) until the user ran
-- `hyprpm add`/`hyprpm enable` themselves on 2026-08-15.
--
-- ---- The API, and why it is guarded ----
-- The plugin publishes a Lua namespace at `hl.plugin.hyprglass`. If the plugin
-- failed to load, that table is nil and every call below would be a hard config
-- error, taking the whole compositor config down with it — so the guard is not
-- decoration, it is what keeps a plugin problem from becoming a boot problem.
--
-- ---- What hyprglass can and cannot do here ----
-- It works per SURFACE, not per QML element. So:
--   CAN   — real glass on each window (the terminal panes), on the bar's pill,
--           on the ws6 dock, and on Rofi.
--   CANNOT — glass on individual content tiles. Those are drawn inside ONE
--           fullscreen layer surface (nuc-tv-shell-grid), so glassing it would
--           frost the entire screen, not the tiles. Tiles stay Quickshell-side
--           gradients. Do not "fix" this by adding the grid to the layer list.

if not hl.plugin or not hl.plugin.hyprglass then
    return
end

local hg = hl.plugin.hyprglass

-- ---- Global material ----
--
-- blur_strength is a multiplier on a 12px radius and blur_iterations is the
-- number of gaussian passes, so the two multiply into the real cost. Defaults
-- (2.0 / 3) are tuned for modern hardware; this is an Iris Plus 640 driving
-- 2560x1440, and blur is the single most expensive lever in the whole effect
-- (see CLAUDE.md's optimisation order — "reduce blur radius" is #1). Starting
-- deliberately below default; raise only after measuring.
--
-- tint_color is RRGGBBAA where the alpha is tint STRENGTH, not transparency.
-- 0xD4C5A9 is the skin's bone/cream, so the glass catches warm desert light
-- instead of hyprglass's stock blue-grey.
-- ---- The material ----
--
-- ⚠ RESOLUTION ORDER IS preset -> theme -> global -> default, i.e. the PRESET
-- WINS over anything set globally in hg.config(). The first version of this
-- file set every parameter globally while leaving default_preset = "clear",
-- which is the plugin's SUBTLEST preset ("minimal transparent effect, like a
-- transparent rounded border glass plate") — so the preset quietly overrode
-- the lot and the result did not read as glass at all. That is why the tuning
-- now lives in a preset rather than in globals.
--
-- Inherits "glass" (the plugin's punchiest built-in: "solid glass block effect
-- with a lot of chromatic aberration") and pushes it further on the two axes
-- the user asked for by name — frost and prismatic edge colour.
hg.preset("nucglass", {
    inherits = "glass",

    -- Frost. blur_strength multiplies a 12px radius and blur_iterations is the
    -- number of gaussian passes, so these two MULTIPLY into the real cost.
    -- This is above the plugin's own 2.0/3 defaults on an Iris Plus 640 at
    -- 1440p, which is deliberate but is also the first thing to wind back if
    -- the shell starts dropping frames — blur is the most expensive lever in
    -- the whole effect (CLAUDE.md's optimisation order puts it at #1).
    blur_strength        = 3.0,
    blur_iterations      = 3,

    -- The prism. Aberration splits the colour channels through the rim, which
    -- is the actual "rainbow at the edges"; refraction is how hard the image
    -- behind bends through it; fresnel and specular are the lit edge itself.
    chromatic_aberration = 0.95,
    refraction_strength  = 0.90,
    fresnel_strength     = 0.95,
    specular_strength    = 1.00,

    -- edge_thickness is a fraction of the surface's smallest dimension, so a
    -- bigger number means a wider band of rim treatment — more of the surface
    -- reads as the bevel of a glass slab rather than a flat pane with a line
    -- around it. lens_distortion domes the centre, which is what sells it as
    -- something with THICKNESS rather than a filter.
    edge_thickness       = 0.11,
    lens_distortion      = 0.70,

    glass_opacity        = 1.0,

    -- Warm bone tint (0xD4C5A9) rather than hyprglass's stock blue-grey, so
    -- the glass catches desert light per CLAUDE.md. The alpha byte is tint
    -- STRENGTH, not transparency.
    tint_color           = 0xD4C5A92E,

    dark = {
        -- adaptive_dim was 0.35 and made every glassed surface read as a dark
        -- slab — the opposite of "glassy". Low dim + real vibrancy lets what
        -- is behind actually come through and stay colourful.
        brightness   = 0.98,
        contrast     = 1.02,
        saturation   = 0.95,
        vibrancy     = 0.30,
        adaptive_dim = 0.12,
    },
})

hg.config({
    default_theme  = "dark",
    default_preset = "nucglass",

    -- Off by default in the plugin. This is what lets the bar and Rofi be glass.
    layers = { enabled = true },
})

-- ---- Layer surfaces ----
--
-- Namespaces CONFIRMED live via `hyprctl layers` on 2026-08-15:
--   nuc-tv-shell-wallpaper  background   (the animated shader plate)
--   nuc-tv-shell-grid       top          (backdrop + content tiles)
--   nuc-tv-shell-bar        overlay      (the selector pill)
--   nuc-tv-shell-taskbar    overlay      (the ws6 dock)
--   rofi                    overlay
--
-- mask_threshold is an ALPHA CUTOFF: pixels below it are left alone. This is
-- the load-bearing setting for the bar, which is a fullscreen surface that is
-- almost entirely transparent with one pill floating in it. Without a
-- threshold the whole screen would be treated as glass.
-- 0.12 was too aggressive and visibly CLIPPED THE TOP OF THE PILL: the pill's
-- upper edge fades out rather than ending hard, so everything above the alpha
-- cutoff was left un-glassed and the capsule looked sliced off. Low enough to
-- keep the whole pill, high enough to ignore the surface's empty area.
hg.layer("nuc-tv-shell-bar",     { mask_threshold = 0.02 })
hg.layer("nuc-tv-shell-taskbar", { mask_threshold = 0.02 })
hg.layer("rofi",                 { mask_threshold = 0.05 })

-- ---- The two surfaces that are on screen WHILE AN APP RUNS (T-060) ----
--
-- nuc-tv-shell-notice   overlay   (the VPN/bluetooth toast)
-- nuc-tv-shell-volume   overlay   (the volume OSD)
--
-- Both were built with a QML `LiquidGlass` and both were wrong for the same
-- reason the PC dock was wrong under T-072: LiquidGlass samples the shell's
-- OWN quarter-scale copy of the wallpaper, never what the compositor drew.
-- Every other LiquidGlass caller gets away with that because they all unmap in
-- `app_running`. These two are deliberately mapped in exactly that state --
-- the toast so a VPN notice is visible while GeForce NOW runs (T-051), the OSD
-- so the volume bar appears over a media player -- so they were the only two
-- that spent their whole working life refracting a wallpaper that was not on
-- screen, and they read as dark slabs over the app. The user: "check glass
-- over apps still showing the desktop bg".
--
-- Same mask_threshold as the bar, and for the same reason: both are large,
-- almost entirely transparent surfaces with one small pill floating in them.
hg.layer("nuc-tv-shell-notice",  { mask_threshold = 0.02 })
hg.layer("nuc-tv-shell-volume",  { mask_threshold = 0.02 })

-- The power menu (T-084) is the third of these, and the most dependent on it:
-- it exists to be used over a running app, so a QML LiquidGlass would refract a
-- wallpaper that is not on screen for its whole working life.
--
-- Same 0.02 threshold, same reason as the bar: a fullscreen, almost entirely
-- transparent surface with one card floating in it. The threshold is what stops
-- the empty area being treated as glass and frosting the whole screen — which is
-- also why PowerMenu.qml deliberately has NO dimming scrim behind its card. If
-- someone adds one, this threshold stops protecting anything.
hg.layer("nuc-tv-shell-power",   { mask_threshold = 0.02 })

-- Explicit excludes. Whitelisting via hg.layer() should already leave these
-- out, but both of these would be actively bad if they ever got glassed —
-- they are fullscreen and opaque, so the effect would frost the whole screen.
hg.layer("nuc-tv-shell-grid",       { exclude = true })
hg.layer("nuc-tv-shell-wallpaper",  { exclude = true })

-- ---- Windows that must NOT be glassed ----
--
-- Glass on a fullscreen video app is wrong twice over: there is nothing behind
-- it to refract, and it puts a per-frame blur pass over 4K video on an iGPU
-- that is already the bottleneck. The fullscreen match is the general net; the
-- class matches catch the same apps before they go fullscreen.
--
-- ⚠ VERIFY, do not assume: HL.WindowRuleSpec in /usr/share/hypr/stubs is
-- autogenerated and documents only `enabled`/`match`/`name`, and this build
-- SILENTLY DROPS unknown rule keys (that is how `fullscreen_state` wasted a
-- session). Confirm these landed with `hyprctl clients -j` and look for the
-- tag on a real window — a clean `hyprctl configerrors` proves nothing here.
hl.window_rule({
    name  = "hyprglass-off-fullscreen",
    match = { fullscreen = true },
    tag   = "+hyprglass_disabled",
})

hl.window_rule({
    name  = "hyprglass-off-media",
    match = { class = "^([Kk]odi.*|chrome-.*|Chromium|chromium.*|google-chrome|steam|steam_app.*|gamescope)$" },
    tag   = "+hyprglass_disabled",
})
