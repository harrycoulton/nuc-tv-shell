# UX Issues — TV Shell

Running list of user-experience bugs, kept separate from TICKETS.md (which
tracks features). These are things that are built but behave wrongly from the
couch.

**Format**: newest first. Each entry says what you SEE, what actually causes it,
and how it was verified — not just "fixed".

---

## Open

_(nothing currently open — add here as you find them)_

---

## Fixed

### UX-004 — The dock's minimize button ate windows
**Reported**: 2026-08-14 — a live `agy` session vanished off the screen with no
way to get it back. Found on the `special:minimized` workspace, still running.

**What you saw**: press `━` on a dock pill and the window disappears for good.
Nothing in the shell ever shows it again; `hyprctl clients` is the only place it
still exists.

**Cause — two separate bugs, both real:**

1. **`special:*` workspaces are a one-way trip on this build.** A window parked
   there cannot be focused again, so it cannot be moved back:
   - `hl.dsp.focus({window = 'address:...'})` silently refuses it (focus history
     unchanged, dispatcher still returns `ok`)
   - `hl.dsp.workspace.toggle_special` ignores every *table* argument and only
     toggles `special:special`. It takes a **positional** name —
     `toggle_special('minimized')` — and even with the workspace shown on the
     monitor, focus still will not go to a window on it
   - `hl.dsp.workspace.change_id` refuses: *"cannot change id of workspace with
     a managed id"*
   - The only handle left is `hl.dsp.focus({last = true})`, which works only
     while it happens to be the previously-focused window

2. **Focus and move in two separate `hyprctl dispatch` calls moves the WRONG
   window.** `hl.dsp.window.move` ignores any target and acts on the focused
   window; between two calls, focus can snap back on its own. This bit for real
   during the fix — a "focus the parked window, then move it" pair moved the
   *visible terminal* to another workspace instead.

**Fix**:
- Minimized windows park on **workspace 99** — a normal, still-addressable
  workspace outside the 1-7 range the selector bar uses. Never a special one.
- Every targeted move is a **single Lua expression** sent in one dispatch:
  focus, re-read `hl.get_active_window()`, and refuse to move at all unless the
  focused window is the one that was asked for. A wrong focus is now a no-op
  instead of a displaced window.
- The dock grew a **minimized tray** (dim italic pills, click to restore) —
  minimize without a way back should never have shipped.

**Verified on hardware**: round-tripped a throwaway window ws7 → shelf → ws7 and
back, with the view staying on ws7 for the minimize (`silent = true` plus an
explicit focus-restore). A bogus address exits non-zero and moves nothing.
Screenshot of the dock shows the live pill and the parked pill side by side.
The stranded `agy` session was recovered alive to workspace 6.

---

### UX-005 — The dock listed the previous workspace's windows
**Found**: 2026-08-14, while verifying UX-004.

**What you saw**: switch to workspace 6 and the dock still shows what was open
on the workspace you came from.

**Cause**: `syncWorkspace()` "recounted" with
`activeWorkspaceWindowCount = countWindowsOnActiveWorkspace()` — but that
function just returns `openApps.length`, i.e. it re-read the same stale list it
was supposed to be refreshing. Nothing re-ran the window query on a workspace
change, because a switch fires no open/close event.

**Fix**: `syncWorkspace()` calls `refreshOpenApps()`, which re-lists for the new
workspace and updates the count when the result lands.

**Verified**: switched to ws6 with one window on it — log went from
`ws7 window count = 1` (stale) to `ws6 window count = 1`, and the dock redrew
with the right pill.

---

### UX-003 — BBC iPlayer 403s on some NordVPN servers (external, recurring)
**Reported**: 2026-08-14 — "Kodi is throwing the 403 client error again".

**Not a shell or Kodi bug.** `plugin.video.iplayerwww` calls BBC's mediaselector
and BBC replies 403 with a body that says exactly why:

```json
{"result":"geolocation"}
```

The VPN was genuinely UK at the time (`nordvpn status` = United Kingdom #2012,
London; `ipinfo.io` = 185.216.146.184, GB, London). BBC blocks known commercial
VPN/datacentre ranges regardless of what country the IP nominally sits in, so a
UK IP is not sufficient — that *particular server* was blacklisted.

**Confirmed it is per-server, not per-provider.** Same request, same moment:

| Server | Exit IP | BBC mediaselector |
|---|---|---|
| uk2012 | 195.206.183.181 | 403 `geolocation` |
| uk1911 | 77.75.120.131 | media returned |
| uk1999 | 195.206.183.250 | media returned |
| uk2039 | 109.70.144.149 | media returned |

