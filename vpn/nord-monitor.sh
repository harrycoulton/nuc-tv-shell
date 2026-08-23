#!/usr/bin/env bash
# vpn/nord-monitor.sh — T-004 / UX-003: NordVPN status poller, latency daemon,
# and BBC-reachability watchdog.
#
# Writes real-time status to /tmp/vpn-status.json for the Quickshell bar, and
# keeps the box on a VPN exit that BBC iPlayer will actually serve.
#
# ---------------------------------------------------------------------------
# WHY THE BBC PROBE EXISTS (UX-003)
# ---------------------------------------------------------------------------
# BBC blocks known commercial VPN / datacentre ranges, so "connected to a UK
# server" is NOT sufficient — individual NordVPN exits get blacklisted. When
# that happens iPlayer fails with HTTP 403 and a body that says exactly why:
#
#     {"result":"geolocation"}
#
# Verified on-hardware 2026-08-14: at the same moment, uk2012 returned
# geolocation while uk1911, uk1999 and uk2039 all returned media. It is
# per-server, not per-provider, and reconnecting draws a different exit.
#
# So: probe that endpoint periodically and rotate the exit when it is blocked.
#
# ---------------------------------------------------------------------------
# TWO SAFETY RAILS, BOTH DELIBERATE
# ---------------------------------------------------------------------------
# 1. NEVER rotate while Kodi is playing something. Rotating the tunnel tears
#    down every connection, which would kill playback mid-stream. A blocked BBC
#    exit does not stop debrid/Umbrella content playing fine, so this is a real
#    scenario, not a theoretical one. The rotation is deferred to a later cycle.
# 2. Rotation is rate-limited. After MAX_CONSEC_ROTATIONS failed attempts it
#    backs off for ROTATE_COOLDOWN rather than reconnecting in a tight loop —
#    if BBC has blocked the whole pool, hammering it helps nobody and looks
#    like abuse.
#
# The probe interval is deliberately slow (5 min). It is a health check, not
# something to run every 10s against someone else's API.
#
# ---------------------------------------------------------------------------
# WHAT HAPPENS IF EVERY UK EXIT IS BLOCKED
# ---------------------------------------------------------------------------
# We STAY on UK and BBC is simply unavailable until it clears. We do NOT fall
# back to another country: the whole point of the UK exit is UK content, and a
# German exit would break iPlayer just as thoroughly while also moving debrid
# traffic somewhere unintended.
#
# Critically, the back-off NEVER disconnects. It only stops rotating. The
# tunnel stays up, the kill switch stays armed, and debrid traffic stays
# protected throughout — the box is never left without a VPN. The only thing
# degraded is iPlayer.

STATUS_FILE="/tmp/vpn-status.json"

# One cheap, stable endpoint. bbc_one_hd always exists.
# Overridable so the rotation path can be exercised against a controlled
# endpoint. BBC's blocking is dynamic — an exit that is blocked one hour is
# serving media the next — so waiting for a real block is not a usable test.
BBC_URL="${NORD_BBC_URL:-https://open.live.bbc.co.uk/mediaselector/6/select/version/2.0/mediaset/pc/vpid/bbc_one_hd/format/json/cors/1}"
BBC_UA="Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/151.0 Safari/537.36"

# Overridable so the rotation path can be exercised without waiting 5 minutes.
# Defaults are the production values.
POLL_INTERVAL="${NORD_POLL_INTERVAL:-10}"           # status refresh for the bar
BBC_PROBE_INTERVAL="${NORD_BBC_INTERVAL:-300}"      # 5 min between BBC checks
ROTATE_COOLDOWN="${NORD_ROTATE_COOLDOWN:-1800}"     # 30 min back-off
MAX_CONSEC_ROTATIONS="${NORD_MAX_ROTATIONS:-3}"

# NB: the country identifier MUST be "United_Kingdom". `nordvpn connect uk`
# is accepted without error but does NOT target the UK — a real trap hit
# earlier in this project.
VPN_COUNTRY="United_Kingdom"

RECONNECT_RETRY="${NORD_RECONNECT_RETRY:-30}"   # min seconds between reconnect attempts

bbc_state="unknown"       # unknown | ok | blocked | unreachable
last_bbc_probe=0
consec_rotations=0
cooldown_until=0          # gates BBC ROTATION only — never the reconnect above
last_reconnect_attempt=0

