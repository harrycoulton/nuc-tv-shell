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
hl.config({
    dwindle = {
        force_split = 2,
        preserve_split = true,
        split_width_multiplier = 1.25,
    },
    cursor = {
        no_warps = true,
    },
})
