-- nuc-tv-shell input config — T-006
-- Primary input device is the Rii i8 mini wireless keyboard (QWERTY + built-in touchpad),
-- used from the couch. See CLAUDE.md's input section.

hl.config({
    input = {
        kb_layout      = "us", -- matches this machine's system locale (localectl: us); CLAUDE.md floated
                                -- UK as a maybe, but there's no UK hardware/locale reason to override the
                                -- system default here — revisit if a UK keyboard actually shows up.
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
