-- mac-motion, the compositor's half: springs, fades and layer rules, all from motion.json.
-- Loaded at the end of ~/.config/orchard/host.lua's extra(), so it wins over what came before.
local HOME = os.getenv("HOME")
local SELF = debug.getinfo(1, "S").source:sub(2)
local ROOT = SELF:match("(.*)/hypr/[^/]*$")

-- motion.json is { "group": { "name": { "key": number, … } } }: enough to read without a JSON library
local spec = {}
do
    local f = io.open(ROOT .. "/motion.json")
    local text = (f and f:read("a") or ""):match("^%s*{(.*)}%s*$") or ""
    if f then f:close() end
    for group, body in text:gmatch('"([%w_]+)"%s*:%s*(%b{})') do
        for name, inner in body:sub(2, -2):gmatch('"([%w_]+)"%s*:%s*(%b{})') do
            local t = {}
            for k, v in inner:gmatch('"([%w_]+)"%s*:%s*(-?[%d.]+)') do t[k] = tonumber(v) end
            spec[group .. "." .. name] = t
        end
    end
end
local M = { spec = spec, root = ROOT }

local function spring(name, path)
    local s = spec[path]
    if not s then return false end
    local w = 2 * math.pi / s.response
    hl.curve(name, { type = "spring", mass = 1, stiffness = w * w, damping = 2 * s.damping * w })
    return true
end
local function ds(path, default) return ((spec[path] or {}).duration or default) * 10 end    -- Hyprland counts in 100 ms

hl.curve("mm-fade", { type = "bezier", points = { { 0.25, 0.1 }, { 0.25, 1.0 } } })
for leaf, v in pairs({
    windows     = { "window.move" },
    windowsMove = { "window.move" },
    windowsIn   = { "window.open",  "popin " .. math.floor(100 * ((spec["window.open"] or {}).from or 0.9)) .. "%" },
    windowsOut  = { "window.close", "popin " .. math.floor(100 * ((spec["window.close"] or {}).to or 0.94)) .. "%" },
    workspaces  = { "window.spaces", "slide" },
}) do
    local name = "mm-" .. leaf
    if spring(name, v[1]) then hl.animation({ leaf = leaf, enabled = true, speed = 1, spring = name, style = v[2] }) end
end
hl.animation({ leaf = "fadeIn",        enabled = true, speed = ds("window.fadeIn", 0.16),  bezier = "mm-fade" })
hl.animation({ leaf = "fadeOut",       enabled = true, speed = ds("window.fadeOut", 0.14), bezier = "mm-fade" })
hl.animation({ leaf = "layers",        enabled = true, speed = ds("layers.in", 0.1),  bezier = "mm-fade", style = "fade" })
hl.animation({ leaf = "fadeLayersIn",  enabled = true, speed = ds("layers.in", 0.1),  bezier = "mm-fade" })
hl.animation({ leaf = "fadeLayersOut", enabled = true, speed = ds("layers.out", 0.18), bezier = "mm-fade" })

-- three or four fingers slide the Spaces, following the hand (there is nothing to slide with only one).
-- distance and ratio are guesses at what a Mac trackpad does
do
    local s = spec["window.swipe"] or {}
    hl.config({ gestures = {
        workspace_swipe_distance = math.floor(s.distance or 420),
        workspace_swipe_cancel_ratio = s.ratio or 0.4,
        workspace_swipe_min_speed_to_force = math.floor(s.force or 12),
        workspace_swipe_create_new = false,
        workspace_swipe_direction_lock = false,
    } })
    for _, n in ipairs({ 3, 4 }) do hl.gesture({ fingers = n, direction = "horizontal", action = "workspace" }) end
end

-- the plugin (genie with live windows). Not loaded, or built for another Hyprland: the shell does it.
if hl.plugin.mac_motion then
    for _, name in ipairs({ "minimize", "restore" }) do
        local s = spec["genie." .. name]
        if s then hl.plugin.mac_motion.spec(name, s.response, s.damping) end
    end
end

-- who fades: menus, panels, Spotlight, banners and the app grid fade here, blur included. Mission
-- Control and the minimise effect draw every frame themselves.
for _, n in ipairs({ "popup", "overlay", "banner", "full" }) do
    hl.layer_rule({ match = { namespace = "^orchard-" .. n .. "$" }, no_anim = false })
end
hl.layer_rule({ match = { namespace = "^orchard-mission$" }, blur = false, no_anim = true })

return M
