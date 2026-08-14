-- nuc-tv-shell look & feel — T-006
-- TV fullscreen feel: zero gaps, minimal borders, no wasted pixels.
-- Full glass/blur material treatment is Quickshell + hyprglass territory
-- (later visual tickets), not this base config.

hl.config({
    general = {
        gaps_in    = 0,
        gaps_out   = 0,
        border_size = 1,
        col = {
            active_border   = "rgba(ece7dcaa)",
            inactive_border = "rgba(00000000)",
        },
    },
    decoration = {
        rounding         = 0,
        active_opacity   = 1.0,
        inactive_opacity = 1.0,
        fullscreen_opacity = 1.0,
    },
})
