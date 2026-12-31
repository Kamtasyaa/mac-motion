-- Test compositor: no real screen, no autostart, nothing shared with the desktop session.
local ROOT = debug.getinfo(1, "S").source:sub(2):match("(.*)/tests/nested/[^/]*$")
hl.monitor({ output = "WAYLAND-1", disabled = true })
hl.monitor({ output = "", mode = "1920x1080@60", position = "0x0", scale = "1.25" })
hl.config({ misc = { disable_hyprland_logo = true, disable_splash_rendering = true, background_color = "rgb(1d3f8a)" },
            decoration = { rounding = 12, shadow = { enabled = true, range = 40 }, blur = { enabled = true, size = 8, passes = 4, vibrancy = 0.4 } },
            animations = { enabled = true } })
hl.window_rule({ name = "float", match = { class = ".*" }, float = true })
for n, a in pairs({ popup = 0.35, banner = 0.35, dock = 0.12, overlay = 0.3, full = 0.0 }) do
    hl.layer_rule({ match = { namespace = "^orchard-" .. n .. "$" }, blur = true, ignore_alpha = a, no_anim = true })
end
for _, n in ipairs({ "desktop", "fx" }) do hl.layer_rule({ match = { namespace = "^orchard-" .. n .. "$" }, no_anim = true }) end
local ok, err = pcall(dofile, ROOT .. "/orchard/hypr/mac-motion.lua")
if not ok then print("mac-motion.lua: " .. tostring(err)) end
MM_ERR = not ok and tostring(err) or nil
