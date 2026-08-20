-- nuc-tv-shell workspace rules — T-006
-- Workspace rules wiki: https://wiki.hypr.land/Configuring/Basics/Workspace-Rules/
-- Order/names per variables.lua (T-064): 1 Media, 2 Audio, 3 Gaming, 4 Util, 5 PC, 6 Terminal.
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

-- ---- Padding on the terminal workspace only (2026-08-15) ----
-- The user asked for the terminal panes to be softened and separated: a few px
-- of padding around each so they read as distinct glass panels floating on the
-- animated background, rather than one edge-to-edge wall of text. Rounding is
-- global (see decorations.lua); the gaps are scoped HERE, deliberately.
--
-- Why scoped rather than global: gaps_out would letterbox the tiled Chromium
-- kiosk windows on the media workspaces. Those are `--kiosk` and do NOT
-- fullscreen on this build (confirmed on-hardware — kiosk came up tiled at
-- 3838x1858), so a global gap would put a visible border around YouTube/Ch4/
-- Mubi and shrink the picture. Kodi and Steam Big Picture are genuinely
-- fullscreen and would be unaffected either way, but the kiosks are the
-- reason this is not a global setting.
--
-- `gaps_in` and `gaps_out` ARE valid hl.workspace_rule fields on this build —
-- they are enumerated in /usr/share/hypr/stubs/hl.meta.lua's
-- HL.WorkspaceRuleSpec, unlike the window-rule properties that silently drop.
-- Verified live via `hyprctl workspacerules`.
--
-- gaps_in is halved by Hyprland (it is the gap per-edge between neighbours, so
-- two adjacent panes give 2x this), hence 12 -> a 24px channel between panes.
-- 20px gaps_out leaves breathing room for the hyprglass rim / bevel to catch the background.
-- One workspace now, not two: the 3-pane ws5 went under T-064 and the ws7
-- scratch became ws6. Kept as a loop so restoring a second terminal
-- workspace is a one-word change.
for _, ws in ipairs({ "6" }) do
    hl.workspace_rule({
        workspace = ws,
        gaps_in   = 12,
        gaps_out  = 20,
    })
end
