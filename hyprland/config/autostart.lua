-- nuc-tv-shell autostart — T-006/T-009
-- Quickshell now has a real (if minimal) shell.qml as of T-009.
-- ~/.config/quickshell symlinks to this repo's quickshell/ dir, so plain
-- `quickshell` resolves shell.qml via its default config path.

hl.on("hyprland.start", function()
    hl.exec_cmd("quickshell")
end)
