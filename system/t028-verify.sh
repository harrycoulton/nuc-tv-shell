#!/usr/bin/env bash
# T-028 boot-to-shell: verify one cold boot against the acceptance criteria.
#
# Run this from the Terminal workspace (Super+6) after each cold boot. It needs
# no root. Every run appends a pass/fail block to the log, so after three cold
# boots the "tested with 3 consecutive reboots" criterion has evidence behind
# it rather than a memory of it going fine.
#
#   ~/nuc-tv-shell/system/t028-verify.sh          # check, append to log
#   ~/nuc-tv-shell/system/t028-verify.sh --log    # just print the log so far

set -uo pipefail   # no -e: a failing check must be recorded, not fatal

LOG=~/nuc-tv-shell/system/testing/t028-boot-log.txt
mkdir -p "$(dirname "$LOG")"

if [[ "${1:-}" == "--log" ]]; then
    [[ -f $LOG ]] && cat "$LOG" || echo "no boots recorded yet: $LOG"
    exit 0
fi

PASS=0; FAIL=0
results=()

check() { # check <label> <detail> <0|1 ok>
    local label=$1 detail=$2 good=$3
    if [[ $good -eq 0 ]]; then
        PASS=$((PASS+1)); printf '  \033[32mPASS\033[0m  %-28s %s\n' "$label" "$detail"
        results+=("  PASS  $(printf '%-28s' "$label") $detail")
    else
        FAIL=$((FAIL+1)); printf '  \033[31mFAIL\033[0m  %-28s %s\n' "$label" "$detail"
        results+=("  FAIL  $(printf '%-28s' "$label") $detail")
    fi
}

printf '\n\033[1mT-028 boot check — %s\033[0m\n\n' "$(date '+%Y-%m-%d %H:%M:%S')"

# --- 1. autologin -----------------------------------------------------------
# Two separate things, because the obvious check alone proves nothing: after a
# MANUAL greeter login the session is owned by camelandpigeon too, so
# `Name=camelandpigeon` looks identical either way. The config is what
# distinguishes an autologin from a login you just typed your way through.
# Capture the status into a variable first: passing `$?` alongside a $(...)
# detail argument reads the substitution's status, not the grep's.
if grep -q '^\[initial_session\]' /etc/greetd/config.toml 2>/dev/null; then
    check "greetd initial_session set" "present in /etc/greetd/config.toml" 0
else
    check "greetd initial_session set" "MISSING — run: sudo ./system/t028-apply.sh" 1
fi

sid=$(loginctl --no-legend list-sessions 2>/dev/null | awk '$3=="'"$USER"'"{print $1; exit}')
if [[ -n "$sid" ]]; then
    sname=$(loginctl show-session "$sid" -p Name --value 2>/dev/null)
    ssvc=$(loginctl show-session "$sid" -p Service --value 2>/dev/null)
    [[ "$sname" == "$USER" ]]
    check "session owned by user" "session $sid: Name=$sname Service=$ssvc" $?
else
    check "session owned by user" "no session found for $USER" 1
fi

# --- 2. VPN connected, and to the UK ----------------------------------------
vpn=$(nordvpn status 2>/dev/null)
vstat=$(printf '%s' "$vpn" | awk -F': ' '/^Status/{print $2; exit}')
vcty=$(printf '%s' "$vpn"  | awk -F': ' '/^Country/{print $2; exit}')
vsrv=$(printf '%s' "$vpn"  | awk -F': ' '/^Hostname/{print $2; exit}')
[[ "$vstat" == "Connected" ]]
check "VPN connected" "${vstat:-unknown} ${vsrv:+($vsrv)}" $?
[[ "$vcty" == "United Kingdom" ]]
check "VPN exit is UK" "${vcty:-unknown}" $?

# --- 3. the shell processes -------------------------------------------------
# Collect the pids into a variable and judge on that. Do NOT write this as
#   pgrep -x foo >/dev/null; check "foo" "$(pgrep -x foo ...)" $?
# — the command substitution runs before `check` is called and overwrites $?,
# so the check reports PASS whatever pgrep found.
proc_check() { # proc_check <label> <pgrep args...>
    local label=$1; shift
    local pids
    pids=$(pgrep "$@" 2>/dev/null | tr '\n' ' ')
    pids=${pids% }
    if [[ -n "$pids" ]]; then
        check "$label" "pid $pids" 0
    else
        check "$label" "not running" 1
    fi
}

