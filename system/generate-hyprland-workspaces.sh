#!/usr/bin/env bash
# generate-hyprland-workspaces.sh — T-079. quickshell/config.json is the single
# source of truth for the workspace list; this turns it into the Hyprland half.
#
#   ./system/generate-hyprland-workspaces.sh           regenerate
#   ./system/generate-hyprland-workspaces.sh --check    exit 1 if out of date
#
# Writes hyprland/config/workspaces_generated.lua and NOTHING else. That file is
# a build product — edit config.json, not it.
#
# ---- Why this exists ----
# The workspace list used to live in five places (config.json, variables.lua's
# NUM_WPM + WORKSPACE_NAMES, windowrules.lua's per-app workspace numbers,
# autostart.lua's terminal spawn, binds.lua's Super+N) and three of them keyed
# by NUMBER. So reordering meant renumbering, and a renumber that missed one
# file did not fail — the window just opened on the wrong page, silently.
# variables.lua's own comment said "All three move together or none do". That
# comment was the bug. See T-077.
#
# ---- What is deliberately NOT generated ----
# windowrules.lua keeps everything that is not workspace placement: the Steam
# popup floats, the modal dialog list, suppress-maximize. It also keeps a lot of
# hard-won commentary about which rule properties silently do nothing on this
# build (fullscreen_state and friends), which must not be lost to a generator.
#
# ---- Determinism ----
# No timestamps, no hostnames, sorted where order is not semantic. Running this
# twice on an unchanged config produces a byte-identical file, so `git diff`
# stays empty and --check is meaningful.
set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CONFIG="$REPO/quickshell/config.json"
OUT="$REPO/hyprland/config/workspaces_generated.lua"
CHECK=0
[ "${1:-}" = "--check" ] && CHECK=1

[ -r "$CONFIG" ] || { echo "FAIL: cannot read $CONFIG" >&2; exit 1; }

TMP="$(mktemp)"
trap 'rm -f "$TMP"' EXIT

python3 - "$CONFIG" "$TMP" <<'PY'
import io, json, sys

cfg_path, out_path = sys.argv[1], sys.argv[2]
try:
    cfg = json.load(io.open(cfg_path, encoding="utf-8"))
except Exception as e:
    sys.exit("FAIL: %s is not valid JSON: %s" % (cfg_path, e))

ws = cfg.get("workspaces") or []
if not ws:
    sys.exit("FAIL: config.json has no workspaces — refusing to generate an "
             "empty workspace config, that would leave the box with no pages.")

ids = [w.get("id") for w in ws]
for i, w in zip(ids, ws):
    if not isinstance(i, int) or i < 1:
        sys.exit("FAIL: workspace %r has a bad id %r — ids must be positive "
                 "integers (they are Hyprland workspace numbers)." % (w.get("key"), i))
if len(set(ids)) != len(ids):
    dupes = sorted({i for i in ids if ids.count(i) > 1})
    sys.exit("FAIL: duplicate workspace id(s) %s. Two workspaces cannot share a "
             "Hyprland number; windows would land on whichever matched first." % dupes)
keys = [w.get("key") for w in ws]
if len(set(keys)) != len(keys):
    dupes = sorted({k for k in keys if keys.count(k) > 1})
    sys.exit("FAIL: duplicate workspace key(s) %s. workspaceIdForKey() returns "
             "the first match, so the second would be unreachable by key." % dupes)

def lua_str(s):
    """A Lua double-quoted string. The regexes carry backslashes (\\. for a
    literal dot) and those must survive into the Lua source, so backslash is
    escaped first, then the quote."""
    return '"' + str(s).replace("\\", "\\\\").replace('"', '\\"') + '"'

L = []
w = L.append

w("-- ============================================================")
w("-- GENERATED FILE — DO NOT EDIT")
w("-- ============================================================")
w("--")
w("-- Written by system/generate-hyprland-workspaces.sh from")
w("-- quickshell/config.json. Every edit here is lost on the next run.")
w("--")
w("-- To change the workspace order, add a workspace, or move an app to a")
w("-- different page: edit quickshell/config.json and re-run the generator.")
w("--")
w("-- ORDER IS THE ARRAY POSITION in config.json (T-078). The `id` values below")
w("-- are Hyprland workspace numbers ONLY — they carry no ordering, they need")
w("-- not be contiguous, and renumbering them to reorder is exactly the mistake")
w("-- this file exists to make impossible.")
w("--")
w("-- Requires MONITOR1 from config/variables.lua, so it must be required after")
w("-- it — and before config/binds.lua and config/autostart.lua, which consume")
w("-- TERMINAL_WORKSPACE from here.")
w("")

w("-- Bar order, top to bottom of config.json's workspaces array.")
w("-- id  key         label        type")
for e in ws:
    w("--  %-3s %-11s %-12s %s" % (e.get("id"), e.get("key"), e.get("label"), e.get("type")))
w("")

w("NUM_WPM = %d" % len(ws))
w("")
w("-- Display names, by Hyprland workspace number. Hyprland itself has no")
w("-- concept of a friendly name on a numbered workspace on this build (see the")
w("-- note that used to live in workspaces.lua); this table is for anything on")
w("-- the Lua side that wants to log or label one. The selector bar gets its")
w("-- labels from config.json directly and never reads this.")
w("WORKSPACE_NAMES = {")
for e in ws:
    w("    [%d] = %s," % (e["id"], lua_str(e.get("label", e.get("key", "")))))
