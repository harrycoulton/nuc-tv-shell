-- nuc-tv-shell — Hyprland entrypoint
-- Confirmed on-hardware: Hyprland 0.56.2 on this machine uses native Lua
-- config, not the old Hyprlang .conf format CLAUDE.md's examples were
-- written against. Modular pattern follows CachyOS's default
-- ~/.config/hypr/ layout.

require("config.variables")
-- Generated from quickshell/config.json by
-- system/generate-hyprland-workspaces.sh (T-079). Defines NUM_WPM,
-- WORKSPACE_NAMES, WORKSPACE_IDS, WORKSPACE_ID_BY_KEY and TERMINAL_WORKSPACE,
-- and installs the persistent-workspace and window-placement rules.
--
-- Position matters in both directions: it needs MONITOR1 from variables above,
-- and binds/autostart below need TERMINAL_WORKSPACE from it. It replaces the
-- old config.workspaces, which was hand-maintained and had to be kept in step
-- with config.json by hand.
require("config.workspaces_generated")
require("config.monitors")
require("config.inputs")
require("config.decorations")
require("config.animations")
require("config.misc")
require("config.binds")
require("config.autostart")
require("config.windowrules")
-- Last: hyprglass's rules tag windows that earlier rules have already matched,
-- and its layer whitelist needs the shell's namespaces to already be known.
require("config.hyprglass")