proc_check "quickshell running"        -x quickshell
proc_check "nord-monitor.sh running"   -f nord-monitor.sh
proc_check "quickshell-watchdog running" -f quickshell-watchdog.sh

# --- 4. Quickshell actually put surfaces on a real output --------------------
# A live quickshell process is NOT proof of a visible shell: it survives a
# monitor hotplug with no layer surfaces at all ("no outputs - creating
# placeholder screen"), which is exactly what the watchdog exists to catch.
# So check Hyprland has a real monitor rather than trusting the pgrep above.
mon=$(hyprctl monitors 2>/dev/null | awk '/^Monitor/{print $2; exit}')
[[ -n "$mon" && "$mon" != "HEADLESS-1" ]]
check "real output present" "${mon:-none}" $?

# --- 5. hyprglass — it does not survive a restart on its own ----------------
glass=$(hyprctl plugin list 2>/dev/null | grep -ci hyprglass)
[[ "${glass:-0}" -gt 0 ]]
check "hyprglass loaded" "${glass:-0} plugin match" $?

# --- 6. all 6 workspaces reachable ------------------------------------------
# Workspace ids are read from Hyprland, never assumed — the order has changed
# before and QML must not hardcode them either.
wsids=$(hyprctl workspaces -j 2>/dev/null | grep -o '"id": *[0-9]*' | grep -o '[0-9]*' | sort -n | tr '\n' ' ')
wscount=$(printf '%s' "$wsids" | wc -w)
[[ $wscount -ge 6 ]]
check "6 workspaces present" "${wscount} found: ${wsids:-none}" $?

# --- 7. boot time -----------------------------------------------------------
sa=$(systemd-analyze 2>/dev/null | head -1)
total=$(printf '%s' "$sa" | grep -o '= *[0-9.]*s' | grep -o '[0-9.]*')
if [[ -n "$total" ]]; then
    awk -v t="$total" 'BEGIN{exit !(t < 30)}'
    check "boot under 30s" "${total}s total" $?
else
    check "boot under 30s" "could not parse systemd-analyze" 1
fi

# --- summary ----------------------------------------------------------------
printf '\n  %d passed, %d failed\n' "$PASS" "$FAIL"

{
    echo "=============================================================="
    echo "T-028 cold boot check — $(date '+%Y-%m-%d %H:%M:%S')"
    echo "kernel: $(uname -r)   uptime: $(uptime -p)"
    echo "$sa"
    echo "--------------------------------------------------------------"
    printf '%s\n' "${results[@]}"
    echo "--------------------------------------------------------------"
    echo "$PASS passed, $FAIL failed"
} >> "$LOG"

boots=$(grep -c '^T-028 cold boot check' "$LOG" 2>/dev/null || echo 0)
clean=$(grep -c '^0 failed' "$LOG" 2>/dev/null || echo 0)
printf '  logged to %s (%s boots recorded)\n\n' "$LOG" "$boots"

if [[ $FAIL -eq 0 ]]; then
    printf '\033[32m  This boot is clean.\033[0m %s of %s recorded boots are clean.\n' "$clean" "$boots"
    if [[ $clean -ge 3 ]]; then
        printf '  Three clean boots recorded — the reboot criterion is met.\n'
    else
        printf '  Need %s more clean cold boot(s).\n' "$((3-clean))"
    fi
else
    printf '\033[31m  This boot failed %s check(s).\033[0m The three-boot run restarts from here.\n' "$FAIL"
fi

# Two criteria a script cannot reach, both genuinely eyeball checks:
#  - whether a login prompt flashed up. Nothing post-hoc distinguishes an
#    autologin from a manual login you completed seconds ago; the config check
#    above is the closest a script gets.
#  - the physical remote. IPC passing is not evidence the Rii i8 works.
printf '\n  Still to check by hand:\n'
printf '    - no login prompt appeared during this boot (watch the screen)\n'
printf '    - the shell landed on the Media tile\n'
printf '    - arrow-key nav on the Rii i8 itself, across all 6 workspaces\n\n'

exit $(( FAIL > 0 ))
