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
