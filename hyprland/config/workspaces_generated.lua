-- ============================================================
-- GENERATED FILE — DO NOT EDIT
-- ============================================================
--
-- Written by system/generate-hyprland-workspaces.sh from
-- quickshell/config.json. Every edit here is lost on the next run.
--
-- To change the workspace order, add a workspace, or move an app to a
-- different page: edit quickshell/config.json and re-run the generator.
--
-- ORDER IS THE ARRAY POSITION in config.json (T-078). The `id` values below
-- are Hyprland workspace numbers ONLY — they carry no ordering, they need
-- not be contiguous, and renumbering them to reorder is exactly the mistake
-- this file exists to make impossible.
--
-- Requires MONITOR1 from config/variables.lua, so it must be required after
-- it — and before config/binds.lua and config/autostart.lua, which consume
-- TERMINAL_WORKSPACE from here.

-- Bar order, top to bottom of config.json's workspaces array.
-- id  key         label        type
--  1   media       Media        grid
--  2   audio       Audio        grid
--  3   gaming      Gaming       grid
--  7   models      models       grid
--  4   util        Util         widgets
--  5   pc          PC           app-launcher
--  6   terminal    Terminal     terminal-layout

NUM_WPM = 7

-- Display names, by Hyprland workspace number. Hyprland itself has no
-- concept of a friendly name on a numbered workspace on this build (see the
-- note that used to live in workspaces.lua); this table is for anything on
-- the Lua side that wants to log or label one. The selector bar gets its
-- labels from config.json directly and never reads this.
WORKSPACE_NAMES = {
    [1] = "Media",
    [2] = "Audio",
    [3] = "Gaming",
    [7] = "models",
    [4] = "Util",
    [5] = "PC",
    [6] = "Terminal",
}

-- Hyprland workspace numbers IN BAR ORDER. Iterate this, never `1, NUM_WPM`:
-- ids are not required to be contiguous or ascending.
WORKSPACE_IDS = { 1, 2, 3, 7, 4, 5, 6 }

-- Stable semantic key -> Hyprland number. Ask by key, never by position.
WORKSPACE_ID_BY_KEY = {
    ["media"] = 1,
    ["audio"] = 2,
    ["gaming"] = 3,
    ["models"] = 7,
    ["util"] = 4,
    ["pc"] = 5,
    ["terminal"] = 6,
}

-- The terminal workspace, for binds.lua's escape-hatch bind and
-- autostart.lua's kitty spawn. Both used to hardcode 6.
TERMINAL_WORKSPACE = 6

-- ---- Persistent workspaces ----
for _, id in ipairs(WORKSPACE_IDS) do
    hl.workspace_rule({
        workspace  = tostring(id),
        monitor    = MONITOR1,
        default    = true,
        persistent = true,
    })
end

-- ---- Padding, terminal workspaces only ----
-- Scoped, NOT global, and the reason is load-bearing: gaps_out would
-- letterbox the tiled Chromium kiosk windows on the media workspaces.
-- Those are --kiosk and do NOT fullscreen on this build (confirmed
-- on-hardware — kiosk came up tiled at 3838x1858), so a global gap would
-- put a visible border around YouTube/Channel 4/Mubi and shrink the
-- picture. gaps_in is halved by Hyprland, so 12 gives a 24px channel.
hl.workspace_rule({ workspace = "6", gaps_in = 12, gaps_out = 20 })

-- ---- Window placement, from each tile's `match` list ----
-- A tile's window lands on the workspace the TILE sits on. This used to be a
-- separate hand-maintained table in windowrules.lua keyed by number, i.e.
-- the same fact stated twice, one of the two positional.
--
-- ⚠ `match.class` and `match.title` are real regexes, NOT Lua patterns. A
-- Lua-style escape (pcsx2%-qt) silently matches nothing and hyprctl
-- configerrors stays clean — verify placement by opening the app, never by
-- the absence of an error.
--
-- ⚠ Unknown window-rule keys are accepted and silently dropped on this
-- build. Only `workspace`, `float` and `center` are proven to work; see
-- windowrules.lua's header for the full list of properties that do nothing.

-- workspace 1 (Media)
hl.window_rule({ match = { class = "^([Kk]odi.*)$" }, workspace = "1" })  -- kodi
hl.window_rule({ match = { class = "^(chrome-www\\.youtube\\.com.*)$" }, workspace = "1" })  -- youtube
hl.window_rule({ match = { class = "^(Chromium|chromium.*|google-chrome)$", title = "^(YouTube.*)$" }, workspace = "1" })  -- youtube
hl.window_rule({ match = { class = "^(chrome-www\\.channel4\\.com.*)$" }, workspace = "1" })  -- channel4
hl.window_rule({ match = { class = "^(Chromium|chromium.*|google-chrome)$", title = "^(Channel 4.*)$" }, workspace = "1" })  -- channel4
hl.window_rule({ match = { class = "^(chrome-mubi\\.com.*)$" }, workspace = "1" })  -- mubi
hl.window_rule({ match = { class = "^(Chromium|chromium.*|google-chrome)$", title = "^(MUBI.*|Mubi.*)$" }, workspace = "1" })  -- mubi

-- workspace 2 (Audio)
hl.window_rule({ match = { class = "^(org\\.mixxx\\.Mixxx|mixxx)$" }, workspace = "2" })  -- mixxx
hl.window_rule({ match = { class = "^(org\\.nicotine_plus\\.Nicotine|nicotine)$" }, workspace = "2" })  -- soulseek

-- workspace 3 (Gaming)
hl.window_rule({ match = { class = "^(steam|steamwebhelper|steam_app.*|gamescope)$" }, workspace = "3" })  -- steam
hl.window_rule({ match = { class = "^(pcsx2-qt.*)$" }, workspace = "3" })  -- pcsx2
hl.window_rule({ match = { class = "^(dolphin-emu.*)$" }, workspace = "3" })  -- dolphin
hl.window_rule({ match = { class = "^([Gg]e[Ff]orce[Nn][Oo][Ww].*)$" }, workspace = "3" })  -- geforcenow
hl.window_rule({ match = { title = "^(GeForce NOW.*)$" }, workspace = "3" })  -- geforcenow
