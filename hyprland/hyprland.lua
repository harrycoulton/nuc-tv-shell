-- nuc-tv-shell — Hyprland entrypoint
-- Confirmed on-hardware: Hyprland 0.56.2 on this machine uses native Lua
-- config, not the old Hyprlang .conf format CLAUDE.md's examples were
-- written against. Modular pattern follows CachyOS's default
-- ~/.config/hypr/ layout.

require("config.variables")
require("config.monitors")
require("config.inputs")
require("config.decorations")
require("config.animations")
require("config.misc")
require("config.binds")
require("config.autostart")
require("config.workspaces")
require("config.windowrules")
-- Last: hyprglass's rules tag windows that earlier rules have already matched,
-- and its layer whitelist needs the shell's namespaces to already be known.
require("config.hyprglass")
