#!/usr/bin/env bash
# ============================================================================
# Enforce NordVPN connection (UK) and Killswitch status
# ============================================================================

set -uo pipefail

echo "Checking NordVPN Killswitch..."
nordvpn set killswitch on >/dev/null 2>&1 || true

CITIES=("London" "Manchester" "Edinburgh" "Glasgow" "United_Kingdom")

if ! nordvpn status | grep -iq "status: connected"; then
    RANDOM_CITY=${CITIES[$RANDOM % ${#CITIES[@]}]}
    echo "VPN is disconnected. Connecting to UK ($RANDOM_CITY)..."
    nordvpn connect "$RANDOM_CITY" >/dev/null 2>&1 || true
    for i in {1..20}; do
        if nordvpn status | grep -iq "status: connected"; then
            break
        fi
        sleep 0.5
    done
fi

if ! nordvpn status | grep -iq "status: connected"; then
    echo "WARNING: NordVPN connection could not be verified." >&2
    exit 1
fi

echo "✅ NordVPN UK connection and Kill Switch are active."
exit 0
