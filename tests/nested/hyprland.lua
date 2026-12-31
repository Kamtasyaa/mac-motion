-- Test compositor: no real screen, no autostart, nothing shared with the desktop session.
hl.monitor({ output = "", mode = "1920x1080@60", position = "0x0", scale = "1.25" })
hl.config({ misc = { disable_hyprland_logo = true, disable_splash_rendering = true, background_color = "rgb(1d3f8a)" },
            decoration = { rounding = 12, shadow = { enabled = true, range = 40 } }, animations = { enabled = true } })
hl.window_rule({ name = "float", match = { class = ".*" }, float = true })
