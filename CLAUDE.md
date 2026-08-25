# NUC TV Shell

A TV-style 10-foot UI for an Intel NUC: CachyOS + Hyprland (compositor) +
Quickshell (the actual interface). Arrow-key only, driven from the couch with a
Rii i8 mini keyboard. Aesthetic: **Dune meets Apple Liquid Glass** — desert at
night, where the interactive elements are the rare water.

This file is deliberately short. It is loaded into every session, so it holds
only what is true for *every* task. Everything else is a pointer.

---

## Hard rules

1. **Never run `sudo`, directly or indirectly** — this includes `hyprpm`, which
   shells out to it internally on every invocation. `pam_faillock` on this box
   is deny=3/600s and has already locked the user out of their own login. If a
   step needs privilege, **write the command out and hand it to the user.**
2. **A live Claude Code session may be running on the Terminal workspace right
   now.** Re-running `system/terminal-layout.sh` for real, or restarting
   Quickshell/Hyprland, can kill it. Flag it before you do it.
3. **Never trust your own logging as proof.** Verify the external effect —
   `hyprctl` state, a real file, `nordvpn status`. This project has shipped two
   "verified working" claims that were false because a dispatcher returned `ok`
   while doing nothing.
4. **Quickshell grabs the keyboard system-wide** in SELECTOR/GRID state. An
   ad-hoc `quickshell -p ...` run freezes the physical TV. Background it, cap it
   to a few seconds, kill it after. To escape a stuck grab use
   **`Super+Shift+Escape`** (`quickshell:release`), not `pkill` — pkill throws
   away the whole shell to solve a focus problem.
   - **The grab lives on `taskbarWindow`, not the bar** (T-053), because an
     exclusive layer surface **also captures the POINTER** on this Hyprland —
     no other layer surface gets mouse events while it is held, and the PC dock
     has to be clickable. **Exactly one surface may hold it**; handing it back
     and forth between two silently drops every key. Don't split it again.
5. **One ticket at a time**, and don't improvise architecture. Where `STATE.md`
   records a deviation from a spec doc, the deviation is the decision — follow
   it, don't "fix" it back.
6. **Check Quickshell's API before writing QML.** It is not plain Qt Quick.
   <https://quickshell.outfoxxed.me>
7. **Hyprland here is Lua-configured** (0.56.2), not hyprlang `.conf`. Dispatch
   is `hl.dsp.focus({workspace = N})`. `hyprctl dispatch X` is wrapped as
   `hl.dispatch(X)` and evaluated as Lua, so the classic string form **errors**
   — corrected 2026-08-16, this file previously said it returned `ok` silently:
   - `hyprctl dispatch workspace 5` → `')' expected near '5'` (a syntax error)
   - `hyprctl dispatch exit` → `hl.dispatch: expected a dispatcher` (bare word
     is a nil global). Write `hyprctl dispatch "hl.dsp.exit()"`.
   So read hyprctl's stdout: a bad dispatch says so. What *is* silent is a bad
   **window rule** key — see `windowrules.lua`. Don't conflate the two.

## Where things are

| Path | What |
|---|---|
| `STATE.md` | **Read this second.** Where the project actually is right now. |
| `TICKETS.md` | Open + partial tickets only |
| `docs/GLASS.md` | Glass/shader workstream — read before any shader or transition work |
| `docs/DESIGN.md` | Palette, aesthetic, animation specs, tile/selector design |
| `docs/SYSTEM.md` | Hardware, packages, VPN, Hyprland/Chromium config detail |
| `docs/TICKETS-ARCHIVE.md` | Completed tickets, kept for their verification notes |
| `docs/BACKLOG.md` | T-031..T-042 — deferred and separate-project work |
| `docs/REBOOT-CHECKLIST.md` | What to verify after a reboot, and how to recover hyprglass |
| `~/Projects/kodisetup/inspo/` | Visual reference material (images, clips, Pinterest) |
| `~/Projects/tellybox/` | The OLD Mint/X11 system. Archival reference only. |

Code lives in `hyprland/config/*.lua`, `quickshell/{shell.qml,components,shaders}`,
`system/`, `apps/`, `vpn/`. `hyprland/` is symlinked live to `~/.config/hypr`.

**Animating something the compositor owns** — an app window, a terminal pane —
goes through `components/WindowReveal.qml`. We cannot scale or fade a window on
a layer below ours, but we sit on top of it, so the grid's backdrop COVERS it
and a droplet-shaped hole is grown in the cover. Do not write a second one, and
do not "fix" it into an overlay grown on top of the window: an overlay can be
misaligned with the thing it covers (it once was, by 171px), a hole cannot.

