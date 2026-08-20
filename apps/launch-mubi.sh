#!/usr/bin/env bash
# MUBI TV launcher with Intel VA-API hardware acceleration & H.264 forcing
#
# Not exec'd (unlike the old version) despite the name suggesting otherwise:
# Mubi runs VPN-free (see vpn/vpn-exception.sh, and launch-geforcenow.sh for
# the same pattern) — something has to stay alive after chromium exits to put
# the VPN back, so the shell process sticks around in the foreground instead
# of being replaced by exec.
set -uo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../vpn/vpn-exception.sh"
trap vpn_exception_end EXIT

vpn_exception_start || true
chromium \
  --user-data-dir="$HOME/.config/chromium-mubi" \
  --no-first-run \
  --no-default-browser-check \
  --password-store=basic \
  # 1, not 2. The 2 was chosen when this box drove the panel at 3840x2160,
  # to stop a 1080p-targeted TV UI rendering at half its intended physical
  # size. T-066 moved the display to 1920x1080, so 1:1 IS the intended size
  # now and the old factor made everything twice too big — the user's call,
  # 2026-08-21. If the display mode ever changes again, this number and
  # launch-youtube.sh's have to change with it.
  --force-device-scale-factor=1 \
  --enable-features=VaapiVideoDecoder,VaapiVideoEncoder,VaapiIgnoreDriverChecks,CanvasOopRasterization \
  --ignore-gpu-blocklist \
  --enable-gpu-rasterization \
  --enable-zero-copy \
  --load-extension="/home/camelandpigeon/nuc-tv-shell/extensions/force-h264" \
  --autoplay-policy=no-user-gesture-required \
  --kiosk --app=https://mubi.com "$@"
