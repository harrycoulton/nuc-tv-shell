#!/usr/bin/env bash
# power-key-inhibit.sh — stop logind suspending the box on the Rii's power key,
# so Hyprland can hand that key to the shell's power menu instead (T-084).
#
# ---- What was happening ----
# The Rii's power key emits KEY_SLEEP, not KEY_POWER. logind opens the sleep
# button device itself and acts on it independently of the compositor, so the
# box suspended on a single press with no confirmation. Proof, from the journal
# rather than from theory:
#
#     journalctl -b | grep -i "key pressed"
#     -> systemd-logind[476]: Suspend key pressed short.
#
# That is HandleSuspendKey (default `suspend`), not HandlePowerKey.
#
# ---- Why an inhibitor and not logind.conf ----
# The obvious fix is HandleSuspendKey=ignore in /etc/systemd/logind.conf.d/.
# That needs root, and this project's hard rule 1 is that nothing here ever runs
# sudo — pam_faillock on this box is deny=3/600s and has already locked the user
# out of their own login once. A `--mode=block` inhibitor achieves the same
# thing from the user session: polkit grants
# `org.freedesktop.login1.inhibit-handle-suspend-key` to an active local
# session, so this needs no privilege at all. Probed on-hardware 2026-08-25:
#
#     systemd-inhibit --what=handle-suspend-key --mode=block ... true   -> exit 0
#
# It is also strictly better behaved than the config edit: the inhibitor lives
# and dies with this process, so if the shell is not running the power key goes
# back to being an ordinary suspend key rather than doing nothing at all.
#
# ---- What it does NOT inhibit ----
# Only the sleep BUTTON handler. Lid, idle, `systemctl suspend` and the NUC's
# own case power button are all untouched — this is not a "stop the machine
# sleeping" script, it is "stop that one key being handled behind our back".
#
# Started from hyprland/config/autostart.lua on hyprland.start.

set -euo pipefail

# Already holding one? A second copy would work but would leave a stray
# inhibitor behind and muddy `systemd-inhibit --list`. The watchdog restarts
# things on this box, so re-entry is a real case, not a theoretical one.
if systemd-inhibit --list 2>/dev/null \
    | grep -q "nuc-tv-shell power key"; then
    echo "power-key-inhibit: already held, nothing to do"
    exit 0
fi

echo "power-key-inhibit: taking handle-suspend-key block inhibitor"

# `sleep infinity` is the whole payload: the inhibitor is held for as long as
# the child runs, and is released the moment this process dies.
exec systemd-inhibit \
    --what=handle-suspend-key \
    --mode=block \
    --who="nuc-tv-shell power key" \
    --why="The power key opens the shell's power menu instead of suspending (T-084)" \
    sleep infinity
