#!/usr/bin/env bash
# Channel 4 TV launcher with Intel VA-API hardware acceleration & H.264 forcing
exec chromium \
  --user-data-dir="$HOME/.config/chromium-channel4" \
  --no-first-run \
  --no-default-browser-check \
  --password-store=basic \
  --enable-features=VaapiVideoDecoder,VaapiVideoEncoder,VaapiIgnoreDriverChecks,CanvasOopRasterization \
  --ignore-gpu-blocklist \
  --enable-gpu-rasterization \
  --enable-zero-copy \
  --load-extension="/home/camelandpigeon/nuc-tv-shell/extensions/force-h264" \
  --autoplay-policy=no-user-gesture-required \
  --kiosk --app=https://www.channel4.com "$@"
