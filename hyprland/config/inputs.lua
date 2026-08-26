-- nuc-tv-shell input config — T-006
-- Primary input device is a Rii mini wireless keyboard (built-in touchpad), used from the
-- couch. The user owns two: an i8 and an i25. The i25 is the one that enumerates as USB
-- 1997:2433 / "  AirMouse" (user-confirmed 2026-08-25) and it was the only one paired when
-- this was set. Both units are German QWERTZ (user-confirmed), so kb_layout below is
-- deliberately left global rather than scoped — do not "fix" it into a per-device rule.
-- If they ever do need to differ, hl.device{ name = "--airmouse", kb_layout = ... } works;
-- pair the i8 first to read its device name, which is not known here.
-- See CLAUDE.md's input section.

hl.config({
    input = {
        kb_layout      = "de", -- German QWERTZ, to match the physical legends on the couch
                                -- keyboard (user-reported model: Rii i25, not the i8 this file's header
                                -- claimed). This deliberately overrides localectl's X11 layout, which is
                                -- still "us" system-wide — Hyprland's own setting is what the Wayland
                                -- session uses, and the LC_* block is already de_DE. Changing the
                                -- system/VC keymap needs root, so it is a separate manual step and the
                                -- tty console stays US until someone does it.
        sensitivity    = 1.0,  -- max libinput normalized sensitivity. Confirmed on-hardware the Rii i8's
                                -- touchpad felt unusably slow at the default (0) — even a mid value (0.3)
                                -- wasn't enough. If 1.0 still isn't enough for someone, next lever is a
                                -- per-device raw multiplier override, not this global knob.
        accel_profile  = "flat",
        repeat_rate    = 18,   -- 75% speed of default 25Hz repeat rate
        repeat_delay   = 450,  -- ms delay before key repeat kicks in

        touchpad = {
            natural_scroll = false,
            tap_to_click   = true, -- confirmed correct key via hyprctl configerrors: hyphenated
                                    -- "tap-to-click" (native hyprlang string) is NOT valid here,
                                    -- the Lua binding wants the underscored form.
        },
    },
})