## Workspace order

**Media, Audio, Gaming, Util, PC, Terminal** — six, contiguous, no scratch.

Set 2026-08-20 by T-064, which also **deleted the 3-pane terminal workspace**
and the `dev` key with it. There is exactly one terminal workspace now (id 6,
one kitty from `autostart.lua`). `system/terminal-layout.sh` and
`system/blinking-eye/` are still in the tree but **nothing calls them** — kept
because the user asked to drop that workspace "for now". Don't delete them as
dead code, and don't wire them back up without a ticket.

**`quickshell/config.json` is the single source of truth** (T-079). To reorder,
add a workspace, or move an app to another page: edit that file, then run

    ./system/generate-hyprland-workspaces.sh

which writes `hyprland/config/workspaces_generated.lua` — NUM_WPM,
WORKSPACE_NAMES, WORKSPACE_IDS, WORKSPACE_ID_BY_KEY, TERMINAL_WORKSPACE, the
persistent-workspace rules and the per-app placement rules. **Never hand-edit
that file**; it is a build product. `hyprland/config/workspaces.lua` is gone.

**ORDER IS THE ARRAY POSITION** in `config.json` (T-078). `id` is the Hyprland
workspace number and NOTHING else — stable for the life of a workspace, not
required to be contiguous, ascending or 1-based. **Never renumber ids to
reorder**; that was the old trap and it is what silently desynced the Lua.
Nothing may do arithmetic on an id: use `nav.idForStep()`, `nav.indexForId()`,
`nav.workspaceIdForKey()`.

**Window placement lives on the tile** — each tile's `match` list (Hyprland
regexes, NOT Lua patterns) places its window on whatever workspace the tile sits
on. `windowrules.lua` keeps only placement-independent rules (floats, modals,
suppress-maximize) plus the evidence for every window class.

**QML must never hardcode a workspace id** — branch on the stable `key` via
`nav.isPCWorkspace` and friends, so a reorder needs no QML change.

Verify with `system/testing/test-workspace-order.sh` (nav maths) and
`test-hyprland-config.sh` (loads the Lua under a stub `hl`). Both headless,
both safe with the shell up.

## The UI model

Two layers: a **selector bar** of circular glass icon bubbles across the top, and
a **content grid** of app tiles below. Three nav states, arrow keys mean
different things in each:

```
SELECTOR BAR  ──Down──▶  CONTENT GRID  ──Enter──▶  APP RUNNING
     ◀──Up (from top row)──     ◀──Escape / Home──
```

- **SELECTOR**: Left/Right change workspace (via Hyprland IPC), Down enters grid.
- **GRID**: arrows move between tiles, Up from the top row returns to the bar.
- **APP RUNNING**: Quickshell releases the keyboard grab so the app gets input.

`NavigationController.qml` owns this. `SelectorBar` and `ContentGrid` live in
`shell.qml`, which has **several** layer surfaces — bar, grid, wallpaper,
taskbar, notice, volume — but **only one of them ever holds the keyboard grab**
(see hard rule 4). Keys are caught by `components/NavKeyCatcher.qml`, which is
instantiated on more than one surface and always routes to the same
`nav.handleKeyEvent`, so nothing branches on which surface caught it.
`ContentGrid` is driven by `config.json`'s `workspaces[].tiles`. ⚠ The files
under `quickshell/workspaces/` are **not** all dead stubs, whatever this file
used to say (corrected 2026-08-21, T-060): `UtilWorkspace.qml` is 1,900+ lines
and live, and `TerminalWorkspace.qml` supplies the reveal droplets — both are
instantiated in `ContentGrid.qml`. Only `PCWorkspace.qml` is dead, and it is
dead because rofi replaced it (`visible: false`). **The PC workspace's real UI
is `system/rofi-dune.rasi`**, not QML.

## Two rules the shell keeps re-learning

- **Never unmap a layer surface to hide it.** Go transparent and click-through
  instead. Unmapping churns the compositor (surface create, configure, layer
  re-arrange) at exactly the wrong moment — it broke Kodi's fullscreen
  negotiation once, and it was the PC workspace's switching lag.
- **Nothing on the navigation path may shell out.** `hyprctl`-via-`python3` is
  ~54ms a call here; two of them per arrow press was the "lag between spaces".
  Window lists come from `Hyprland.toplevels` (live, free). The one exception
  is pane GEOMETRY — `lastIpcObject.at/size` is not refreshed when the
  compositor resizes a window — and that is fetched once per terminal-workspace
  arrival, off the critical path.

