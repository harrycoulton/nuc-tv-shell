-- nuc-tv-shell monitor config — T-006
-- Monitor wiki: https://wiki.hypr.land/Configuring/Basics/Monitors/
--
-- CLAUDE.md/TICKETS.md assumed 1080p. Confirmed on-hardware (2026-08-13, TV
-- attached to DP-1) that the actual panel is a Samsung 4K TV, 3840x2160.
--
-- 4K@60 RESOLVED 2026-08-14: it was the TV's HDMI *port*, not a TV setting.
--
-- History, because two earlier sessions got this wrong and the wrong theory
-- kept getting re-recorded as fact:
--
--   The box sat at 3840x2160@30 for days. `hyprctl monitors` listed
--   3840x2160@60 under availableModes, so the mode list was read as proof the
--   panel could do 60 and the blame was put on Samsung's per-input
--   "HDMI UHD Color" toggle (Settings -> General -> External Device Manager).
--   That toggle was never found in the TV's menus, because it was never the
--   problem.
--
--   Decoding the actual EDID settled it. On the old port the sink reported:
--     - Maximum TMDS clock: 300 MHz  (HDMI 1.4 level; 4K@60 needs ~594 MHz)
--     - highest 4K modes: 3840x2160 @ 30/25/24 only — no 60, no 50
--     - NO HDMI Forum Vendor-Specific Data Block at all, i.e. the sink was
--       not signalling HDMI 2.0 in any form
--     - no YCbCr 4:2:0 block, so not even a subsampled route to 4K@60
--     - CEC source physical address 3.0.0.0 -> plugged into TV's HDMI 3
--
--   The 3840x2160@60 entry in availableModes was a PHANTOM: the kernel
--   synthesises extra modes from the EDID's frequency-range descriptor
--   (24-75 Hz, max pixel clock 300 MHz) and lists combinations the link
--   cannot actually carry. Hyprland therefore accepted `mode = @60` without
--   error and silently committed @30 — no aquamarine error because nothing
--   was malformed, the mode was simply unreachable.
--
--   LESSON: availableModes is not a capability list. Decode the EDID
--   (`edid-decode /sys/class/drm/card1-DP-1/edid`) before theorising about
--   why a mode won't apply. Look for the HDMI Forum VSDB and the max TMDS
--   character rate — those are the ground truth.
--
--   Fix was physical: moved the cable to the TV's HDMI 1. That port presents
--   a completely different EDID — HDMI Forum VSDB present, "Maximum TMDS
--   Character Rate: 600 MHz", SCDC Present, VIC 97 (4K@60) and VIC 96
--   (4K@50) natively advertised, 4K@60 as the preferred timing, CEC address
--   now 1.0.0.0. Verified committed: 3840x2160@60.00000.
--
-- Note for future debugging: this TV's HDMI inputs are NOT equivalent. HDMI 3
-- is a genuinely HDMI-1.4-only input. If 4K@60 ever regresses, check which
-- port the cable is in before touching anything in software.
--
-- Also worth knowing: the NUC (NUC7i5BNK) exposes the TV on connector DP-1,
-- while its own card1-HDMI-A-1 connector reads "disconnected" — so the signal
-- path runs through the USB-C/Thunderbolt output. That did NOT turn out to be
-- a bottleneck (4K@60 works over it), but it's the first thing to re-check if
-- bandwidth problems reappear.
hl.monitor({
    output   = MONITOR1,
    mode     = "3840x2160@60",
    position = "auto",
    scale    = "auto",
})
