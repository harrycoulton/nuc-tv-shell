#!/usr/bin/env bash
# YouTube TV (leanback) launcher — Intel VA-API hardware acceleration,
# H.264 forcing, TV user-agent, and 10-foot UI scaling.
#
# --user-agent is LOAD-BEARING. Without it youtube.com/tv detects a desktop
# browser and redirects straight to the desktop site. Verified on-hardware
# 2026-08-14 by reading the settled URL out of Chromium's remote debugging
# port:
#     default UA     -> https://www.youtube.com/?app=desktop&sbb=1&feature=...
#     Tizen TV UA    -> https://www.youtube.com/tv#/
# A Samsung Tizen string is used because leanback is served to smart TVs, and
# this NUC happens to be driving a Samsung panel anyway.
UA_TV="Mozilla/5.0 (SMART-TV; LINUX; Tizen 6.0) AppleWebKit/537.36 (KHTML, like Gecko) 76.0.3809.146/6.0 TV Safari/537.36"

# --force-device-scale-factor is also load-bearing on this panel. The leanback
# UI targets a 1920x1080 TV; rendered 1:1 on a 3840x2160 screen every element
# is half the intended physical size and unreadable from the couch. Scaling by
# 2 makes the page lay out as 1080p and paint at native 4K, which is exactly
# what a real 4K TV does.
exec chromium \
  --user-data-dir="$HOME/.config/chromium-youtube" \
  --no-first-run \
  --no-default-browser-check \
  --password-store=basic \
  --user-agent="$UA_TV" \
  --force-device-scale-factor=2 \
  --enable-features=VaapiVideoDecoder,VaapiVideoEncoder,VaapiIgnoreDriverChecks,CanvasOopRasterization \
  --ignore-gpu-blocklist \
  --enable-gpu-rasterization \
  --enable-zero-copy \
  --load-extension="/home/camelandpigeon/nuc-tv-shell/extensions/force-h264" \
  --autoplay-policy=no-user-gesture-required \
  --kiosk --app=https://www.youtube.com/tv "$@"
