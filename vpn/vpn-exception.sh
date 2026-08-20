#!/usr/bin/env bash
# vpn/vpn-exception.sh — temporarily drop VPN protection (tunnel + kill switch)
# around one foreground app, for services that need a direct connection
# (GeForce NOW's latency-sensitive streaming, Mubi's regional catalogue).
#
# Sourced by apps/launch-geforcenow.sh and apps/launch-mubi.sh, same pattern
# as freeze-background.sh: two functions, wired up with `trap ... EXIT` so the
# VPN comes back even if the app crashes or is killed.
#
# ---------------------------------------------------------------------------
# WHY THIS CAN'T BE A PLAIN `nordvpn disconnect` / `nordvpn connect` PAIR
# ---------------------------------------------------------------------------
# vpn/nord-monitor.sh runs continuously and, by design (see its own comments —
# "we always need to be on one"), reconnects within ~30s of any disconnect it
# sees as unintentional, and the kill switch (enforce-vpn.sh) blocks all
# traffic while disconnected. A bare disconnect would either get silently
# fought by the monitor, or leave the app with no network at all. This file
# is the coordination point: it drops a sentinel the monitor checks (see the
# guard added at the top of nord-monitor.sh's reconnect branch) so it backs
# off deliberately instead of "helpfully" undoing the exception.
#
# ---------------------------------------------------------------------------
# REFERENCE-COUNTED, NOT A BOOLEAN
# ---------------------------------------------------------------------------
# GeForce NOW and Mubi could both be open at once (different workspaces).
# One sentinel file per holder (named by PID) under EXC_DIR, so the second
# app's exit does not reconnect the VPN out from under the first.
#
# ---------------------------------------------------------------------------
# NEVER DROP THE TUNNEL WHILE KODI IS PLAYING
# ---------------------------------------------------------------------------
# Same hazard nord-monitor.sh's kodi_is_playing() guard exists for (see that
# file): tearing down the tunnel kills any debrid stream mid-playback. A
# disconnect is strictly worse than the rotation that guard was built for —
# rotation keeps a tunnel up throughout, this removes it. Duplicated here
# (not sourced from nord-monitor.sh) because that script is a standalone
# daemon loop, not a library — pulling it in would run its `while true` too.

EXC_DIR="/tmp/vpn-exception.d"
VPN_COUNTRY="United_Kingdom"   # must match nord-monitor.sh — see its own note
                                # on why "uk" is silently wrong here.

# Counts only holders whose PID is still alive, pruning dead ones as it goes.
#
# Found live 2026-08-18, testing this file directly: a holder that never
# reaches its own vpn_exception_end (killed -9, crashed, or — as happened
# here — a test script that called start without a matching end) leaves its
# PID file behind forever. Without this, that ONE stale file permanently
# wedges the reference count above zero, and no future launch's end() ever
# restores VPN again — exactly the "box left without a VPN" state
# nord-monitor.sh's own comments say must never happen. Real state (kill -0)
# beats a stale count on disk every time — same principle as CLAUDE.md rule 3.
live_holder_count() {
    local f pid count=0
    for f in "$EXC_DIR"/*; do
        [ -f "$f" ] || continue
        pid=$(basename "$f")
        if kill -0 "$pid" 2>/dev/null; then
            count=$(( count + 1 ))
        else
            rm -f "$f"
        fi
    done
    echo "$count"
}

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
    echo "$resp" | grep -q '"result":\[{' && return 0
    return 1
}

# Marks us as a holder. Actually drops VPN+killswitch only for the first
# concurrent holder. Returns 1 (and does NOT drop VPN) if Kodi is mid-stream
# — caller should still launch the app, just over the tunnel, and warn.
vpn_exception_start() {
    mkdir -p "$EXC_DIR"
    : > "$EXC_DIR/$$"

    if kodi_is_playing; then
        echo "[vpn-exception] Kodi is playing — leaving VPN up, launching over the tunnel instead" >&2
        rm -f "$EXC_DIR/$$"
        return 1
    fi

    local holders
    holders=$(live_holder_count)
    if [ "$holders" -eq 1 ]; then
        echo "[vpn-exception] dropping VPN + kill switch..." >&2
        nordvpn set killswitch off >/dev/null 2>&1
        nordvpn set autoconnect off >/dev/null 2>&1
        nordvpn disconnect >/dev/null 2>&1
        local i
        for i in $(seq 1 10); do
            nordvpn status 2>/dev/null | grep -iq "Status: Disconnected" && break
            sleep 0.5
        done
    fi
    return 0
}

# Releases our hold; only the LAST holder to exit actually restores VPN.
vpn_exception_end() {
    rm -f "$EXC_DIR/$$"
    local remaining
    remaining=$(live_holder_count)
    [ "$remaining" -gt 0 ] && return 0

    echo "[vpn-exception] restoring VPN + kill switch..." >&2
    nordvpn set autoconnect on >/dev/null 2>&1
    nordvpn connect "$VPN_COUNTRY" >/dev/null 2>&1
    local i
    for i in $(seq 1 20); do
        nordvpn status 2>/dev/null | grep -iq "Status: Connected" && break
        sleep 0.5
    done
    nordvpn set killswitch on >/dev/null 2>&1

    if ! nordvpn status 2>/dev/null | grep -iq "Status: Connected"; then
        echo "[vpn-exception] WARNING: VPN did not reconnect — check nordvpn status" >&2
    fi
}
