-- nuc-tv-shell keybinds — T-006
--
-- KEY PRINCIPLE (CLAUDE.md): NO modifier+arrow keybindings. Arrow keys stay
-- bare everywhere — Quickshell (SELECTOR/GRID state) or the focused app owns
-- them. Do not add Super+arrow window-focus binds here, unlike the CachyOS
-- default config this was modelled on.
--
-- Workspace switching is driven by Quickshell, not by user keybinds. The
-- Super+1..6 dev harness that used to live here was removed in T-020
-- (2026-08-16) now that the selector bar is the real way around.
--
-- ---- If the shell is broken, you are not locked out ----
--
-- Removing those binds means the ONLY way to a given workspace is through
-- Quickshell, so it is worth writing down the way back when Quickshell is the
-- thing that is wrong:
--
--   Super+Shift+Escape   hands the exclusive keyboard grab back to Hyprland
--                        without killing the shell (see the bottom of this file)
--   Super+6              the Terminal workspace, which always has a terminal
--   Super+Return         a fresh terminal wherever you are
--
-- and from any terminal, `hyprctl dispatch "hl.dsp.focus({workspace = N})"`
-- reaches anything. Super+6 is deliberately kept for exactly this reason: it
-- lands on the one workspace that always has a shell on it, so a broken
-- Quickshell can never leave the user with nowhere to type.

local mainMod = "SUPER"

-- The terminal workspace — separate from the T-020-removal loop above.
-- Quickshell CAN reach this one (unlike the old ws7 scratch it replaced,
-- T-064), so this is no longer the only way in — it is the way in when the
-- shell is the thing that is broken. Keep it.
--
-- TERMINAL_WORKSPACE comes from config/workspaces_generated.lua (T-079). It was
-- a literal 6 here, and the bind key is still Super+6 deliberately: the digit is
-- muscle memory for the escape hatch and is NOT required to equal the workspace
-- number. If the terminal workspace moves, this bind follows it without the
-- keystroke changing.
--
-- Guarded because a config.json with no terminal-layout workspace is a legal
-- config, and hl.dsp.focus({workspace = nil}) would be a startup error.
if TERMINAL_WORKSPACE then
    hl.bind(mainMod .. " + 6", hl.dsp.focus({ workspace = TERMINAL_WORKSPACE }))
end

-- Core window management
hl.bind(mainMod .. " + Q", hl.dsp.window.close())

-- Launchers
hl.bind(mainMod .. " + Return", hl.dsp.exec_cmd(TERMINAL))
hl.bind(mainMod .. " + D", hl.dsp.exec_cmd("/home/camelandpigeon/nuc-tv-shell/system/app-launcher.sh"))

-- Refocus Quickshell SelectorBar from anywhere (Rii i8 cluster buttons & keyboard shortcuts)
local focusKeys = {
    "XF86HomePage",
    "Home",
    "XF86WWW",
    "XF86Explorer",
    "XF86Search",
    "XF86Mail",
    "XF86Tools",
    "XF86MyComputer",
    "XF86Favorites",
    "XF86Back",
    "XF86Forward",
    "XF86Shop",
    "XF86Calculator",
}

for _, key in ipairs(focusKeys) do
    hl.bind(key, hl.dsp.global("quickshell:focusbar"), { locked = true })
    hl.bind(mainMod .. " + " .. key, hl.dsp.global("quickshell:focusbar"), { locked = true })
end

-- Keyboard combinations:
hl.bind(mainMod .. " + Space", hl.dsp.global("quickshell:focusbar"))
hl.bind(mainMod .. " + Escape", hl.dsp.global("quickshell:focusbar"))
hl.bind(mainMod .. " + H", hl.dsp.global("quickshell:focusbar"))
hl.bind(mainMod .. " + BackSpace", hl.dsp.global("quickshell:focusbar"))

-- Escape hatch: hand the exclusive keyboard grab back to Hyprland WITHOUT
-- killing Quickshell.
--
-- Every bind above takes focus *into* the bar. Until this existed there was no
-- bind that gave it up, so the only documented way out of a stuck grab was
-- `pkill quickshell` — throwing away the entire shell to solve a focus problem.
-- Super+Shift+Escape releases it; any focusbar bind above takes it back.
--
-- `locked = true` so it still works with an input inhibitor / lockscreen active,
-- which is exactly when being unable to release the grab would hurt most.
-- `pkill -x quickshell` remains the last resort for a genuinely hung process,
-- since a hung event loop cannot handle this shortcut either.
hl.bind(mainMod .. " + SHIFT + Escape", hl.dsp.global("quickshell:release"), { locked = true })

-- Live reload Quickshell
hl.bind(mainMod .. " + SHIFT + R", hl.dsp.exec_cmd("touch /home/camelandpigeon/nuc-tv-shell/quickshell/shell.qml"))

-- Volume keys (Rii i8 and keyboard) — locked so they work even while
-- Quickshell holds an exclusive keyboard grab; repeating so continuous press repeats.
hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("/home/camelandpigeon/nuc-tv-shell/system/volume-step.sh up"),   { locked = true, repeating = true })
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("/home/camelandpigeon/nuc-tv-shell/system/volume-step.sh down"), { locked = true, repeating = true })
hl.bind("XF86AudioMute",        hl.dsp.exec_cmd("/home/camelandpigeon/nuc-tv-shell/system/volume-step.sh mute"), { locked = true })
