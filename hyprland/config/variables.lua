-- nuc-tv-shell variables — T-006
-- Modelled on CachyOS's default ~/.config/hypr/config/variables.lua pattern.

TERMINAL = "kitty --config /home/camelandpigeon/nuc-tv-shell/system/kitty-tv.conf"
-- Switched from foot to kitty 2026-08-13 (user request: "sexier", properly
-- sized for TV/couch viewing). CLAUDE.md permits either ("foot or kitty");
-- kitty was already the machine's pre-existing default terminal and is far
-- easier to theme. See system/kitty-tv.conf for the actual sizing/palette.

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

-- Reordered 2026-08-15 per the user's chosen layout. Gaming 4->3, PC 6->4,
-- Util 3->6; DJ renamed to Audio. Media/Terminal/Dev keep their numbers.
-- These names are display-only on the Hyprland side (Hyprland has no concept
-- of a named numeric workspace here — see workspaces.lua); the selector bar
-- gets its labels from quickshell/config.json, which must stay in step.
WORKSPACE_NAMES = {
    [1] = "Media",
    [2] = "Audio",
    [3] = "Gaming",
    [4] = "PC",
    [5] = "Terminal",
    [6] = "Util",
    [7] = "Dev",
}
