-- nuc-tv-shell fullscreen enforcement — T-007
--
-- WHY THIS FILE EXISTS
-- --------------------
-- Fullscreen CANNOT be set from a window rule on this build (Hyprland 0.56.2,
-- Lua config). Eight spellings were tested on-hardware and every one was
-- silently ignored with clean `hyprctl configerrors` — see the header of
-- windowrules.lua for the full list. `workspace`/`float`/`center` work; there
-- is simply no fullscreen rule property.
--
-- App launch flags cover some of it (`kodi -fs`, `steam -bigpicture`,
-- `mixxx --full-screen`) but NOT all of it. Chromium's `--kiosk` was assumed to
-- be enough and is not: verified 2026-08-14, a `--kiosk` YouTube TV window came
-- up tiled at 3838x1858 under the bar, i.e. losing 300px of a 4K panel, with
-- Hyprland reporting `fullscreen: 0`.
--
-- What DOES work is the dispatcher, confirmed live on that same window:
-- focusing it and running `hl.dsp.window.fullscreen()` took it straight to
-- `fullscreen: 2`, `3840x2160`. So fullscreen is applied here, on the
-- `window.open` event, rather than declaratively.

-- Matched against `win.class` with Lua patterns (NOT the regex syntax used by
-- window rules' `match` — different matcher, so `%.` escapes rather than `\\.`).
local FULLSCREEN_PATTERNS = {
    "^[Kk]odi",                     -- belt-and-braces; `kodi -fs` usually wins first
    "^chrome%-www%.youtube%.com",   -- YouTube TV kiosk
    "^chrome%-www%.channel4%.com",  -- Channel 4 kiosk
    "^chrome%-mubi%.com",           -- Mubi kiosk
    "^org%.mixxx%.Mixxx$",          -- Mixxx MAIN window only — anchored on purpose,
                                    -- its dialogs use lowercase class "mixxx"
}

local function should_fullscreen(win)
    if not win or not win.class then return false end

    -- Never touch floating windows. This is the guard that keeps setup wizards
    -- and modals usable: Nicotine+'s "Setup Assistant" and Mixxx's "Choose music
    -- library directory" share their parent's class, and fullscreening a first-run
    -- dialog would strand the user with no way to complete it from the couch.
    if win.floating then return false end

    -- Already fullscreen (e.g. `kodi -fs` won the race) — leave it alone rather
    -- than toggling it back off.
    if win.fullscreen and win.fullscreen ~= 0 then return false end

    for _, pattern in ipairs(FULLSCREEN_PATTERNS) do
        if win.class:match(pattern) then return true end
    end

    return false
end

hl.on("window.open", function(win)
    if should_fullscreen(win) then
        hl.dispatch(hl.dsp.window.fullscreen(win))
    end
end)
