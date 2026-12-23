-- Look and feel configuration
local pink = "rgba(c89bb5dd)"
local muted = "rgba(49414ccc)"

hl.config({
    general = {
        gaps_in = 3,
        gaps_out = 8,
        border_size = 1,
        extend_border_grab_area = 10,
        resize_on_border = true,
        col = {
            active_border = pink,
            inactive_border = muted,
        },
    },
    group = {
        col = {
            border_active = pink,
            border_inactive = muted,
            border_locked_active = pink,
            border_locked_inactive = muted,
        },
        groupbar = {
            col = {
                active = pink,
                inactive = muted,
                locked_active = pink,
                locked_inactive = muted,
            },
        },
    },
    decoration = {
        dim_special = 0.0,
        rounding = 10,
        active_opacity = 0.95,
        inactive_opacity = 0.85,
        fullscreen_opacity = 1,
        glow = { enabled = false },
        blur = {
            size = 5,
            passes = 4,
            special = false,
        },
    },
})
