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
-- the title bars and glass of the real desktop (their .so files are only read), as orchard sets them
local P = os.getenv("HOME") .. "/.local/share/orchard/plugins/"
if pcall(hl.plugin.load, P .. "hyprbars.so") and hl.plugin.hyprbars then
    hl.config({ plugin = { hyprbars = { bar_height = 28, bar_color = "rgb(ececec)", ["col.text"] = "rgb(4d4d4d)", bar_text_size = 10,
        bar_buttons_alignment = "left", bar_padding = 13, bar_button_padding = 8, bar_part_of_window = true,
        bar_precedence_over_border = true, icon_on_hover = true, bar_blur = true } } })
    hl.window_rule({ name = "bars-glass-apps", match = { class = "^kitty$" }, ["hyprbars:bar_color"] = "rgba(1e1e1ec7)" })
    for _, c in ipairs({ "rgb(ff5f57)", "rgb(febc2e)", "rgb(28c840)" }) do
        hl.plugin.hyprbars.add_button({ bg_color = c, fg_color = "rgba(00000099)", size = 12, icon = "", action = "true" })
    end
end
