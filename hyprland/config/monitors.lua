-- nuc-tv-shell monitor config — T-006
-- Monitor wiki: https://wiki.hypr.land/Configuring/Basics/Monitors/
--
-- CLAUDE.md/TICKETS.md assumed 1080p. Confirmed on-hardware (2026-08-13, TV
-- attached to DP-1) that the actual panel is a Samsung 4K TV, 3840x2160.
--
-- "preferred" resolves to 3840x2160@30 on this TV, NOT 60 — its EDID's
-- preferred-mode flag is 30Hz even though 3840x2160@60 is a listed available
-- mode. Requesting @60 explicitly gets accepted by Hyprland config-wise but
-- the DRM backend still commits @30 in practice (aquamarine log shows no
-- error, just silently keeps 30Hz) — strong signature of a per-HDMI-port
-- bandwidth cap. Samsung TVs commonly gate this behind a per-input
-- "HDMI UHD Color" toggle (Settings -> General -> External Device Manager)
-- that defaults OFF. Needs that toggled on the TV's remote before @60 will
-- actually land — not something fixable from this side. Leaving the mode
-- pinned to @60 below since it's correct regardless and will just start
-- working once the TV side allows it.
--
-- STILL AT 30Hz as of 2026-08-14 — re-confirmed via `hyprctl monitors`
-- (committed mode: 3840x2160@30.00000). The TV-side toggle has not been done.
-- Bandwidth maths backs the theory: HDMI 1.4 tops out at 10.2 Gbps, which is
-- 4K@30 8-bit and no more. Every >30Hz 4K mode in availableModes (including
-- 3840x2160@50 and 4096x2160@60) is EDID-advertised by the *panel* but
-- unreachable through the *port* until "HDMI UHD Color" flips it to HDMI 2.0.
--
-- FALLBACK WORTH CONSIDERING if the toggle stays off: 1920x1080@60 is
-- available and reachable over HDMI 1.4. For a 10-foot UI, 60Hz at 1080p is
-- very likely a better experience than 30Hz at 4K — cursor, animations and
-- the whole Quickshell layer are motion-heavy and 30Hz is visibly juddery at
-- couch distance, whereas 1080p upscaled on a 4K panel is hard to tell apart
-- from native at 2-3m. Not switched unilaterally: it's a visible-quality
-- tradeoff that's the user's call, and it needs an on-TV A/B to settle.
hl.monitor({
    output   = MONITOR1,
    mode     = "3840x2160@60",
    position = "auto",
    scale    = "auto",
})
