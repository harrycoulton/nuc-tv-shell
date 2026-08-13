-- nuc-tv-shell workspace rules — T-006
-- Workspace rules wiki: https://wiki.hypr.land/Configuring/Basics/Workspace-Rules/
-- Order/names per TICKETS.md T-006/T-007: 1 Media, 2 DJ, 3 Util, 4 Gaming, 5 Terminal, 6 PC.
--
-- NOTE: `name` on a numbered workspace_rule is speculative — copied from the
-- hyprlang `workspace = 1, defaultName:Media` pattern, translated to what
-- seems like the equivalent Lua field. NOT yet verified on hardware (config
-- isn't symlinked into ~/.config/hypr live yet). Check `hyprctl workspaces`
-- after the swap — if `name` isn't a real hl.workspace_rule field it'll
-- either error on reload or just get silently ignored; fix here once known.
for i, label in pairs(WORKSPACE_NAMES) do
    hl.workspace_rule({
        workspace  = tostring(i),
        name       = label,
        monitor    = MONITOR1,
        default    = true,
        persistent = true,
    })
end
