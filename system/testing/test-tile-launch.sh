#!/usr/bin/env bash
# test-tile-launch.sh — T-081. What a tile actually runs.
#
#   ./system/testing/test-tile-launch.sh
#
# Extracts commandForTile() and shellQuote() verbatim from
# NavigationController.qml and runs them under Qt's JS engine, then feeds the
# generated command lines to a fake `chromium` to check the argv that really
# reaches the browser.
#
# ---- Why this exists ----
# The three per-service kiosk scripts this replaced were the same flag block
# three times, and TWO HAD SILENTLY ROTTED: a comment inside the
# backslash-continuation chain truncated launch-mubi.sh and launch-channel4.sh
# after four flags, so both opened a bare Chromium with no --kiosk and no URL.
# `bash -n` parsed them happily and nothing else looked. The failure was
# invisible from the config, from the shell, and from a syntax check.
#
# So the argv is now asserted, not assumed. In particular:
#   - a kiosk tile always ends up with --kiosk and --app=<url>
#   - the user's Chromium profile directory is EXACTLY the pre-existing one
#     (getting this wrong logs them out of every service, and the only way back
#     is typing credentials on a TV with a remote)
#   - values from config.json are shell-quoted, because they are interpolated
#     into `sh -c` and after T-082 they are typed in from the couch
set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SRC="$REPO/quickshell/components/NavigationController.qml"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

QML=""
for c in /usr/lib/qt6/bin/qml "$(command -v qml 2>/dev/null)"; do
    [ -n "$c" ] && [ -x "$c" ] && QML="$c" && break
done
[ -n "$QML" ] || { echo "SKIP: no qt6 qml runtime" >&2; exit 0; }

python3 - "$SRC" "$TMP/fns.js" <<'PY'
import io, sys
src = io.open(sys.argv[1], encoding="utf-8").read()
def grab(name):
    marker = "    function %s(" % name
    if marker not in src:
        sys.exit("FAIL: %s() not found — renamed or removed?" % name)
    i = src.index(marker); depth = 0; started = False
    for j in range(i, len(src)):
        if src[j] == "{": depth += 1; started = True
        elif src[j] == "}":
            depth -= 1
            if started and depth == 0: return src[i:j+1]
    sys.exit("FAIL: unbalanced braces in %s()" % name)
io.open(sys.argv[2], "w", encoding="utf-8").write(
    "\n\n".join(grab(n) for n in ["shellQuote", "commandForTile"]))
PY