## Working on this box

- **Never `pkill -f` a pattern that appears in your own command line.** `pkill -f
  'controller-idle.py'` matches the shell running the script that contains that
  string, so it kills itself mid-command and everything after it silently does
  not run — including the restart you were in the middle of. The `[.]` bracket
  trick does NOT save you: it only stops the pattern matching itself, not other
  occurrences of the literal text (a commit message, a heredoc). Get the pid
  first and kill that: `for p in $(ps -eo pid,args | grep 'foo[b]ar' | awk '{print $1}'); do kill $p; done`.
  This has bitten three times in one session.
- **`nav home` and Escape CLOSE EVERY WINDOW on the active workspace.** Both
  route to `returnToBar()`, which calls `closeAppsOnActiveWorkspace()`. Sending
  either while the compositor is on the Terminal workspace kills the kitty your
  own session is running in — and any other agent session sharing it. Move the
  compositor somewhere harmless first (`hyprctl dispatch "hl.dsp.focus({
  workspace = N })"`), and check `hyprctl activeworkspace` rather than the
  shell's `nav dump`: the two can disagree, because a window elsewhere taking
  focus drags the compositor with it while the shell still reports the
  workspace it was asked for.
- **`config.json` is not hot-watched.** Editing it changes nothing until the
  next QML reload, so a value you just set is NOT live and a screenshot taken
  against it is measuring the old one. Touch a `.qml` file to force the reload.
- **`touch` does not reload Quickshell** — it logs "Ignoring file change with
  unchanged content". Edit real content or append a changing comment.
- Live instance: `quickshell list --all`, then
  `/run/user/1000/quickshell/by-id/<id>/log.qslog`. **Only read errors since the
  last `Configuration Loaded`** — the log keeps every prior run's errors and they
  look current.
- Drive it headlessly — address the instance by **id**, not by path:
  ```bash
  ID=$(quickshell list --all | grep -m1 Instance | sed 's/Instance //;s/://')
  quickshell ipc -i "$ID" call nav key left|right|down|escape
  ```
  plus `dump` (state, workspace, open apps, live terminal pane geometry) and
  `soundStatus`. The `-p <path> ipc call` form in the older notes fails with
  "No running instances" — the live shell is started as plain `quickshell`, so
  it is registered under the default config path, not this repo's.
- **A config reload does not re-apply layer-surface CREATION properties.**
  `WlrLayershell.namespace` and `exclusionMode` are read when the surface is
  made; editing them and letting Quickshell hot-reload changes nothing and
  `hyprctl layers` keeps reporting the old values. Restart the shell to test
  them: `pkill -x quickshell; setsid quickshell &` (safe — it does not touch
  the terminals; only `terminal-layout.sh` and a Hyprland restart do).
- `qsb` (shader compiler) is at `/usr/lib/qt6/bin/qsb`, not on PATH. Rebuild
  with `qsb --qt6 -o x.frag.qsb x.frag`. **A running shell keeps a working
  pipeline across reloads, so a broken `.qsb` only shows up on the next cold
  start** — all four committed `.qsb` files were in that state on 2026-08-15
  ("Failed to link shader program: fragment shader input `qt_TexCoord0` ... has
  no matching output") and the whole background rendered black on restart. If
  you touch a shader, restart the shell before believing it.
- `pgrep quickshell` is **not** a health check — a live pid with no layer
  surfaces renders nothing. Check `hyprctl layers | grep nuc-tv-shell-bar`.
- `grim` takes ~250ms, too slow to catch a 500ms transition reliably. Burst 5–6
  captures, or stretch the duration while testing. `grim -c` includes the
  cursor, which is how you confirm where a pointer test actually landed.
- **To test input for real, use `system/testing/vinput.py`** (virtual mouse and
  keyboard over `/dev/uinput`, no sudo — the user has an ACL). `nav key` IPC
  bypasses the Wayland input path and passes even when nothing reaches the
  shell; vinput goes through libinput like the Rii does. It found three bugs
  under T-053 that all looked like one. Read its docstring — it already handles
  pointer acceleration and the ~2s device enumeration delay.
- **The qslog dedupes identical lines.** Counting `RII-KEY-DETECTED` is not a
  reliable "did this key arrive" test for repeated presses of the same key —
  five Lefts log once. Assert on the effect, not the count.
