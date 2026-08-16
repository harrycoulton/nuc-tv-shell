#!/usr/bin/env bash
# load-hyprglass.sh — put hyprglass back after a compositor start. (T-021)
#
# ---- The problem this solves ----
#
# hyprpm plugins do NOT survive a Hyprland restart. `hyprpm enable` records the
# choice in /var/cache/hyprpm/<user>/HyprGlass/state.toml, but nothing acts on
# that record at boot — the plugin is only in the compositor because someone ran
# `hyprpm reload` in that session. So on 2026-08-16, hours after the user
# installed it and the repo recorded "hyprglass is LIVE", a restart had quietly
# taken it away again: `hyprctl plugin list` said "no plugins loaded" while
# state.toml still said enabled = true. The two disagreeing is exactly the
# failure mode T-021 was written about, and it had come back in a new form.
#
# ---- Why hyprctl and not hyprpm ----
#
# `hyprpm reload` is the documented way to do this and it is unusable here:
# every hyprpm subcommand shells out to sudo internally, even the read-only
# looking ones, and this box's pam_faillock (deny=3/600s) has already locked the
# user out of their own login over exactly that. See CLAUDE.md's hard rule 1.
#
# `hyprctl plugin load` is not hyprpm. It asks the RUNNING compositor to dlopen
# a path, needs no privilege at all, and the .so hyprpm already built is sitting
# right there. Verified working live on 2026-08-16 — loaded the plugin from an
# agent session with no sudo anywhere in the path.
#
# ---- Why the reload afterwards ----
#
# hyprland/config/hyprglass.lua opens with
#     if not hl.plugin or not hl.plugin.hyprglass then return end
# and that guard is doing its job at boot: the config is evaluated before this
# script has loaded anything, so the whole file returns and NONE of the tuning
# is applied. Loading the plugin without re-evaluating the config leaves
# hyprglass running on its stock `clear` preset — the subtlest built-in — which
# looks like the plugin is loaded but "isn't doing anything". `hyprctl reload`
# re-runs the Lua with the namespace present, and the preset lands.
#
# A config reload is not a compositor restart: it does not touch the terminals.
# Confirmed on 2026-08-16 with a live Claude session on workspace 5.

set -uo pipefail

SO="/var/cache/hyprpm/${USER}/HyprGlass/hyprglass.so"

# Let the compositor finish coming up before talking to it.
sleep 1

if [[ ! -f "$SO" ]]; then
    echo "load-hyprglass: $SO not present — nothing to load." >&2
    echo "load-hyprglass: reinstall with the user-run sequence in TICKETS.md T-021." >&2
    exit 0
fi

if hyprctl plugin list 2>/dev/null | grep -qi hyprglass; then
    echo "load-hyprglass: already loaded, nothing to do." >&2
    exit 0
fi

# A plugin built against a different Hyprland ABI fails here rather than
# silently misbehaving. Do not treat that as fatal — the guard in hyprglass.lua
# means an unloaded plugin is a cosmetic loss, not a broken compositor, and
# taking the session down over it would be far worse.
if ! hyprctl plugin load "$SO" 2>&1 | grep -q "^ok"; then
    echo "load-hyprglass: plugin load FAILED — likely a Hyprland ABI change." >&2
    echo "load-hyprglass: rebuild with 'hyprpm update && hyprpm reload' (needs sudo, user-run)." >&2
    exit 0
fi

# Now the Lua can see hl.plugin.hyprglass. Re-evaluate it.
hyprctl reload >/dev/null 2>&1

echo "load-hyprglass: loaded and config re-applied." >&2
