#!/usr/bin/env bash
# Channel 4 TV launcher with Intel VA-API hardware acceleration & H.264 forcing
exec chromium \
  --user-data-dir="$HOME/.config/chromium-channel4" \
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
  --kiosk --app=https://www.channel4.com "$@"
