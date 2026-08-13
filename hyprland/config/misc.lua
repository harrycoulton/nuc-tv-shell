-- nuc-tv-shell misc/layout config
-- dwindle.force_split = 2 forces new windows to always split into the
-- right/bottom slot, keeping the originally-focused window in its existing
-- left/top position. Needed for system/terminal-layout.sh's workspace 5
-- 3-pane layout to be deterministic — confirmed on-hardware that the
-- compiled-in default (0, "follow mouse position") is nondeterministic and
-- put the first-launched ("left/AI") terminal on the right instead.
hl.config({
    dwindle = {
        force_split = 2,
        preserve_split = true,
    },
})