log() { printf '%s nord-monitor: %s\n' "$(date -Is)" "$*"; }

# T-051: is a vpn/vpn-exception.sh hold genuinely live right now? Read-only —
# checks PID liveness (kill -0) rather than mere file existence, and does NOT
# delete stale files itself (vpn-exception.sh owns that directory's lifecycle
# and prunes on its own start/end calls). A dead holder's orphaned PID file
# must NOT count as "exception active", or this guard permanently disables
# the one thing it exists for — reconnecting a dropped tunnel. Same fix,
# same reasoning, as vpn-exception.sh's own live_holder_count().
vpn_exception_live_holder_exists() {
    local f pid
    for f in /tmp/vpn-exception.d/*; do
        [ -f "$f" ] || continue
        pid=$(basename "$f")
        kill -0 "$pid" 2>/dev/null && return 0
    done
    return 1
}

# ---------------------------------------------------------------------------
# Kodi playback check — credentials read from whichever profile exists rather
# than hardcoded, so no password lands in the repo.
# ---------------------------------------------------------------------------
# Returns 0 = playing, 1 = not playing. "Cannot tell" counts as PLAYING.
#
# ⚠ Folding "cannot tell" into PLAYING is a 2026-08-23 fix, and it is the whole
# point of this function's shape. `system/capture-config.sh` BLANKS
# services.webserverpassword before it is committed, because this repo is
# public. So on any box restored from a clone the password is empty, every
# probe comes back 401, and the old code read that as "not playing" — then
# rotated or dropped the tunnel mid-stream. A false NEGATIVE, which is exactly
# why nothing would ever have reported it: the guard just silently stopped
# guarding. Whoever restores a box has to re-enter that password by hand
# (system/restore.sh prints the step); until they do, this errs toward leaving
# playback alone.
#
# Told apart by the HTTP status rather than by a process name, because the
# flatpak and native Kodis do not present the same one:
#   200            the webserver answered — trust the body
#   401 and other  Kodi is up and rejecting our credentials — CANNOT TELL
#   000 / empty    nothing listening — not running, or webserver off
kodi_is_playing() {
    local gs user pass
    for gs in "$HOME/.var/app/tv.kodi.Kodi/data/userdata/guisettings.xml" \
              "$HOME/.kodi/userdata/guisettings.xml"; do
        [ -f "$gs" ] || continue
        user=$(grep -oP '(?<=<setting id="services.webserverusername">)[^<]*' "$gs" 2>/dev/null | head -1)
        pass=$(grep -oP '(?<=<setting id="services.webserverpassword">)[^<]*' "$gs" 2>/dev/null | head -1)
        [ -n "$user" ] && break
    done
    [ -n "${user:-}" ] || return 1
    local resp code json
    # -w appends the status on its own line, so one request answers both
    # "did it reply" and "what did it say".
    resp=$(curl -s --max-time 4 -w '\n%{http_code}' -u "$user:$pass" \
        -H 'Content-Type: application/json' \
        -d '{"jsonrpc":"2.0","id":1,"method":"Player.GetActivePlayers"}' \
        http://127.0.0.1:8080/jsonrpc 2>/dev/null)
    code=${resp##*$'\n'}
    json=${resp%$'\n'*}

    case "$code" in
        200)
            # The webserver answered. A non-empty result array == playing.
            # Tolerant of whitespace: Kodi answers compact, but a pattern that
            # only matches compact JSON is one formatting change away from
            # silently reporting "not playing" forever.
            echo "$json" | grep -Eq '"result":[[:space:]]*\[[[:space:]]*\{' && return 0
            return 1
            ;;
        000|"")
            # Nothing listening: Kodi is not running, or its webserver is off.
            # NOT playing, and it has to stay that way — a box that never runs
            # Kodi must still be able to rotate and drop the VPN.
            return 1
            ;;
        *)
            if [ "${KODI_PROBE_WARNED:-0}" != 1 ]; then
                log "Kodi webserver refused the probe (HTTP $code) — treating playback as ACTIVE so nothing is torn down under it. Re-enter the webserver password in Kodi: Settings > Services > Control."
                KODI_PROBE_WARNED=1
            fi
            return 0
            ;;
    esac
}

# 0 = blocked, 1 = fine, 2 = could not tell
bbc_blocked() {
    local body
    body=$(curl -s --max-time 12 -A "$BBC_UA" "$BBC_URL" 2>/dev/null)
    [ -z "$body" ] && return 2
    echo "$body" | grep -q '"result":"geolocation"' && return 0
    return 1
}

rotate_vpn() {
    log "rotating VPN exit (BBC reports geolocation block)"
    nordvpn connect "$VPN_COUNTRY" >/dev/null 2>&1
    sleep 8
    local newsrv
    newsrv=$(nordvpn status 2>/dev/null | grep -i "Hostname:" | cut -d ':' -f2- | xargs)
    log "now on ${newsrv:-unknown}"
}

parse_status() {
    local raw_status raw_settings
    raw_status=$(nordvpn status 2>/dev/null || echo "Status: Disconnected")
    raw_settings=$(nordvpn settings 2>/dev/null || echo "")

    local is_connected=false
    local status="Disconnected"
    local country="-" city="-" server="-" ip="-" proto="-"
    local killswitch=false
    local latency=0

    if echo "$raw_status" | grep -iq "Status: Connected"; then
        is_connected=true
        status="Connected"
        country=$(echo "$raw_status" | grep -i "Country:" | cut -d ':' -f2- | xargs)
        city=$(echo "$raw_status" | grep -i "City:" | cut -d ':' -f2- | xargs)
        server=$(echo "$raw_status" | grep -i "Current server:" | cut -d ':' -f2- | xargs)
        [ -z "$server" ] && server=$(echo "$raw_status" | grep -i "Hostname:" | cut -d ':' -f2- | xargs)
        ip=$(echo "$raw_status" | grep -i "Server IP:" | cut -d ':' -f2- | xargs)
        [ -z "$ip" ] && ip=$(echo "$raw_status" | grep -iE "^IP:" | cut -d ':' -f2- | xargs)
        proto=$(echo "$raw_status" | grep -i "Current technology:" | cut -d ':' -f2- | xargs)
        [ -z "$proto" ] && proto=$(echo "$raw_status" | grep -i "Current protocol:" | cut -d ':' -f2- | xargs)

        # ---- Latency ----
        #
        # Rewritten 2026-08-16. The old form was
        #     ping -c 1 ... | grep time= | awk -F'time=' ... | printf "%.0f"
        # and on hardware it reported 300-330ms, steadily, while 30 consecutive
        # manual pings over the same tunnel in the same minute measured
        # 30.7-40.9ms. The bar meter's bottom band is ">=150ms = 1 bar", so the
        # readout sat pinned at one bar permanently — which is what the user
        # reported. The old pipeline could NOT be reproduced outside the daemon:
        # the identical code, run under the daemon's own environment and PATH,
        # returned a correct 31.
        #
        # Rather than keep guessing at a value that could not be reproduced,
        # every fragile part of it is now gone:
        #
        #   LC_ALL=C     — the box runs LC_NUMERIC=de_DE.UTF-8, where the
        #                  decimal separator is a comma. Any float that crosses
        #                  a locale boundary here is a hazard, so the whole
        #                  measurement is pinned to the C locale. This also
        #                  keeps ping's output in English, which the parse
        #                  below depends on.
        #   -c 3         — one packet is a sample size of one. Three costs
        #                  ~0.6s on a 10s poll and cannot be skewed by a single
        #                  slow packet.
        #   the SUMMARY  — read the average out of ping's own
        #                  "rtt min/avg/max/mdev = .../31.779/..." line rather
        #                  than scraping a per-packet "time=" field.
        #   ${avg%%.*}   — truncate to an integer by CUTTING THE STRING at the
        #                  dot. No printf, no float conversion, so there is no
        #                  locale-sensitive step left anywhere in the chain.
        #
        # A reading outside 1-2000ms is treated as no reading at all (0) rather
        # than published: a wrong number pins the meter, whereas 0 is rendered
        # as "connected, latency unknown".
        local rtt_avg
        rtt_avg=$(LC_ALL=C ping -c 3 -i 0.3 -W 2 1.1.1.1 2>/dev/null \
                    | awk -F'= ' '/^rtt|^round-trip/ { split($2, a, "/"); print a[2] }')
        if [ -n "$rtt_avg" ]; then
            local ms=${rtt_avg%%.*}
            case "$ms" in
                ''|*[!0-9]*) latency=0 ;;
                *) if [ "$ms" -ge 1 ] && [ "$ms" -le 2000 ]; then latency=$ms; else latency=0; fi ;;
            esac
        fi
    fi

    if echo "$raw_settings" | grep -i "Kill Switch:" | grep -iq "enabled"; then
        killswitch=true
    fi

    cat <<EOF > "$STATUS_FILE.tmp"
{
  "connected": $is_connected,
  "status": "$status",
  "country": "$country",
  "city": "$city",
  "server": "$server",
  "ip": "$ip",
  "protocol": "$proto",
  "killswitch": $killswitch,
  "latency_ms": $latency,
  "bbc": "$bbc_state",
  "bbc_checked": $last_bbc_probe,
  "timestamp": $(date +%s)
}
EOF
    mv "$STATUS_FILE.tmp" "$STATUS_FILE"

    # "We always need to be on one" — if the tunnel has dropped entirely, bring
    # it back. The kill switch means traffic is blocked meanwhile, so this is
    # restoring service rather than exposing anything.
    #
    # DELIBERATELY NOT gated by $cooldown_until. That cooldown exists to stop
    # BBC-driven ROTATION hammering; it must never stop us restoring a dropped
    # tunnel. Conflating the two meant a drop during a 30-minute BBC back-off
    # left the box with no VPN at all — the one state that must never happen,
    # because debrid traffic runs over it.
    #
    # Its own short guard so a broken nordvpnd can't be spammed.
    local now; now=$(date +%s)
    if [ "$is_connected" = false ] && vpn_exception_live_holder_exists; then
        # vpn/vpn-exception.sh has a deliberate exception open (GeForce NOW or
        # Mubi launched VPN-free) — this is an intentional disconnect, not a
        # dropped tunnel. Do NOT reconnect out from under it; it restores VPN
        # itself when the last holder exits.
        :
    elif [ "$is_connected" = false ] && [ $(( now - last_reconnect_attempt )) -ge "$RECONNECT_RETRY" ]; then
        last_reconnect_attempt=$now
        log "VPN DISCONNECTED — reconnecting to $VPN_COUNTRY (kill switch is holding traffic)"
        nordvpn connect "$VPN_COUNTRY" >/dev/null 2>&1
        # T-051: this path now also fires when a vpn-exception holder died
        # without reaching its own vpn_exception_end (crash, kill -9, or a
        # one-shot test — caught live 2026-08-18: kill switch stayed OFF
        # after this reconnected, because before vpn-exception.sh existed,
        # NOTHING ever disabled it, so restoring it here was never needed.
        # Re-arm it unconditionally on every reconnect from this path so a
        # dead holder can never leave the box connected-but-unprotected.
        nordvpn set killswitch on >/dev/null 2>&1
    fi
}

check_bbc_and_maybe_rotate() {
    local now; now=$(date +%s)
    [ $(( now - last_bbc_probe )) -lt "$BBC_PROBE_INTERVAL" ] && return
    [ "$now" -lt "$cooldown_until" ] && return
    grep -q '"connected": true' "$STATUS_FILE" 2>/dev/null || return

    last_bbc_probe=$now
    bbc_blocked; local rc=$?

    case $rc in
      1) bbc_state="ok";          consec_rotations=0 ;;
      2) bbc_state="unreachable"; return ;;   # network blip — don't rotate on it
      0)
        bbc_state="blocked"
        if kodi_is_playing; then
            log "BBC exit blocked, but Kodi is PLAYING — deferring rotation"
            return
        fi
        consec_rotations=$(( consec_rotations + 1 ))
        if [ "$consec_rotations" -gt "$MAX_CONSEC_ROTATIONS" ]; then
            cooldown_until=$(( now + ROTATE_COOLDOWN ))
            consec_rotations=0
            log "still blocked after $MAX_CONSEC_ROTATIONS rotations — backing off ${ROTATE_COOLDOWN}s"
            return
        fi
        rotate_vpn
        # Re-probe straight away so the bar reflects reality rather than
        # showing "blocked" for another 5 minutes.
        bbc_blocked && bbc_state="blocked" || bbc_state="ok"
        ;;
    esac
}

log "started (poll ${POLL_INTERVAL}s, BBC probe ${BBC_PROBE_INTERVAL}s, country $VPN_COUNTRY)"
parse_status
check_bbc_and_maybe_rotate

while true; do
    sleep "$POLL_INTERVAL"
    parse_status
    check_bbc_and_maybe_rotate
done
