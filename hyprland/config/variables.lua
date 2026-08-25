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

-- ---- Workspaces ----
--
-- NOT HERE ANY MORE (T-079). NUM_WPM and WORKSPACE_NAMES are generated into
-- config/workspaces_generated.lua from quickshell/config.json, along with
-- WORKSPACE_IDS, WORKSPACE_ID_BY_KEY and TERMINAL_WORKSPACE.
--
-- They lived here as a hand-maintained copy of a list that also existed in
-- config.json, windowrules.lua, autostart.lua and binds.lua. The comment that
-- used to sit at this spot said "All three move together or none do", which is
-- an accurate description of a bug rather than a design. Three of the five
-- copies keyed by NUMBER, so a reorder was a renumber and a missed renumber
-- put windows on the wrong page with no error anywhere. See T-077.
--
-- To change the workspace order or add one: edit quickshell/config.json, then
-- run ./system/generate-hyprland-workspaces.sh.