w("}")
w("")
w("-- Hyprland workspace numbers IN BAR ORDER. Iterate this, never `1, NUM_WPM`:")
w("-- ids are not required to be contiguous or ascending.")
w("WORKSPACE_IDS = { %s }" % ", ".join(str(e["id"]) for e in ws))
w("")
w("-- Stable semantic key -> Hyprland number. Ask by key, never by position.")
w("WORKSPACE_ID_BY_KEY = {")
for e in ws:
    w("    [%s] = %d," % (lua_str(e.get("key", "")), e["id"]))
w("}")
w("")

terminals = [e for e in ws if e.get("type") == "terminal-layout"]
if terminals:
    w("-- The terminal workspace, for binds.lua's escape-hatch bind and")
    w("-- autostart.lua's kitty spawn. Both used to hardcode 6.")
    w("TERMINAL_WORKSPACE = %d" % terminals[0]["id"])
else:
    w("-- No terminal-layout workspace configured. binds.lua and autostart.lua")
    w("-- must both tolerate this being nil.")
    w("TERMINAL_WORKSPACE = nil")
w("")

w("-- ---- Persistent workspaces ----")
w("for _, id in ipairs(WORKSPACE_IDS) do")
w("    hl.workspace_rule({")
w("        workspace  = tostring(id),")
w("        monitor    = MONITOR1,")
w("        default    = true,")
w("        persistent = true,")
w("    })")
w("end")
w("")

if terminals:
    w("-- ---- Padding, terminal workspaces only ----")
    w("-- Scoped, NOT global, and the reason is load-bearing: gaps_out would")
    w("-- letterbox the tiled Chromium kiosk windows on the media workspaces.")
    w("-- Those are --kiosk and do NOT fullscreen on this build (confirmed")
    w("-- on-hardware — kiosk came up tiled at 3838x1858), so a global gap would")
    w("-- put a visible border around YouTube/Channel 4/Mubi and shrink the")
    w("-- picture. gaps_in is halved by Hyprland, so 12 gives a 24px channel.")
    for e in terminals:
        w("hl.workspace_rule({ workspace = %s, gaps_in = 12, gaps_out = 20 })"
          % lua_str(str(e["id"])))
    w("")

w("-- ---- Window placement, from each tile's `match` list ----")
w("-- A tile's window lands on the workspace the TILE sits on. This used to be a")
w("-- separate hand-maintained table in windowrules.lua keyed by number, i.e.")
w("-- the same fact stated twice, one of the two positional.")
w("--")
w("-- ⚠ `match.class` and `match.title` are real regexes, NOT Lua patterns. A")
w("-- Lua-style escape (pcsx2%-qt) silently matches nothing and hyprctl")
w("-- configerrors stays clean — verify placement by opening the app, never by")
w("-- the absence of an error.")
w("--")
w("-- ⚠ Unknown window-rule keys are accepted and silently dropped on this")
w("-- build. Only `workspace`, `float` and `center` are proven to work; see")
w("-- windowrules.lua's header for the full list of properties that do nothing.")
w("")

nrules = 0
for e in ws:
    tiles = [t for t in (e.get("tiles") or []) if t.get("match")]
    if not tiles:
        continue
    w("-- workspace %d (%s)" % (e["id"], e.get("label", e.get("key"))))
    for t in tiles:
        m_list = t["match"]
        if isinstance(m_list, dict):
            m_list = [m_list]
        for m in m_list:
            fields = ", ".join("%s = %s" % (k, lua_str(v)) for k, v in sorted(m.items()))
            w("hl.window_rule({ match = { %s }, workspace = %s })  -- %s"
              % (fields, lua_str(str(e["id"])), t.get("id", "")))
            nrules += 1
    w("")

if nrules == 0:
    w("-- No tile in config.json carries a `match` list, so nothing is placed by")
    w("-- class here. Windows will land on whichever workspace launched them.")
    w("")

io.open(out_path, "w", encoding="utf-8").write("\n".join(L).rstrip("\n") + "\n")
print("generated %d workspace(s), %d window rule(s)" % (len(ws), nrules), file=sys.stderr)
PY
rc=$?
[ $rc -eq 0 ] || exit $rc

# Syntax-check before it can reach the compositor. `lua -p` parses without
# executing, so the undefined `hl` global here is fine — it is only referenced,
# never called, at parse time.
if command -v lua >/dev/null 2>&1; then
    if ! lua -e "assert(loadfile('$TMP'))" 2>&1; then
        echo "FAIL: generated Lua does not parse — not installing it." >&2
        exit 1
    fi
else
    echo "WARN: no lua binary; skipping the syntax check." >&2
fi

if [ "$CHECK" = "1" ]; then
    if [ -r "$OUT" ] && cmp -s "$TMP" "$OUT"; then
        echo "up to date: $OUT"
        exit 0
    fi
    echo "OUT OF DATE: $OUT does not match config.json — run $0" >&2
    exit 1
fi

# Only touch the real file if it would actually change, so an unchanged config
# does not churn the mtime and set the Hyprland watcher off for nothing.
if [ -r "$OUT" ] && cmp -s "$TMP" "$OUT"; then
    echo "unchanged: $OUT"
    exit 0
fi
cp "$TMP" "$OUT"
echo "wrote: $OUT"
