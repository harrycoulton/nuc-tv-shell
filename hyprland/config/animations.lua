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

-- Workspace switching: pure in-place fade so there is NO horizontal slide lurch.
-- The liquid bubble / glass expansion is handled in-place by the shaders and QML.
hl.animation({ leaf = "workspaces", enabled = true, speed = 6, bezier = "nucOutQuint", style = "fade" })

hl.animation({ leaf = "border",     enabled = false })

-- ---- ON: layer surfaces (Rofi, and Quickshell's own bar/grid) ----
-- `popin 85%` scales up from 85% while fading in, which is the "sexy little
-- animation" this is for — a plain fade reads as a dissolve, the scale is what
-- makes it feel like it arrives. Paired with nucOutBack it overshoots a touch
-- past full size and settles back.
--
-- Out is deliberately FASTER and has no overshoot: an exit that lingers or
-- bounces reads as lag when you are dismissing something.
--
-- ⚠ **`speed` is a DURATION in deciseconds. Higher is SLOWER.** This file said
-- the opposite ("higher is quicker") until T-060, and every "deliberately
-- faster" exit in it was therefore slower than its own entrance — layersOut at
-- 6 was 600ms against layersIn's 360ms. MEASURED, not read off a doc page: at
-- speed 20 the launcher's plate was caught growing 325 -> 471 -> 775 -> 825px
-- across ~1.2s of `grim` frames, which is 2s of animation and not 1/20th of a
-- second. layersOut is 2.4 (240ms) now, i.e. actually faster than the open.
--
-- ⚠ **`windowsIn`/`windowsOut` and `fadeIn`/`fadeOut` above still carry the
-- inverted numbers** (out 7 = 700ms against in 5 = 500ms). They are left alone
-- on purpose: they are a different surface class, `windowsOut` runs while
-- `WindowReveal`'s droplet contracts over a dying window (T-025), and
-- retuning app-close feel is not this ticket. Fix them with a ticket and a
-- look at the TV, not as a drive-by.
hl.animation({ leaf = "layers",    enabled = true, speed = 4,   bezier = "nucOutQuint" })
hl.animation({ leaf = "layersIn",  enabled = true, speed = 3.6, bezier = "nucOutBack", style = "popin 85%" })
hl.animation({ leaf = "layersOut", enabled = true, speed = 2.4, bezier = "nucLinear",  style = "fade" })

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

    -- ---- T-060: make the launcher ARRIVE, like the terminal panes do ----
    --
    -- The user asked for "the animation that terminal has". That one is
    -- `WindowReveal.qml`: a droplet-shaped HOLE grown in a cover the shell
    -- paints over the window. It works only because a Hyprland window sits on
    -- a layer BELOW our grid surface, so we can cover it. **Rofi cannot have
    -- that mechanism.** It is a layer surface on `overlay` created after every
    -- surface we own (confirmed on hardware: `hyprctl layers` puts it last in
    -- level 3), so it draws ON TOP of the shell and there is nothing we can
    -- cover it with.
    --
    -- What transfers is the PRINCIPLE, and it is the important half. GLASS.md:
    -- hyprglass's shader has no time uniform — the material is static and the
    -- "dissolve" is that material painted on a rect whose GEOMETRY is moving,
    -- so the rim's refraction sweeps across whatever is behind it. Rofi is
    -- registered with hyprglass, so animating its geometry gives exactly that
    -- sweep. The compositor can only scale a rectangle rather than open a
    -- circle, but the thing the eye reads — a glass rim travelling outward
    -- over the background — is the same effect from the same shader.
    --
    -- Deeper than the global `layersIn` (85%) so it reads as arriving rather
    -- than settling, and TARGETED so the shell's own bar and grid keep theirs:
    -- those map once at boot, and a deep pop-in there would make the whole
    -- shell lurch onto the screen at startup, which is T-028's problem to have
    -- an opinion about, not this ticket's.
    --
    -- Timing and curve come from the `layersIn` leaf above (nucOutBack, ~360ms
    -- with its overshoot) — the style here only sets how far it travels.
    animation = "popin 35%",
})
