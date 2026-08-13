-- nuc-tv-shell workspace rules — T-006
-- Workspace rules wiki: https://wiki.hypr.land/Configuring/Basics/Workspace-Rules/
-- Order/names per TICKETS.md T-006/T-007: 1 Media, 2 DJ, 3 Util, 4 Gaming, 5 Terminal, 6 PC.
--
-- CONFIRMED on-hardware via `hyprctl configerrors`: `name` is NOT a valid
-- hl.workspace_rule field on this Hyprland/Lua build (was a speculative
-- port of the old hyprlang `defaultName:` pattern — wrong). Hyprland itself
-- has no concept of a friendly name on a numbered workspace here; the only
-- native alternative is addressing the workspace AS "name:Media" etc.
-- instead of a number, which would break the numeric Super+1-6 dev binds.
-- Resolution: keep workspaces purely numeric in Hyprland. Friendly names
-- (WORKSPACE_NAMES in variables.lua) are a Quickshell-side concern — the
-- selector bar reads that table to label bubbles; Hyprland never needs to
-- know the names at all.
for i = 1, NUM_WPM do
    hl.workspace_rule({
        workspace  = tostring(i),
        monitor    = MONITOR1,
        default    = true,
        persistent = true,
    })
end

-- Workspace 7 ("dev") — TEMPORARY scratch workspace for live testing during
-- development (added 2026-08-13, e.g. for the dwindle split-direction fix).
-- NOT part of the product's 6-workspace system: outside NUM_WPM's loop, no
-- entry in WORKSPACE_NAMES, and Quickshell's NavigationController doesn't
-- know it exists (its workspace-sync guard is hardcoded to 1-6, so this
-- workspace stays purely a raw Hyprland/kitty escape hatch — no selector
-- bar, no grid, reached only via the Super+7 bind in binds.lua). Kept
-- persistent so it survives switching away/back like the others.
-- Remove this rule (+ the Super+7 bind + the autostart spawn below) when
-- the project no longer needs a scratch workspace.
hl.workspace_rule({
    workspace  = "7",
    monitor    = MONITOR1,
    default    = true,
    persistent = true,
})