All four mediasets (`pc`, `iptv-all`, `web-vod-full-pc-h264`,
`mobile-tablet-main`) failed on the bad server, so it is not a deprecated
endpoint either.

**Workaround**: `nordvpn connect United_Kingdom` to get a different exit, then
retry. Expect this to recur — BBC re-blocks ranges continuously.

**Quick diagnostic** (no Kodi needed):
```bash
curl -s "https://open.live.bbc.co.uk/mediaselector/6/select/version/2.0/mediaset/pc/vpid/bbc_one_hd/format/json/cors/1" | head -c 200
```
`"result":"geolocation"` = blocked exit, reconnect. Anything else = fine.

**Possible future work**: `vpn/nord-monitor.sh` already rotates on poor latency
(T-004). It could also probe this endpoint and rotate on a `geolocation` result,
which would make this self-healing rather than a manual reconnect.

**FIXED 2026-08-14** — `vpn/nord-monitor.sh` now probes this endpoint every
5 minutes and rotates the exit automatically when it sees `geolocation`, so the
box keeps itself on a working UK server without anyone noticing.

Two safety rails, both deliberate:
- **Never rotates while Kodi is playing.** Rotating tears down every connection
  and would kill playback mid-stream. A blocked BBC exit does not stop
  debrid/Umbrella content playing perfectly well, so this is a real scenario.
  The rotation is deferred to a later cycle. Checked via Kodi's JSON-RPC, with
  credentials read from whichever profile exists rather than hardcoded.
- **Rate limited.** After 3 failed rotations it backs off for 30 minutes
  instead of reconnecting in a tight loop.

`bbc` state is published in `/tmp/vpn-status.json` alongside the existing
fields, so the bar can surface it.

**Verified end-to-end** by pointing `NORD_BBC_URL` at a local endpoint that
always returns `{"result":"geolocation"}` (BBC's real blocking is dynamic —
uk2012 was blocked at 18:09 and serving media again by 18:20, so waiting for a
real block is not a usable test):
```
rotating VPN exit (BBC reports geolocation block)
now on uk2110.nordvpn.com
rotating VPN exit (BBC reports geolocation block)
now on uk2243.nordvpn.com
still blocked after 2 rotations — backing off 1800s
```
Also now reconnects on its own if the tunnel drops entirely — "we always need
to be on one".


---

### UX-002 — Picking an app opened the *previous* app instead
**Reported**: 2026-08-14 — "when I open Kodi, it defaults back to the [previous]
screen just before opening Kodi".

**Cause**: `launchFocusedTile()` checked `countWindowsOnActiveWorkspace() > 0`
and, if anything was already open on that workspace, just focused the workspace
instead of launching. Combined with UX-001 (apps never closed), the previous app
was always still there — so selecting a tile reliably showed you the *last* app
rather than the one you picked.

**Fix**: selecting a tile is an explicit instruction to open THAT app. If the
workspace isn't empty it now closes what's there (SIGTERM) and launches the
chosen app once it has exited, behind the existing "Opening…" overlay.

**Verified**: launched YouTube from its tile, pressed Home, selected Kodi —
result was Kodi at `fullscreen=2`, `2560x1440`, not YouTube.

---

### UX-001 — Home didn't close the app, it just drew over it
**Reported**: 2026-08-14 — "when I open a fullscreen Chrome app and press home,
it takes me back but doesn't close the application, so it's still visible in the
workspace and the bar is visible over the top of it".

**Cause**: `returnToBar()` ran `pkill -9 -f kodi`. That only ever killed Kodi, so
Chromium kiosks survived. It was also a blunt pattern match — `-f kodi` also
matches the launcher script's path and anything else with "kodi" in its command
line — and `-9` denied Kodi any chance to save state.

**Fix**: new `closeAppsOnActiveWorkspace()` closes every window on the active
workspace by PID from `hyprctl clients`, using **SIGTERM** so Kodi saves state
and Chromium exits cleanly instead of showing a crash-recovery prompt next
launch.

**Deliberately excluded**:
- **ws5 / ws7 (terminal workspaces)** — those hold the user's terminals and very
  possibly a live Claude session. Home there means "show me the bar", not
  "destroy my work".
- **ws6 (PC/desktop mode)** — its taskbar exists to switch between apps that
  stay open; closing them would break that model.

**Verified**: with a Chromium kiosk running on ws1, pressing Home left zero
windows on the workspace.
