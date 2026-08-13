-- nuc-tv-shell keybinds — T-006
--
-- KEY PRINCIPLE (CLAUDE.md): NO modifier+arrow keybindings. Arrow keys stay
-- bare everywhere — Quickshell (SELECTOR/GRID state) or the focused app owns
-- them. Do not add Super+arrow window-focus binds here, unlike the CachyOS
-- default config this was modelled on.
--
-- Workspace switching is meant to be driven by Quickshell via
-- `hyprctl dispatch workspace X`, not user keybinds — but Quickshell doesn't
-- exist yet (T-009+). These Super+1..6 binds are a TEMPORARY dev harness so
-- workspaces are reachable/testable before then. Remove in T-020.

local mainMod = "SUPER"

-- Dev-only workspace switching (temporary — remove in T-020)
for i = 1, NUM_WPM do
    hl.bind(mainMod .. " + " .. i, hl.dsp.focus({ workspace = i }))
end

-- Workspace 7 ("dev") — separate from the T-020-removal loop above; this
-- one stays until the ws7 scratch workspace itself is removed (see
-- workspaces.lua). Not reachable via Quickshell nav (Left/Right clamps to
-- 1-6), so this bind is the only way in/out.
hl.bind(mainMod .. " + 7", hl.dsp.focus({ workspace = 7 }))

-- Core window management
hl.bind(mainMod .. " + Q", hl.dsp.window.close())

-- Launcher
hl.bind(mainMod .. " + Return", hl.dsp.exec_cmd(TERMINAL))
