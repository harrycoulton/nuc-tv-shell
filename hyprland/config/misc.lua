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
        -- This drives workspace 5's whole layout, so the value is load-bearing.
        -- The two splits are NOT measured against the full screen — the bar
        -- reserves Theme.barDimmedBottom (~179px at 1440p, ~268px at 4K) on
        -- terminal workspaces, and that comes off the height BOTH splits see:
        --   split 1 (screen-w x (screen-h - reserved)): still comfortably
        --     wide, goes left/right for any sane multiplier.
        --   split 2 (half-w x (screen-h - reserved)): at 1440p this is
        --     ~1280 x ~1259 — width and height are nearly EQUAL, so the
        --     threshold has to clear ~1.02 or it tips back into side-by-side.
        -- 1.0 was tuned against the OLD math (full 1440 height, no
        -- reservation subtracted, giving a threshold of ~0.889) — verified
        -- on-hardware 2026-08-15 that with the reservation actually in play,
        -- 1.0 sits just BELOW the real threshold and workspace 5 comes out as
        -- three equal columns again, same failure as the original 0.85 bug.
        -- 1.1 clears it with margin at 1440p (1259*1.1=1385 > 1280) and still
        -- holds at 4K (1892*1.1=2081 > 1920), while staying well under the
        -- ~2.0 ceiling the first split needs to keep going left/right.
        split_width_multiplier = 1.1,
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
