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
-- Class confirmed live on-hardware 2026-08-14 via `hyprctl clients`:
-- class == initialClass == "Kodi" (exact, native Wayland, not XWayland).
-- fullscreen_state added because Kodi's own `-fs` flag is racy here: observed
-- tiling at 3838x1858 under the Quickshell bar on one launch and correctly
-- fullscreen on the next. The rule makes it deterministic rather than relying
-- on Kodi winning the race against the compositor mapping the window.
hl.window_rule({
    match = { class = "^([Kk]odi.*)$" },
    workspace = "1",
    fullscreen_state = 2,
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
-- Class inferred from /usr/share/applications/org.mixxx.Mixxx.desktop, NOT yet
-- confirmed against a live window — needs `hyprctl clients` while Mixxx runs.
hl.window_rule({
    match = { class = "^(org\\.mixxx\\.Mixxx|mixxx)$" },
    workspace = "2",
})

-- Fullscreen only the Mixxx *main* window. Scoped by title on purpose: Mixxx's
-- Preferences/dialog windows share the same app_id, and a fullscreened
-- preferences pane would be unusable from the couch.
hl.window_rule({
    match = { class = "^(org\\.mixxx\\.Mixxx|mixxx)$", title = "^([Mm]ixxx.*)$" },
    workspace = "2",
    fullscreen_state = 2,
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

-- Fullscreen Big Picture and actual games, but deliberately NOT the broad
-- `gamingApps` set: that also matches `steamwebhelper`, which backs Steam's
-- popups/overlays. Fullscreening those would fight the float rule below and
-- leave a floating-but-fullscreen window. Targeted matches only.
hl.window_rule({
    match = { class = "^(steam)$", title = "^(Steam Big Picture Mode)$" },
    workspace = "4",
    fullscreen_state = 2,
})

hl.window_rule({
    match = { class = "^(steam_app.*|gamescope)$" },
    workspace = "4",
    fullscreen_state = 2,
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
