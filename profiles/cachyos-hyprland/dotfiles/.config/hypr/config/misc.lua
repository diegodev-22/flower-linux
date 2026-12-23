hl.config({
    dwindle = {
        preserve_split = true,
    },
    ecosystem = {
        no_update_news = true,
        no_donation_nag = true,
    },
    misc = {
        col = {
            splash = CACHYLGREEN,
        },
        middle_click_paste = false,
        -- Keep a terminal and the windows it launches independently manageable.
        enable_swallow = false,
    },
    cursor = {
        enable_hyprcursor = false,
        sync_gsettings_theme = true,
    },
    xwayland = {
        force_zero_scaling = true
    },
})
