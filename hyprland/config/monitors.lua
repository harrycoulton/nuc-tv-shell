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
hl.monitor({
    output   = MONITOR1,
    mode     = "3840x2160@60",
    position = "auto",
    scale    = "auto",
})
