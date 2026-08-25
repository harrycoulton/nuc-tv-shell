#!/usr/bin/env bash
# launch-kiosk.sh — one Chromium kiosk launcher for every web service (T-081).
#
#   launch-kiosk.sh --profile mubi --url https://mubi.com [--user-agent tv]
#                   [--vpn-exception]
#
# Replaces apps/launch-youtube.sh, launch-channel4.sh and launch-mubi.sh, which
# were the same flag block three times over and differed only in these four
# things. The old scripts are kept for now as the rollback; nothing references
# them.
#
# ---- Why one script and not three ----
# Not tidiness. Two of the three had SILENTLY ROTTED. In launch-mubi.sh and
# launch-channel4.sh an explanatory comment had been placed INSIDE the
# backslash-continuation chain:
#
#     --password-store=basic \
#     # 1, not 2. The 2 was chosen when ...
#     --force-device-scale-factor=1 \
#
# Line continuation joins the lines BEFORE the `#` is considered, so everything
# from the comment onward was cut off. Both launched Chromium with four flags
# and NO `--kiosk --app=<url>` at all: a bare browser window, no URL, no VA-API,
# no h264 extension, and a window class of plain "Chromium" that the placement
# rules could not match. `bash -n` parses it happily. Introduced by 7de99da,
# which touched all three and only got away with it in launch-youtube.sh.
#
# Three copies meant three chances to rot and no single place to notice. This
# file builds the argument list as an ARRAY, so a stray comment cannot truncate
# it and a missing URL is an error rather than a silent bare window.
set -uo pipefail

PROFILE=""
URL=""
USER_AGENT=""
VPN_EXCEPTION=0

while [ $# -gt 0 ]; do
    case "$1" in
        --profile)       PROFILE="${2:-}"; shift 2 ;;
        --url)           URL="${2:-}"; shift 2 ;;
        --user-agent)    USER_AGENT="${2:-}"; shift 2 ;;
        --vpn-exception) VPN_EXCEPTION=1; shift ;;
        --) shift; break ;;
        *)  echo "launch-kiosk.sh: unknown argument: $1" >&2; exit 2 ;;
    esac
done

# Both are fatal. A kiosk with no URL is the exact failure mode this script
# exists to make impossible — fail loudly instead of opening a blank browser.
[ -n "$PROFILE" ] || { echo "launch-kiosk.sh: --profile is required" >&2; exit 2; }
[ -n "$URL" ]     || { echo "launch-kiosk.sh: --url is required" >&2; exit 2; }

# ⚠ THE PROFILE PATH IS LOAD-BEARING. These directories hold the user's actual
# logins for each service. The three old scripts used
# "$HOME/.config/chromium-<name>" and the live directories are
# chromium-youtube, chromium-channel4, chromium-mubi and chromium-geforcenow.
# Deriving anything else here silently signs the user out of everything and the
# only fix is re-entering credentials on a TV with a remote. Do not "tidy" this
# into ~/.local/share or a per-service subdirectory.
PROFILE_DIR="$HOME/.config/chromium-$PROFILE"

# A TV user agent, for services that gate their 10-foot UI behind one. YouTube
# needs it to serve /tv; the others must NOT have it or they serve a mobile or
# unsupported-browser page.
UA_TV="Mozilla/5.0 (SMART-TV; LINUX; Tizen 6.0) AppleWebKit/537.36 (KHTML, like Gecko) 76.0.3809.146/6.0 TV Safari/537.36"

# An ARRAY, deliberately — see the header. Nothing here can be truncated by a
# comment, and a flag with an empty value is visible rather than merged into
# its neighbour.
args=(
    --user-data-dir="$PROFILE_DIR"
    --no-first-run
    --no-default-browser-check
    --password-store=basic
)

# 1, not 2. The 2 was chosen when this box drove the panel at 3840x2160, to stop
# a 1080p-targeted TV UI rendering at half its intended physical size. T-066
# moved the display to 1920x1080, so 1:1 IS the intended size now and the old
# factor made everything twice too big — the user's call, 2026-08-21. If the
# display mode changes again, this is the one place it changes.
args+=( --force-device-scale-factor=1 )

# Hardware decode. VaapiIgnoreDriverChecks is needed because the driver reports
# capabilities the checks reject; the force-h264 extension makes services offer
# a codec the iGPU can actually decode rather than VP9/AV1 in software.
args+=(
    --enable-features=VaapiVideoDecoder,VaapiVideoEncoder,VaapiIgnoreDriverChecks,CanvasOopRasterization
    --ignore-gpu-blocklist
    --enable-gpu-rasterization
    --enable-zero-copy
    --load-extension="/home/camelandpigeon/nuc-tv-shell/extensions/force-h264"
    --autoplay-policy=no-user-gesture-required
)

case "$USER_AGENT" in
    tv) args+=( --user-agent="$UA_TV" ) ;;
    "") ;;
    *)  args+=( --user-agent="$USER_AGENT" ) ;;
esac

# Fullscreen comes from --kiosk, NOT from a window rule — window rules cannot
# set fullscreen on this Hyprland build (see hyprland/config/windowrules.lua).
args+=( --kiosk --app="$URL" )

if [ "$VPN_EXCEPTION" = "1" ]; then
    # NOT exec'd: something has to outlive chromium to put the VPN back, so the
    # shell stays in the foreground and the EXIT trap runs. Same pattern as the
    # old launch-mubi.sh and launch-geforcenow.sh.
    source "$(dirname "${BASH_SOURCE[0]}")/../vpn/vpn-exception.sh"
    trap vpn_exception_end EXIT
    vpn_exception_start || true
    chromium "${args[@]}" "$@"
else
    exec chromium "${args[@]}" "$@"
fi
