#!/usr/bin/env bash
# vpn/nord-monitor.sh — T-004: NordVPN status poller & latency daemon
# Continuously queries nordvpn CLI and writes real-time status to /tmp/vpn-status.json

STATUS_FILE="/tmp/vpn-status.json"

parse_status() {
    local raw_status raw_settings
    raw_status=$(nordvpn status 2>/dev/null || echo "Status: Disconnected")
    raw_settings=$(nordvpn settings 2>/dev/null || echo "")

    local is_connected=false
    local status="Disconnected"
    local country="-"
    local city="-"
    local server="-"
    local ip="-"
    local proto="-"
    local killswitch=false
    local latency=0

    if echo "$raw_status" | grep -iq "Status: Connected"; then
        is_connected=true
        status="Connected"
        country=$(echo "$raw_status" | grep -i "Country:" | cut -d ':' -f2- | xargs)
        city=$(echo "$raw_status" | grep -i "City:" | cut -d ':' -f2- | xargs)
        server=$(echo "$raw_status" | grep -i "Current server:" | cut -d ':' -f2- | xargs)
        ip=$(echo "$raw_status" | grep -i "Server IP:" | cut -d ':' -f2- | xargs)
        proto=$(echo "$raw_status" | grep -i "Current technology:" | cut -d ':' -f2- | xargs)
        if [ -z "$proto" ]; then
            proto=$(echo "$raw_status" | grep -i "Current protocol:" | cut -d ':' -f2- | xargs)
        fi

        # Measure ping latency
        local ping_out
        ping_out=$(ping -c 1 -W 2 1.1.1.1 2>/dev/null | grep -i "time=" | awk -F'time=' '{print $2}' | awk '{print $1}')
        if [ -n "$ping_out" ]; then
            latency=$(printf "%.0f" "$ping_out" 2>/dev/null || echo 0)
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
  "timestamp": $(date +%s)
}
EOF
    mv "$STATUS_FILE.tmp" "$STATUS_FILE"
}

# Run immediately once
parse_status

# Daemon loop (runs every 10 seconds)
while true; do
    sleep 10
    parse_status
done
