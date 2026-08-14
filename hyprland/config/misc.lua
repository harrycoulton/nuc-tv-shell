-- nuc-tv-shell misc/layout config
-- dwindle.force_split = 2 forces new windows to always split into the
-- right/bottom slot, keeping the originally-focused window in its existing
-- left/top position. Needed for system/terminal-layout.sh's workspace 5
-- 3-pane layout to be deterministic — confirmed on-hardware that the
-- compiled-in default (0, "follow mouse position") is nondeterministic and
-- put the first-launched ("left/AI") terminal on the right instead.
--
-- cursor.no_warps = true stops Hyprland snapping the mouse cursor to the
-- center of a window whenever it gets keyboard-focused via a dispatcher
-- (e.g. NavigationController's ws6 taskbar hl.dsp.focus({window=...}) calls)
-- — per user request 2026-08-13, clicking a taskbar pill should only change
-- which window has focus, not yank the pointer somewhere else.
-- misc.* kills Hyprland's built-in blue swirl wallpaper and paints the bare
-- desktop in the shell's own near-black (Theme.bg, #070807) instead.
--
-- This became visible when the selector bar stopped being an opaque strip and
-- became a floating pill (2026-08-14). On the terminal workspaces the bar still
-- reserves its height so the panes tile below it, but the bar itself is now
-- transparent — and with nothing of ours drawn behind it, what showed through
-- was Hyprland's default wallpaper: bright blue, completely at odds with the
-- bone-on-near-black palette.
--
-- Setting the background colour rather than drawing an opaque backdrop in the
-- shell is the better fix: it also covers every other moment bare desktop is
-- visible (workspace switches, an app closing, a window failing to map), which
-- on a TV appliance should never flash blue.
hl.config({
    dwindle = {
        force_split = 2,
        preserve_split = true,
        -- Controls when dwindle splits side-by-side instead of top/bottom: it
        -- goes side-by-side while `width > height * multiplier`.
        --
        -- This drives workspace 5's whole layout, so the value is load-bearing:
        --   split 1 (2560x1440): 2560 > 1440*m for any m < 1.78 -> left/right ✓
        --   split 2 (1280x1440): needs 1280 <= 1440*m, i.e. m >= 0.889 -> top/bottom
        -- so anything in [0.889, 1.78) gives left-half + stacked right quarters.
        -- 1.0 sits in the middle of that window and holds at 1080p, 1440p and 4K
        -- alike (the ratios are identical at every 16:9 resolution).
        --
        -- It was 0.85, which is below 0.889, so the second split ALSO went
        -- side-by-side and workspace 5 came out as three equal columns. That
        -- value was tuned while the bar still reserved ~280px of height, which
        -- changed the ratio the second split was measured against; when the
        -- exclusive zone went to 0 the panes re-tiled and the mistuning showed.
        split_width_multiplier = 1.0,
    },
    cursor = {
        no_warps = true,
    },
    misc = {
        force_default_wallpaper = 0,
        disable_hyprland_logo = true,
        disable_splash_rendering = true,
        background_color = "rgb(070807)",
    },
})
