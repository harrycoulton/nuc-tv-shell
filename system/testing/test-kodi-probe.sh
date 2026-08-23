#!/usr/bin/env bash
# test-kodi-probe.sh — exercise kodi_is_playing() against a fake Kodi webserver.
#
# That function guards two destructive things: nord-monitor.sh rotating the
# tunnel, and vpn-exception.sh dropping it outright. Both would kill playback
# mid-stream. It fails in the direction that does NOT announce itself — a false
# "not playing" just quietly stops guarding — so it gets a test rather than a
# comment claiming it works.
#
#   ./system/testing/test-kodi-probe.sh            # test the working tree
#   ./system/testing/test-kodi-probe.sh HEAD~1     # test an older revision
#
# No root, no VPN, no Kodi: it binds a fake JSON-RPC server on 127.0.0.1:8080
# and points a throwaway $HOME at a fake guisettings.xml, so it touches neither
# the real profiles nor the real network.
set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
REV="${1:-}"
TMP="$(mktemp -d)"
trap 'for p in ${SERVER_PID:-}; do kill "$p" 2>/dev/null; done; rm -rf "$TMP"' EXIT

if ss -ltn 2>/dev/null | grep -qw 8080; then
    echo "  something is already listening on 8080 (Kodi itself?). Close it and re-run." >&2
    exit 2
fi

# ---- the function under test ----------------------------------------------
# Pulled out with awk rather than sourced: vpn-exception.sh is a library with
# side effects and nord-monitor.sh is a daemon with a `while true` in it.
SRC="$TMP/subject.sh"
if [ -n "$REV" ]; then
    git -C "$REPO" show "$REV:vpn/vpn-exception.sh" > "$TMP/rev.sh" || exit 2
    awk '/^kodi_is_playing\(\) \{/,/^\}/' "$TMP/rev.sh" > "$SRC"
    echo "  subject: vpn/vpn-exception.sh at $REV"
else
    awk '/^kodi_is_playing\(\) \{/,/^\}/' "$REPO/vpn/vpn-exception.sh" > "$SRC"
    echo "  subject: vpn/vpn-exception.sh (working tree)"
fi
[ -s "$SRC" ] || { echo "  could not extract kodi_is_playing()" >&2; exit 2; }

# ---- a fake profile, with the password blanked the way a restore leaves it --
export HOME="$TMP/home"
mkdir -p "$HOME/.kodi/userdata"
cat > "$HOME/.kodi/userdata/guisettings.xml" <<'XML'
<settings version="2">
    <setting id="services.webserverusername">camelAndPigeon</setting>
    <setting id="services.webserverpassword"></setting>
</settings>
XML

# ---- the fake Kodi ---------------------------------------------------------
cat > "$TMP/server.py" <<'PY'
import sys, json
from http.server import BaseHTTPRequestHandler, HTTPServer
MODE = sys.argv[1]   # playing | playing-pretty | idle | 401
class H(BaseHTTPRequestHandler):
    def do_POST(self):
        self.rfile.read(int(self.headers.get('Content-Length', 0)))
        if MODE == '401':
            self.send_response(401)
            self.send_header('WWW-Authenticate', 'Basic realm="kodi"')
            self.end_headers(); self.wfile.write(b'Unauthorized'); return
        result = [{"playerid": 1, "type": "video"}] if MODE.startswith('playing') else []
        # Kodi answers compact; 'playing-pretty' proves the matcher does not
        # depend on that.
        sep = (', ', ': ') if MODE == 'playing-pretty' else (',', ':')
        body = json.dumps({"id": 1, "jsonrpc": "2.0", "result": result}, separators=sep).encode()
        self.send_response(200)
        self.send_header('Content-Type', 'application/json')
        self.send_header('Content-Length', str(len(body)))
        self.end_headers(); self.wfile.write(body)
    def log_message(self, *a): pass
HTTPServer(('127.0.0.1', 8080), H).serve_forever()
PY

SERVER_PID=""
serve() {
    # >/dev/null matters: without it the `$(serve ...)` substitution waits for
    # the server's stdout to close, which never happens, and the test hangs.
    python3 "$TMP/server.py" "$1" >/dev/null 2>&1 &
    SERVER_PID=$!
    for _ in $(seq 40); do
        curl -s -o /dev/null --max-time 1 -X POST http://127.0.0.1:8080/jsonrpc && return
        sleep 0.1
    done
}
unserve() { [ -n "$SERVER_PID" ] && kill "$SERVER_PID" 2>/dev/null; wait "$SERVER_PID" 2>/dev/null; SERVER_PID=""; }

# ---- the cases -------------------------------------------------------------
pass=0; fail=0
expect() { # expect <want 0|1> <label> [mode]
    local want=$1 label=$2 mode=${3:-}
    [ -n "$mode" ] && serve "$mode"
    # shellcheck source=/dev/null
    ( set +u; . "$SRC"; KODI_PROBE_WARNED=0; kodi_is_playing ) >/dev/null 2>&1
    local got=$?
    [ -n "$mode" ] && unserve
    if [ "$got" -eq "$want" ]; then
        printf '  PASS  %-44s (rc=%s)\n' "$label" "$got"; pass=$((pass+1))
    else
        printf '  FAIL  %-44s (rc=%s, wanted %s)\n' "$label" "$got" "$want"; fail=$((fail+1))
    fi
}

printf '\n  0 = playing, or cannot tell (defer)   1 = definitely not playing (proceed)\n\n'

expect 1 "nothing listening -> not playing"
expect 0 "200, a player active -> playing"              playing
expect 0 "200, whitespace in the JSON -> playing"       playing-pretty
expect 1 "200, no player -> not playing"                idle
# The one that matters. A box restored from this repo has a BLANK webserver
# password (capture-config.sh redacts it), so every probe 401s. Reading that as
# "not playing" is what let the VPN drop mid-stream.
expect 0 "401, the blank-password case -> cannot tell"  401

# ---- the two copies must not drift ----------------------------------------
# kodi_is_playing() is duplicated in nord-monitor.sh on purpose (that file is a
# daemon with its own `while true`, not a library). Duplicated code drifts, and
# only one of the two is exercised above — so check they still agree.
if [ -z "$REV" ]; then
    awk '/^kodi_is_playing\(\) \{/,/^\}/' "$REPO/vpn/nord-monitor.sh" > "$TMP/monitor.sh"
    # The two differ only in how they report the "cannot tell" warning: the
    # daemon has log(), the library echoes to stderr. Compare everything else.
    strip() { grep -vE 'log "Kodi webserver|echo "\[vpn-exception\] Kodi webserver' "$1"; }
    if diff -q <(strip "$SRC") <(strip "$TMP/monitor.sh") >/dev/null; then
        printf '  PASS  %-44s\n' "nord-monitor.sh's copy is in step"
        pass=$((pass+1))
    else
        printf '  FAIL  %-44s\n' "nord-monitor.sh's copy has DRIFTED"
        diff <(strip "$SRC") <(strip "$TMP/monitor.sh") | sed 's/^/        /'
        fail=$((fail+1))
    fi
fi

printf '\n  %d passed, %d failed\n\n' "$pass" "$fail"
[ "$fail" -eq 0 ] || printf '  (try: %s HEAD~1 — the pre-2026-08-23 code fails the 401 and whitespace cases)\n\n' "$0"
exit $(( fail > 0 ))
