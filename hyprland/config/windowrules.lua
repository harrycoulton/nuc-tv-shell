-- nuc-tv-shell window rules — T-006 placeholder, real rules land in T-007
--
-- T-007 needs each app launched manually with `hyprctl clients` to confirm
-- actual class/title strings before writing real match rules — don't guess
-- them here. CLAUDE.md's example rules (old Hyprlang format) to translate
-- once confirmed:
--   kodi        -> workspace 1 (Media), fullscreen
--   mixxx       -> workspace 2 (DJ), fullscreen
--   nicotine    -> workspace 2 (DJ), fullscreen
--   steam       -> workspace 4 (Gaming), fullscreen
--   chromium --kiosk (YouTube/Channel4/Mubi) -> workspace 1 (Media), fullscreen, match by title/--app class

-- Dev/operator convenience (not part of any TICKETS.md spec — user-requested
-- directly): any foot terminal titled "agent-watch" snaps to the right half
-- of the screen, so background work (builds, long commands) can be tailed
-- live in a visible window instead of only reported after the fact.
hl.window_rule({
    match  = { class = "^(foot)$", title = "^(agent-watch)$" },
    float  = true,
    size   = { "monitor_w*0.5", "monitor_h" },
    move   = { "monitor_w*0.5", "0" },
})
