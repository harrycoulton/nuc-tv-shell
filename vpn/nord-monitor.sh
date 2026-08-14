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

# ---------------------------------------------------------------------------
# Kodi playback check — credentials read from whichever profile exists rather
# than hardcoded, so no password lands in the repo.
# ---------------------------------------------------------------------------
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

    local resp
    resp=$(curl -s --max-time 4 -u "$user:$pass" -H 'Content-Type: application/json' \
        -d '{"jsonrpc":"2.0","id":1,"method":"Player.GetActivePlayers"}' \
        http://127.0.0.1:8080/jsonrpc 2>/dev/null)
    # Non-empty result array == something is playing.
    echo "$resp" | grep -q '"result":\[{' && return 0
    return 1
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

        local ping_out
        ping_out=$(ping -c 1 -W 2 1.1.1.1 2>/dev/null | grep -i "time=" | awk -F'time=' '{print $2}' | awk '{print $1}')
        [ -n "$ping_out" ] && latency=$(printf "%.0f" "$ping_out" 2>/dev/null || echo 0)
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
    if [ "$is_connected" = false ] && [ $(( now - last_reconnect_attempt )) -ge "$RECONNECT_RETRY" ]; then
        last_reconnect_attempt=$now
        log "VPN DISCONNECTED — reconnecting to $VPN_COUNTRY (kill switch is holding traffic)"
        nordvpn connect "$VPN_COUNTRY" >/dev/null 2>&1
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
