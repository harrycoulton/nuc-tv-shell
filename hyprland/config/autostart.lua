-- nuc-tv-shell autostart — T-006/T-009
-- Quickshell now has a real (if minimal) shell.qml as of T-009.
-- ~/.config/quickshell symlinks to this repo's quickshell/ dir, so plain
-- `quickshell` resolves shell.qml via its default config path.

hl.on("hyprland.start", function()
    -- hyprglass does NOT survive a compositor restart on its own — hyprpm
    -- records "enabled" but nothing acts on that record at boot, so without
    -- this the plugin is gone after every restart and the shell silently drops
    -- back to Quickshell-side fake glass. Caught on 2026-08-16, hours after
    -- the repo had recorded hyprglass as live. Uses `hyprctl plugin load`, NOT
    -- hyprpm — hyprpm needs sudo and this must never. See the script.
    hl.exec_cmd("/home/camelandpigeon/nuc-tv-shell/system/load-hyprglass.sh")

    hl.exec_cmd("quickshell")

    -- Quickshell can survive a monitor hotplug as a live process with no
    -- layer surfaces at all ("There are no outputs - creating placeholder
    -- screen"), leaving the TV with no bar and no way for the user to
    -- recover from the couch. The watchdog spots that specific state and
    -- restarts it. See system/quickshell-watchdog.sh for the full write-up.
    hl.exec_cmd("/home/camelandpigeon/nuc-tv-shell/system/quickshell-watchdog.sh")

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

    -- Workspace 5's 3-pane terminal layout, built at BOOT so it is already
    -- there rather than being launched by pressing Down on that page (user's
    -- call, 2026-08-15).
    --
    -- Deliberately here and NOT in NavigationController's workspace-sync: the
    -- script finishes by dispatching focus to the AI pane, which is right on
    -- the Down path (that enters app_running, where the terminal owns the
    -- keyboard) but steals Quickshell's exclusive grab if it runs on mere
    -- arrival at the workspace. Doing it once at startup means the focus
    -- churn happens before anyone is navigating, and arriving at ws5 later
    -- runs no script at all.
    --
    -- Still idempotent, and Down still calls it, so a pane the user closes is
    -- rebuilt the next time they enter the workspace.
    hl.exec_cmd("/home/camelandpigeon/nuc-tv-shell/system/terminal-layout.sh")
end)
