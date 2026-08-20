#!/usr/bin/env bash
# bluetooth-notify.sh — T-057: stop blueman drawing its own connection popup,
# so the shell's glass toast is the only thing the user sees.
#
# ---- What the popup actually was ----
#
# Not ours, and not a notification. `blueman-applet` (started from
# /etc/xdg/autostart/blueman.desktop) loads a ConnectionNotifier plugin that
# calls blueman's own Notification() helper on every connect/disconnect. That
# helper asks `org.freedesktop.Notifications` for its capabilities and, finding
# no owner — nothing on this box provides one, the TV shell is the desktop —
# falls back to `_NotificationDialog`, a plain `Gtk.MessageDialog`.
#
# That fallback accepts a `_timeout` argument and ignores it. So: an unstyled
# GTK dialog that never dismisses itself. Both halves of the user's report
# ("hard to remove", "off-style") come from that one fallback.
#
# ---- Why disable the plugin rather than kill blueman ----
#
# blueman-applet is also the box's bluetooth AUTH AGENT (its AuthAgent plugin).
# That agent is what answers a PIN/passkey prompt during pairing — see T-048's
# closing note, "nothing pairs a NEW bluetooth device ... bluetoothctl pair
# needs an agent for anything that asks for a PIN". Killing the applet to stop
# a toast would quietly remove the only pairing agent on the machine.
#
# So this disables exactly one plugin and leaves the rest alone. `!Name` is
# blueman's own syntax for "load everything except this".
#
# ---- Why not just edit the .desktop file ----
#
# /etc/xdg/autostart/blueman.desktop is root-owned and CLAUDE.md's hard rule #1
# forbids sudo. The gsettings key is per-user and needs no privilege at all,
# which is the better fix anyway: it survives a blueman package update, whereas
# an edit to a packaged file does not.
#
# ---- When to run this ----
#
# ONE-SHOT, and nothing calls it automatically. gsettings writes to dconf, which
# persists across reboots, so once this has run the setting stays applied and
# blueman honours it from its next start onward. It is deliberately NOT in
# autostart.lua: it restarts blueman-applet, which at boot would be a pointless
# race against the applet still coming up.
#
# Run it by hand after a fresh install, or if the blueman dialog ever comes
# back (which would mean something reset the key). It is idempotent — it
# reports and exits if the plugin is already disabled.
set -uo pipefail

SCHEMA="org.blueman.general"
KEY="plugin-list"
WANT="!ConnectionNotifier"

if ! command -v gsettings >/dev/null 2>&1; then
    echo "bluetooth-notify: gsettings not found — leaving blueman alone" >&2
    exit 0
fi

if ! gsettings list-schemas 2>/dev/null | grep -qx "$SCHEMA"; then
    echo "bluetooth-notify: $SCHEMA not installed — blueman is not on this box" >&2
    exit 0
fi

current="$(gsettings get "$SCHEMA" "$KEY" 2>/dev/null || echo '')"

# Already suppressed? Then nothing to do. Checked by substring rather than by
# an exact match on the whole list so this does not clobber other entries a
# future change might add.
case "$current" in
    *"$WANT"*)
        echo "bluetooth-notify: ConnectionNotifier already disabled ($current)"
        exit 0
        ;;
esac

# `@as []` is what gsettings prints for an empty list — the default, meaning
# "load every plugin". Anything else is a list we should append to rather than
# replace, or we would silently undo someone else's setting.
if [ "$current" = "@as []" ] || [ "$current" = "[]" ] || [ -z "$current" ]; then
    new="['$WANT']"
else
    new="${current%]}, '$WANT']"
fi

if gsettings set "$SCHEMA" "$KEY" "$new" 2>/dev/null; then
    echo "bluetooth-notify: ConnectionNotifier disabled — plugin-list is now $(gsettings get "$SCHEMA" "$KEY")"
else
    echo "bluetooth-notify: FAILED to set $SCHEMA $KEY" >&2
    exit 1
fi

# blueman reads plugin-list at startup, so a running applet keeps its notifier
# until it restarts. Restarting it here is deliberate and safe — it is a tray
# applet, not a daemon anything depends on, and bluetoothd is untouched.
if pgrep -x blueman-applet >/dev/null 2>&1 || pgrep -f "python.*blueman-applet" >/dev/null 2>&1; then
    echo "bluetooth-notify: restarting blueman-applet so the change takes effect"
    pkill -f "python.*blueman-applet" 2>/dev/null || true
    sleep 0.5
    setsid blueman-applet >/dev/null 2>&1 &
fi