{
cat <<'HDR'
import QtQuick
Item {
    id: nav
    property int failures: 0
    function eq(label, got, want) {
        const ok = String(got) === String(want)
        if (!ok) nav.failures++
        console.log((ok ? "PASS  " : "FAIL  ") + label)
        if (!ok) { console.log("        got:  " + got); console.log("        want: " + want) }
    }
    function has(label, hay, needle) { eq(label, String(hay).indexOf(needle) >= 0, true) }
HDR
cat "$TMP/fns.js"
cat <<'BODY'
    readonly property string shPath: "/home/camelandpigeon/nuc-tv-shell/apps/launch-kiosk.sh"

    Component.onCompleted: {
        // ---- app tiles pass their command through untouched ----
        eq("app tile: verbatim command",
           commandForTile({ id: "steam", launch: { type: "app", command: "steam -bigpicture" } }),
           "steam -bigpicture")
        eq("app tile: script path untouched",
           commandForTile({ id: "kodi", launch: { type: "app", command: "/x/launch-kodi.sh" } }),
           "/x/launch-kodi.sh")

        // ---- kiosk tiles are built from data ----
        eq("kiosk: youtube, with the TV user agent",
           commandForTile({ id: "youtube", launch: { type: "kiosk",
               url: "https://www.youtube.com/tv", profile: "youtube", userAgent: "tv" } }),
           shPath + " --profile 'youtube' --url 'https://www.youtube.com/tv' --user-agent 'tv'")
        eq("kiosk: channel4, no UA, no VPN",
           commandForTile({ id: "channel4", launch: { type: "kiosk",
               url: "https://www.channel4.com", profile: "channel4" } }),
           shPath + " --profile 'channel4' --url 'https://www.channel4.com'")
        eq("kiosk: mubi takes the VPN exception",
           commandForTile({ id: "mubi", launch: { type: "kiosk",
               url: "https://mubi.com", profile: "mubi", vpnException: true } }),
           shPath + " --profile 'mubi' --url 'https://mubi.com' --vpn-exception")

        // ---- refuse to open a browser with nothing in it ----
        // This is the exact shape of the bug that prompted the ticket.
        eq("kiosk with no url declines",
           commandForTile({ id: "x", launch: { type: "kiosk", profile: "x" } }), "")
        eq("kiosk with no profile declines",
           commandForTile({ id: "x", launch: { type: "kiosk", url: "https://x" } }), "")
        eq("tile with no launch block declines", commandForTile({ id: "x" }), "")
        eq("null tile declines", commandForTile(null), "")
        eq("app tile with no command declines",
           commandForTile({ id: "x", launch: { type: "app" } }), "")

        // ---- shell quoting: these values are interpolated into sh -c ----
        eq("quote: plain", shellQuote("mubi"), "'mubi'")
        eq("quote: spaces stay inside one word", shellQuote("a b"), "'a b'")
        eq("quote: embedded single quote is escaped",
           shellQuote("it's"), "'it'\\''s'")
        has("quote: a semicolon cannot end the command",
            commandForTile({ id: "x", launch: { type: "kiosk",
                url: "https://x; rm -rf ~", profile: "p" } }),
            "'https://x; rm -rf ~'")
        has("quote: backtick stays literal",
            commandForTile({ id: "x", launch: { type: "kiosk",
                url: "https://x`id`", profile: "p" } }),
            "'https://x`id`'")

        console.log(nav.failures === 0 ? "\nJS: ALL PASS" : "\nJS: " + nav.failures + " FAILURE(S)")
        Qt.exit(nav.failures === 0 ? 0 : 1)
    }
}
BODY
} > "$TMP/harness.qml"

QT_QPA_PLATFORM=offscreen QT_LOGGING_RULES='qt.*=false' QT_ASSUME_STDERR_HAS_CONSOLE=1 \
    "$QML" "$TMP/harness.qml" 2>&1 | sed 's/^qml: //'
js_rc="${PIPESTATUS[0]}"

# ---- and what the browser actually receives ----
mkdir -p "$TMP/bin"
cat > "$TMP/bin/chromium" <<'FAKE'
#!/usr/bin/env bash
for a in "$@"; do echo "$a"; done
FAKE
chmod +x "$TMP/bin/chromium"

echo ""
fails=0
check_argv() {
    local label="$1" needle="$2"; shift 2
    if PATH="$TMP/bin:$PATH" "$REPO/apps/launch-kiosk.sh" "$@" 2>/dev/null | grep -qxF -- "$needle"; then
        echo "PASS  $label"
    else
        echo "FAIL  $label  (missing: $needle)"; fails=$((fails + 1))
    fi
}
for svc in youtube:https://www.youtube.com/tv channel4:https://www.channel4.com mubi:https://mubi.com; do
    p="${svc%%:*}"; u="${svc#*:}"
    check_argv "argv/$p: --kiosk present"        "--kiosk"                          --profile "$p" --url "$u"
    check_argv "argv/$p: the URL is passed"      "--app=$u"                         --profile "$p" --url "$u"
    check_argv "argv/$p: the EXISTING profile"   "--user-data-dir=$HOME/.config/chromium-$p" --profile "$p" --url "$u"
    check_argv "argv/$p: hardware decode"        "--ignore-gpu-blocklist"           --profile "$p" --url "$u"
done
# A missing URL must be an error, not a bare browser window.
if PATH="$TMP/bin:$PATH" "$REPO/apps/launch-kiosk.sh" --profile mubi >/dev/null 2>&1; then
    echo "FAIL  a kiosk with no --url must not launch"; fails=$((fails + 1))
else
    echo "PASS  a kiosk with no --url refuses to launch"
fi

echo ""
[ "$js_rc" = "0" ] && [ "$fails" = "0" ] && { echo "ALL PASS"; exit 0; }
echo "FAILURES"; exit 1
