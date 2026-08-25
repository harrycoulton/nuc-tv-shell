#!/usr/bin/env bash
# test-hyprland-config.sh — load the whole Hyprland Lua config under a stub
# `hl` API, OUTSIDE the compositor, and report what it would install.
#
#   ./system/testing/test-hyprland-config.sh
#
# ---- Why ----
# hyprland/ is symlinked live to ~/.config/hypr, so a config that throws is a
# config the box boots into. `lua -e loadfile` only proves it PARSES; it does
# not catch a nil global, a bad table index, or a require() ordering mistake —
# and T-079 introduced exactly that risk by moving TERMINAL_WORKSPACE into a
# generated file that binds.lua and autostart.lua consume.
#
# This executes every file in hyprland.lua's real require order against a stub
# that records calls instead of performing them, so an ordering error surfaces
# here rather than on the TV.
#
# It also prints the workspace and placement rules it would install, which is
# the readable diff when config.json changes.
#
# ---- What this does NOT prove ----
# That Hyprland accepts the rules. Unknown window-rule keys are silently
# dropped by this build (see windowrules.lua) and this stub cannot know which
# keys are real. Landing an actual window on an actual workspace is the only
# proof of placement — CLAUDE.md hard rule 3.
#
# Touches nothing: no hyprctl, no reload, no files written.
set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
command -v lua >/dev/null 2>&1 || { echo "SKIP: no lua binary" >&2; exit 0; }

lua - "$REPO" <<'LUA'
local repo = ...
package.path = repo .. "/hyprland/?.lua;" .. repo .. "/hyprland/?/init.lua;" .. package.path

local calls = { workspace_rule = {}, window_rule = {}, bind = {}, exec = {} }

-- Auto-stub: any hl.anything.anything is indexable and callable, and returns
-- another stub, so the config can chain freely without us modelling the API.
local function stub(name)
    local t = {}
    setmetatable(t, {
        __index = function(_, k) return stub(name .. "." .. k) end,
        __call  = function(_, ...)
            local a = ...
            -- Hyprland invokes the callback passed to hl.on("hyprland.start",
            -- ...) at startup, so the stub must too — otherwise everything in
            -- autostart.lua is never executed and this harness silently tests
            -- an empty block. Found the hard way: the terminal-spawn assertion
            -- failed against a config that was actually correct.
            for _, arg in ipairs({...}) do
                if type(arg) == "function" then
                    local ok, err = pcall(arg)
                    if not ok then
                        io.stderr:write("FAIL: callback passed to " .. name ..
                                        " raised: " .. tostring(err) .. "\n")
                        os.exit(1)
                    end
                end
            end
            if name == "hl.workspace_rule" then
                calls.workspace_rule[#calls.workspace_rule + 1] = a
            elseif name == "hl.window_rule" then
                calls.window_rule[#calls.window_rule + 1] = a
            elseif name == "hl.bind" then
                calls.bind[#calls.bind + 1] = a
            elseif name:match("exec_cmd$") then
                calls.exec[#calls.exec + 1] = (type(a) == "string" and a or "<table>")
            end
            return stub(name .. "()")
        end,
        __tostring = function() return name end,
        __concat = function(x, y)
            return (type(x) == "string" and x or "<stub>") ..
                   (type(y) == "string" and y or "<stub>")
        end,
    })
    return t
end
hl = stub("hl")

local ok, err = pcall(function() require("hyprland") end)
if not ok then
    io.stderr:write("FAIL: hyprland config raised: " .. tostring(err) .. "\n")
    os.exit(1)
end

-- ---- Report ----
print("globals from the generated file:")
print(string.format("  NUM_WPM            = %s", tostring(NUM_WPM)))
print(string.format("  TERMINAL_WORKSPACE = %s", tostring(TERMINAL_WORKSPACE)))
io.write("  WORKSPACE_IDS      = ")
for i, v in ipairs(WORKSPACE_IDS or {}) do io.write(v, i < #WORKSPACE_IDS and ", " or "\n") end
io.write("  bar order          = ")
for i, id in ipairs(WORKSPACE_IDS or {}) do
    io.write(string.format("%s(%d)", WORKSPACE_NAMES[id] or "?", id))
    io.write(i < #WORKSPACE_IDS and "  " or "\n")
end

print(string.format("\nworkspace rules: %d", #calls.workspace_rule))
for _, r in ipairs(calls.workspace_rule) do
    local extra = ""
    if r.gaps_in or r.gaps_out then
        extra = string.format("  gaps_in=%s gaps_out=%s", tostring(r.gaps_in), tostring(r.gaps_out))
    end
    print(string.format("  ws %-3s persistent=%-5s default=%-5s%s",
        tostring(r.workspace), tostring(r.persistent), tostring(r.default), extra))
end

local placed, other = {}, 0
for _, r in ipairs(calls.window_rule) do
    if r.workspace then placed[#placed + 1] = r else other = other + 1 end
end
print(string.format("\nwindow rules: %d placement, %d other", #placed, other))
for _, r in ipairs(placed) do
    local m = r.match or {}
    print(string.format("  -> ws %-3s class=%-46s title=%s",
        tostring(r.workspace), tostring(m.class or "-"), tostring(m.title or "-")))
end

print(string.format("\nbinds: %d, exec_cmd: %d", #calls.bind, #calls.exec))
for _, c in ipairs(calls.exec) do
    if c:match("workspace") then print("  " .. c) end
end

-- ---- Assertions ----
local fails = 0
local function check(label, cond)
    print((cond and "PASS  " or "FAIL  ") .. label)
    if not cond then fails = fails + 1 end
end
print("")
check("the config loaded without raising", true)
check("NUM_WPM matches WORKSPACE_IDS", NUM_WPM == #(WORKSPACE_IDS or {}))
check("every workspace got a persistent rule", (function()
    local seen = {}
    for _, r in ipairs(calls.workspace_rule) do
        if r.persistent then seen[tostring(r.workspace)] = true end
    end
    for _, id in ipairs(WORKSPACE_IDS or {}) do
        if not seen[tostring(id)] then return false end
    end
    return true
end)())
check("every placement rule targets a real workspace", (function()
    local valid = {}
    for _, id in ipairs(WORKSPACE_IDS or {}) do valid[tostring(id)] = true end
    for _, r in ipairs(placed) do
        if not valid[tostring(r.workspace)] then
            io.stderr:write("  bad target: " .. tostring(r.workspace) .. "\n")
            return false
        end
    end
    return true
end)())
check("TERMINAL_WORKSPACE is a real workspace", (function()
    if TERMINAL_WORKSPACE == nil then return true end
    for _, id in ipairs(WORKSPACE_IDS or {}) do
        if id == TERMINAL_WORKSPACE then return true end
    end
    return false
end)())
check("the terminal is spawned onto TERMINAL_WORKSPACE", (function()
    if TERMINAL_WORKSPACE == nil then return true end
    for _, c in ipairs(calls.exec) do
        if c:match("%[workspace " .. TERMINAL_WORKSPACE .. " silent%]") then return true end
    end
    return false
end)())

print(fails == 0 and "\nALL PASS" or ("\n" .. fails .. " FAILURE(S)"))
os.exit(fails == 0 and 0 or 1)
LUA
