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

-- Workspaces — the canonical order. Six, contiguous, no scratch workspace.
--   1 Media    (Kodi, Chromium kiosks)
--   2 Audio    (Mixxx, Nicotine+)
--   3 Gaming   (Steam, PCSX2, Dolphin, GeForce NOW)
--   4 Util     (settings menu, no windows of its own)
--   5 PC       (full desktop mode / escape hatch)
--   6 Terminal (a single kitty — see autostart.lua)
NUM_WPM = 6

-- Reordered 2026-08-20 (T-064): Util 6->4, PC 4->5, and the old 3-pane
-- Terminal workspace at 5 was REMOVED outright. The ws7 "dev" scratch took
-- its key and its place at the end, so `dev` no longer exists as a workspace
-- or as a key — nothing may branch on it.
--
-- These names are display-only on the Hyprland side (Hyprland has no concept
-- of a named numeric workspace here — see workspaces.lua); the selector bar
-- gets its labels from quickshell/config.json, which must stay in step, as
-- must windowrules.lua. All three move together or none do.
WORKSPACE_NAMES = {
    [1] = "Media",
    [2] = "Audio",
    [3] = "Gaming",
    [4] = "Util",
    [5] = "PC",
    [6] = "Terminal",
}
