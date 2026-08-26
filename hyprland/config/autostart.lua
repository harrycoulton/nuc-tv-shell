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

    -- Without this the Rii's power key suspends the box before the shell ever
    -- sees it: logind opens the sleep button itself and acts on it whatever the
    -- compositor binds (T-084). Holds a systemd inhibitor for the life of the
    -- session — no root, and the key reverts to a plain suspend key if this is
    -- not running, rather than going dead. See the script.
    hl.exec_cmd("/home/camelandpigeon/nuc-tv-shell/system/power-key-inhibit.sh")

    hl.exec_cmd("/home/camelandpigeon/nuc-tv-shell/vpn/nord-monitor.sh")

    -- Drops a bluetooth controller once no gaming app is open and the pad
    -- itself has been untouched for 2 minutes (T-065). It reads the pad's own
    -- /dev/input/eventN, because libinput does not handle joysticks and the
    -- compositor's idle timer therefore cannot see a gamepad at all — see the
    -- script's header before reaching for ext-idle-notify here.
    hl.exec_cmd("/home/camelandpigeon/nuc-tv-shell/system/controller-idle.py")

    -- The Terminal workspace gets its single kitty here, on every Hyprland
    -- start, so it is always there to fall back on — `Super+6` reaches it even
    -- when Quickshell is the thing that is broken (see binds.lua).
    --
    -- Uses hl.dispatch(hl.dsp.exec_cmd(...)) rather than the top-level
    -- hl.exec_cmd(cmd, rules) form — that one's `rules` table shape isn't
    -- demonstrated anywhere in this Hyprland build's own example configs,
    -- whereas the "[workspace N silent] cmd" bracket syntax is confirmed
    -- working on-hardware.
    --
    -- The old ws5 3-pane layout that used to be built here as well is GONE
    -- (T-064). `system/terminal-layout.sh` still exists but nothing calls it.
    -- TERMINAL_WORKSPACE, not a literal 6 (T-079) — it comes from
    -- config/workspaces_generated.lua, which is generated from config.json, so
    -- moving the terminal workspace no longer needs an edit here. Guarded: a
    -- config with no terminal-layout workspace is legal, and "[workspace nil
    -- silent]" would spawn the terminal on whatever is focused instead.
    if TERMINAL_WORKSPACE then
        hl.dispatch(hl.dsp.exec_cmd("[workspace " .. TERMINAL_WORKSPACE
                                    .. " silent] " .. TERMINAL
                                    .. " --title nuc-terminal"))
    end
end)
