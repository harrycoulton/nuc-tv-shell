#!/usr/bin/env bash
# T-028 boot-to-shell: apply the privileged half.
#
# Adds greetd's `initial_session` (the autologin) and, with --grub, trims the
# GRUB menu timeout. Both need root, which is why this is a script the user
# runs rather than something the agent does — see the no-sudo rule.
#
# It deliberately does NOT restart greetd. Restarting greetd kills the running
# graphical session without exercising the boot path at all, so the only
# meaningful test is a real cold boot. Apply, then power off.
#
#   sudo ./system/t028-apply.sh            # greetd autologin only
#   sudo ./system/t028-apply.sh --grub     # also set GRUB_TIMEOUT=0
#   sudo ./system/t028-apply.sh --revert   # undo both, from the backups

set -euo pipefail

GREETD_CONF=/etc/greetd/config.toml
GRUB_CONF=/etc/default/grub
GRUB_OUT=/boot/grub/grub.cfg
SHELL_USER=camelandpigeon
SESSION_CMD=/usr/bin/start-hyprland
STAMP=$(date +%Y%m%d-%H%M%S)

DO_GRUB=0
DO_REVERT=0
for arg in "$@"; do
    case "$arg" in
        --grub)   DO_GRUB=1 ;;
        --revert) DO_REVERT=1 ;;
        *) echo "unknown argument: $arg" >&2; exit 2 ;;
    esac
done

say()  { printf '\n\033[1m%s\033[0m\n' "$*"; }
ok()   { printf '  \033[32mok\033[0m   %s\n' "$*"; }
warn() { printf '  \033[33mnote\033[0m %s\n' "$*"; }
die()  { printf '  \033[31mfail\033[0m %s\n' "$*" >&2; exit 1; }

[[ $EUID -eq 0 ]] || die "run this with sudo: sudo $0 $*"

# ---------------------------------------------------------------- revert ----
if [[ $DO_REVERT -eq 1 ]]; then
    say "Reverting"
    latest=$(ls -1t "${GREETD_CONF}".t028-bak-* 2>/dev/null | head -1 || true)
    if [[ -n "$latest" ]]; then
        cp -p "$latest" "$GREETD_CONF"
        ok "restored $GREETD_CONF from $(basename "$latest")"
    else
        warn "no greetd backup found, left alone"
    fi
    latest=$(ls -1t "${GRUB_CONF}".t028-bak-* 2>/dev/null | head -1 || true)
    if [[ -n "$latest" ]]; then
        cp -p "$latest" "$GRUB_CONF"
        ok "restored $GRUB_CONF from $(basename "$latest")"
        grub-mkconfig -o "$GRUB_OUT" >/dev/null 2>&1 && ok "regenerated $GRUB_OUT"
    fi
    say "Reverted. Reboot to return to the greeter."
    exit 0
fi

# ------------------------------------------------------------ preflight ----
say "Preflight"

[[ -f $GREETD_CONF ]] || die "$GREETD_CONF does not exist — is greetd installed?"
ok "$GREETD_CONF present"

# The session command is the one thing that can brick the boot if it is wrong:
# a bad `command` here means greetd starts nothing and the TV shows nothing.
[[ -x $SESSION_CMD ]] || die "$SESSION_CMD is missing or not executable — do not proceed"
ok "$SESSION_CMD is executable"

# Cross-check it against the desktop entry rather than trusting the constant.
desktop=/usr/share/wayland-sessions/hyprland.desktop
if [[ -f $desktop ]]; then
    exec_line=$(awk -F= '/^Exec=/{print $2; exit}' "$desktop")
    if [[ "$exec_line" == "$SESSION_CMD" ]]; then
        ok "matches Exec= in hyprland.desktop"
    else
        warn "hyprland.desktop Exec= is '$exec_line', not '$SESSION_CMD'"
        warn "check that before rebooting — a wrong command boots to a black screen"
    fi
else
    warn "$desktop not found, could not cross-check the session command"
fi

id "$SHELL_USER" >/dev/null 2>&1 || die "user $SHELL_USER does not exist"
ok "user $SHELL_USER exists"

# ------------------------------------------------------------ greetd -------
say "greetd autologin"

if grep -q '^\[initial_session\]' "$GREETD_CONF"; then
    ok "[initial_session] already present, leaving $GREETD_CONF alone"
else
    cp -p "$GREETD_CONF" "${GREETD_CONF}.t028-bak-${STAMP}"
    ok "backed up to ${GREETD_CONF}.t028-bak-${STAMP}"

    # Insert the block immediately before [default_session] so the greeter
    # stays intact as the logout path — this is an autologin, not a one-way
    # door. Appending at the end would work for greetd but reads worse.
    awk -v user="$SHELL_USER" -v cmd="$SESSION_CMD" '
        /^\[default_session\]/ && !done {
            print "[initial_session]"
            print "command = \"" cmd "\""
            print "user = \"" user "\""
            print ""
            done = 1
        }
        { print }
        END { if (!done) {
            print ""
            print "[initial_session]"
            print "command = \"" cmd "\""
            print "user = \"" user "\""
        } }
    ' "${GREETD_CONF}.t028-bak-${STAMP}" > "$GREETD_CONF"

    grep -q '^\[default_session\]' "$GREETD_CONF" \
        || die "[default_session] vanished — restore from the backup before rebooting"
    ok "added [initial_session], [default_session] still intact"
fi

printf '\n--- %s ---\n' "$GREETD_CONF"
cat "$GREETD_CONF"
printf -- '---\n'

# -------------------------------------------------------------- grub -------
if [[ $DO_GRUB -eq 1 ]]; then
    say "GRUB timeout"
    if [[ ! -f $GRUB_CONF ]]; then
        warn "$GRUB_CONF not found, skipping"
    else
        current=$(awk -F= '/^GRUB_TIMEOUT=/{gsub(/['"'"'"]/,"",$2); print $2; exit}' "$GRUB_CONF")
        if [[ "$current" == "0" ]]; then
            ok "GRUB_TIMEOUT already 0"
        else
            cp -p "$GRUB_CONF" "${GRUB_CONF}.t028-bak-${STAMP}"
            ok "backed up to ${GRUB_CONF}.t028-bak-${STAMP}"
            sed -i "s/^GRUB_TIMEOUT=.*/GRUB_TIMEOUT=0/" "$GRUB_CONF"
            ok "GRUB_TIMEOUT: $current -> 0"
            # A hidden menu is still reachable: hold Shift, or Esc during POST.
            grub-mkconfig -o "$GRUB_OUT" && ok "regenerated $GRUB_OUT"
        fi
    fi
fi

# ------------------------------------------------------------- wrap up -----
say "Applied — now cold boot"
cat <<'MSG'
  Deliberately NOT restarting greetd: that would kill this session without
  testing the boot path. Power the box fully off, then on.

  After it comes up, from the Terminal workspace (Super+6):

      ~/nuc-tv-shell/system/t028-verify.sh

  Run that after each of three cold boots — it appends to a log so the
  three-boot acceptance criterion has something behind it.

  If the box boots to nothing: Ctrl+Alt+F2 for a TTY, log in, then
      sudo ~/nuc-tv-shell/system/t028-apply.sh --revert
MSG
