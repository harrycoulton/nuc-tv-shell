-- nuc-tv-shell autostart — T-006/T-009
-- Quickshell now has a real (if minimal) shell.qml as of T-009.
-- ~/.config/quickshell symlinks to this repo's quickshell/ dir, so plain
-- `quickshell` resolves shell.qml via its default config path.

hl.on("hyprland.start", function()
    hl.exec_cmd("quickshell")
    hl.exec_cmd("/home/camelandpigeon/nuc-tv-shell/vpn/nord-monitor.sh")

    -- Workspace 7 ("dev") — TEMPORARY scratch workspace, see workspaces.lua.
    -- Spawns a single terminal there on every Hyprland start so it survives
    -- restarts. Uses hl.dispatch(hl.dsp.exec_cmd(...)) rather than the
    -- top-level hl.exec_cmd(cmd, rules) form — that one's `rules` table
    -- shape isn't demonstrated anywhere in this Hyprland build's own
    -- example configs, whereas the "[workspace N silent] cmd" bracket
    -- syntax via hl.dsp.exec_cmd is already confirmed working on-hardware
    -- (see terminal-layout.sh). Remove alongside the rest of the ws7 block
    -- (workspaces.lua rule + binds.lua Super+7) when done with it.
    hl.dispatch(hl.dsp.exec_cmd("[workspace 7 silent] " .. TERMINAL .. " --title nuc-dev-terminal"))
end)
