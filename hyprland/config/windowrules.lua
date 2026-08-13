-- nuc-tv-shell window rules — T-007
-- Maps apps to their designated workspaces per CLAUDE.md architecture:
--   Workspace 1: Media (Kodi, Chromium kiosk YouTube/Channel 4/Mubi)
--   Workspace 2: DJ (Mixxx, Nicotine+)
--   Workspace 4: Gaming (Steam, Steam Big Picture, games)
--   Workspace 5: Terminal (handled via terminal-layout.sh)
--   Workspace 6: PC (Apps & desktop mode, normal tiling/floating)

------------------------------------------
-- Workspace 1: Media
------------------------------------------
-- Kodi
hl.window_rule({
    match = { class = "^([Kk]odi.*)$" },
    workspace = "1",
})

-- Chromium kiosk web apps (YouTube TV, Channel 4, Mubi)
hl.window_rule({
    match = { class = "^(chrome-www\\.youtube\\.com.*|chrome-www\\.channel4\\.com.*|chrome-mubi\\.com.*)$" },
    workspace = "1",
    fullscreen_state = 2,
})

-- Fallback match for Chromium kiosk by window title
hl.window_rule({
    match = {
        class = "^(Chromium|chromium.*|google-chrome)$",
        title = "^(YouTube.*|Channel 4.*|MUBI.*|Mubi.*)$",
    },
    workspace = "1",
    fullscreen_state = 2,
})

------------------------------------------
-- Workspace 2: DJ
------------------------------------------
-- Mixxx (DJ mixing software)
hl.window_rule({
    match = { class = "^(org\\.mixxx\\.Mixxx|mixxx)$" },
    workspace = "2",
})

-- Nicotine+ (Soulseek client)
hl.window_rule({
    match = { class = "^(org\\.nicotine_plus\\.Nicotine|nicotine)$" },
    workspace = "2",
})

------------------------------------------
-- Workspace 4: Gaming
------------------------------------------
-- Steam / Games / Gamescope
local gamingApps = "^(steam|steamwebhelper|steam_app.*|gamescope)$"

hl.window_rule({
    match = { class = gamingApps },
    workspace = "4",
})

-- Float Steam auxiliary popups / friends / settings
hl.window_rule({
    match = { class = "^(steam)$", title = "^(Friends List|Launching\\.{3}|Settings|Steam - News.*)$" },
    float = true,
    center = true,
})

------------------------------------------
-- Global Dialogs & Modals
------------------------------------------
-- Float common modal dialogues
local modalMatches = {
    { title = "^(Open|Authentication Required|Add Folder.*|Choose Files|Save As|Confirm.*|File Operation Progress)$" },
    { initial_title = "^(Open File|Choose music library directory)$" },
    { class = "^([Xx]dg-desktop-portal-gtk|polkit.*|gcr-prompter)$" },
    { class = "^(.*dialog.*)$" },
    { title = "^(.*dialog.*)$" },
    { class = "^(hyprland-share-picker)$" },
}

for _, m in ipairs(modalMatches) do
    hl.window_rule({ match = m, float = true, center = true })
end

-- Suppress maximize events
hl.window_rule({
    name = "suppress-maximize-events",
    match = { class = ".*" },
    suppress_event = "maximize",
})
