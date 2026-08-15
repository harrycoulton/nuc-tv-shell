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
            active_border   = "rgba(d4c5a9aa)",
            inactive_border = "rgba(00000000)",
        },
    },
    decoration = {
        -- Soft corners on every window (2026-08-15). Hyprland does not round
        -- FULLSCREEN windows, so this is automatically a no-op for Kodi
        -- (`kodi -fs`) and Steam Big Picture — it shapes the tiled windows,
        -- which in practice means the terminal panes and the kiosk browsers.
        --
        -- Note this is in real output pixels, not the skin's authored-at-4K
        -- scale: Hyprland knows nothing about Theme.s(). 18 reads as a clear
        -- soft corner at the current 1440p without going full pill.
        rounding         = 18,
        active_opacity   = 1.0,
        inactive_opacity = 1.0,
        fullscreen_opacity = 1.0,
        -- Blur samples whatever is rendered behind the window, INCLUDING
        -- background-layer surfaces — which is why this only started doing
        -- anything visible once shell.qml grew its WlrLayer.Background
        -- wallpaper. Paired with kitty's background_opacity it is what makes
        -- the terminal panes read as frosted glass over the animated plate.
        --
        -- This is compositor-side, so unlike Quickshell's own tiles (a Wayland
        -- client, which genuinely cannot blur what is behind it and still
        -- needs hyprglass) this glass is real.
        blur = {
            enabled = true,
            size    = 8,
            passes  = 2,
        },
    },
})
