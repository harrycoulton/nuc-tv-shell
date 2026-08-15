-- nuc-tv-shell animations — T-006, extended 2026-08-15 for the Rofi open animation.
--
-- ---- Why this is native Hyprland and NOT hyprpm/hyprfx ----
-- The launcher animation was originally assumed to need hyprfx (a plugin, so
-- hyprpm, so sudo — blocked, see the no-sudo rule). It does not. Rofi is a
-- LAYER SURFACE, and Hyprland animates layer surfaces natively through the
-- `layersIn`/`layersOut` leaves. hyprfx would only be needed for WINDOW
-- open/close effects (the smoke dissolve), which is a separate, later ticket.
--
-- ---- The real API, and where it is documented ----
-- `hl.animation` / `hl.curve` are `fun(...)` in /usr/share/hypr/stubs/hl.meta.lua
-- — i.e. the stub documents NOTHING about their argument shape, which on this
-- build is the usual precursor to a silent no-op. The actual call shape is
-- demonstrated in Hyprland's own shipped example config at
-- /usr/share/hypr/hyprland.lua (lines ~136-162). Copy from there, not from the
-- classic hyprlang `animation = name, 1, 5, curve` docs, which do not apply.
--
-- ---- Scope: layers only, deliberately ----
-- `animations.enabled` was false here and window animations stay OFF. That is
-- not caution for its own sake — animating window open/resize is the same
-- class of behaviour behind the Kodi black-screen bug (a window being resized
-- mid-negotiation while it asks for fullscreen), which cost most of a session
-- to find. Layer surfaces are Quickshell's bar/grid and Rofi. None of them
-- negotiate fullscreen, so animating them carries none of that risk.
--
-- Cost on the Iris Plus 640 is a brief fade/scale on one surface, only while
-- the launcher opens or closes. Nothing animates at rest.

hl.config({
    animations = {
        enabled = true,
    },
})

-- Curves. `easeOutBack` overshoots slightly and settles — CLAUDE.md's "water
-- with real physics (wobble, splash, settle), but FAST", expressed as a bezier
-- rather than a spring so the overshoot amount is explicit and tunable.
hl.curve("nucOutQuint", { type = "bezier", points = { {0.23, 1},    {0.32, 1}    } })
hl.curve("nucLinear",   { type = "bezier", points = { {0, 0},       {1, 1}       } })
hl.curve("nucOutBack",  { type = "bezier", points = { {0.34, 1.36}, {0.64, 1}    } })

-- Parent leaf. Children inherit from this, so everything below is an explicit
-- opt-in or opt-out rather than a default.
hl.animation({ leaf = "global", enabled = true, speed = 6, bezier = "nucOutQuint" })

-- ---- Windows and workspaces (2026-08-15: partly ON) ----
--
-- These were all off for the reason in the header — animating a window while
-- it negotiates its size is the bug class behind the Kodi black screen. That
-- reasoning still holds for RESIZE (`windows`), which is the leaf that
-- interpolates a mapped window's geometry, so it stays off.
--
-- In/out are a different thing, and the distinction is the whole safety
-- argument here: an open/close animation is a RENDERER-SIDE transform. The
-- window is given its final logical size immediately and only its drawn
-- output is scaled during the animation, so the client is never told a
-- different size and never has to renegotiate. The Kodi black screen came from
-- the opposite thing — the bar's exclusive zone changing the window's real
-- geometry after it had mapped, which Kodi's Wayland surface never recovered
-- from. `windows` (resize) is that mechanism; `windowsIn`/`windowsOut` are not.
--
-- If Kodi ever black-screens on launch again, this is still the first thing to
-- switch off to rule out — set both to false and relaunch.
hl.animation({ leaf = "windows",    enabled = false })
hl.animation({ leaf = "windowsIn",  enabled = true, speed = 5,   bezier = "nucOutBack",  style = "popin 88%" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 7,   bezier = "nucLinear",   style = "popin 92%" })
hl.animation({ leaf = "fadeIn",     enabled = true, speed = 5,   bezier = "nucOutQuint" })
hl.animation({ leaf = "fadeOut",    enabled = true, speed = 7,   bezier = "nucLinear" })

-- Workspace switching. NOTE this only moves real WINDOWS — the selector bar and
-- the tile grid are layer surfaces, which belong to the monitor rather than to
-- a workspace and so are untouched by this. Switching between the tile
-- workspaces (Media/Audio/Gaming) animates nothing here; that transition is
-- Quickshell's job and lives in ContentGrid.qml's enterPhase. What this DOES
-- cover is moving on and off the terminal workspaces, where real windows exist.
--
-- slidefade rather than plain slide: a full-width slide of a 2560px terminal
-- across an iGPU reads as a lurch, the fade takes the weight out of it.
hl.animation({ leaf = "workspaces", enabled = true, speed = 5, bezier = "nucOutQuint", style = "slidefade 12%" })

hl.animation({ leaf = "border",     enabled = false })

-- ---- ON: layer surfaces (Rofi, and Quickshell's own bar/grid) ----
-- `popin 85%` scales up from 85% while fading in, which is the "sexy little
-- animation" this is for — a plain fade reads as a dissolve, the scale is what
-- makes it feel like it arrives. Paired with nucOutBack it overshoots a touch
-- past full size and settles back.
--
-- Out is deliberately FASTER and has no overshoot: an exit that lingers or
-- bounces reads as lag when you are dismissing something. speed here is a
-- divisor-ish "how long" knob — higher is quicker.
hl.animation({ leaf = "layers",    enabled = true, speed = 4,   bezier = "nucOutQuint" })
hl.animation({ leaf = "layersIn",  enabled = true, speed = 3.6, bezier = "nucOutBack", style = "popin 85%" })
hl.animation({ leaf = "layersOut", enabled = true, speed = 6,   bezier = "nucLinear",  style = "fade" })

-- Cross-fade of layer surface contents, separate from the popin above.
hl.animation({ leaf = "fadeLayersIn",  enabled = true, speed = 4, bezier = "nucOutQuint" })
hl.animation({ leaf = "fadeLayersOut", enabled = true, speed = 6, bezier = "nucLinear" })

-- ---- Rofi: blur what is behind it ----
-- Namespace CONFIRMED live on-hardware 2026-08-15 by launching Rofi and
-- reading `hyprctl layers` — it is exactly "rofi", no suffix or pid in it.
--
-- This is what makes the launcher read as glass over the animated background
-- rather than a flat panel sitting on it, and it is the one piece of the
-- CLAUDE.md "liquid glass" material that IS achievable without hyprglass:
-- blur behind a LAYER surface is compositor-side, so unlike Quickshell's own
-- tiles (a Wayland client, which genuinely cannot blur what is behind it) this
-- one is free.
hl.layer_rule({
    name  = "rofi-glass",
    match = { namespace = "^(rofi)$" },
    blur  = true,
})
