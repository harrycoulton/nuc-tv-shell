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

# --force-device-scale-factor is 1 as of 2026-08-21, and the history matters
# because this is the second time the number has had to move.
#
# The leanback UI targets a 1920x1080 TV. When this box drove the panel at
# 3840x2160, rendering it 1:1 made every element half its intended physical
# size, so the flag was set to 2 to lay the page out as 1080p and paint it at
# native 4K — exactly what a real 4K TV does. T-066 then moved the display to
# 1920x1080 (the apps that were NOT the shell had become unreadable), which
# makes 1:1 the intended size already and left the 2 rendering everything at
# double scale in a 960x540 layout. The user called it: back to 1.
#
# So this flag is not a preference, it is a function of the display mode. If
# the mode changes again, this number and the ones in launch-mubi.sh and
# launch-channel4.sh change with it.
exec chromium \
  --user-data-dir="$HOME/.config/chromium-youtube" \
  --no-first-run \
  --no-default-browser-check \
  --password-store=basic \
  --user-agent="$UA_TV" \
  --force-device-scale-factor=1 \
  --enable-features=VaapiVideoDecoder,VaapiVideoEncoder,VaapiIgnoreDriverChecks,CanvasOopRasterization \
  --ignore-gpu-blocklist \
  --enable-gpu-rasterization \
  --enable-zero-copy \
  --load-extension="/home/camelandpigeon/nuc-tv-shell/extensions/force-h264" \
  --autoplay-policy=no-user-gesture-required \
  --kiosk --app=https://www.youtube.com/tv "$@"
