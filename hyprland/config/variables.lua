-- nuc-tv-shell variables — T-006
-- Modelled on CachyOS's default ~/.config/hypr/config/variables.lua pattern.

TERMINAL = "foot" -- per CLAUDE.md / packages.txt (not kitty — kitty isn't in our package list)

-- Monitors (single TV output; multi-monitor vars kept for pattern parity, unused for now)
MONITOR1 = ""
MONITOR2 = ""
MONITOR3 = ""
PRIMARY_MONITOR = MONITOR1

-- Workspaces — see TICKETS.md T-006/T-007 for the canonical order:
--   1 Media (Kodi, Chromium kiosk)
--   2 DJ (Mixxx, Nicotine+)
--   3 Util
--   4 Gaming (Steam)
--   5 Terminal (3-pane AI + user terminal layout, see T-011)
--   6 PC (full desktop mode / escape hatch)
NUM_WPM = 6

WORKSPACE_NAMES = {
    [1] = "Media",
    [2] = "DJ",
    [3] = "Util",
    [4] = "Gaming",
    [5] = "Terminal",
    [6] = "PC",
}
