-- mac-motion, the compositor's half: springs, fades and layer rules, all from motion.json.
-- Loaded at the very end of orchard.lua, after host.lua's extra(), so it wins over what came before.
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

-- THE PLUGIN (genie with live windows, speed kept when turned around). Without it everything still
-- works: the shell draws the genie from a picture, Hyprland does the rest. It is not asked for
--   · when it was built for another Hyprland (built-for): no error message, run install.sh again
--   · in the session it was installed from (skip-session): it starts with the next login
--   · after a session it brought down (off): `mac-motion.sh ac` allows it again
-- Loads are declarative: every config load has to come to the same answer.
do
    local STATE = (os.getenv("XDG_STATE_HOME") or (HOME .. "/.local/state")) .. "/mac-motion/"
    local DIR   = ROOT .. "/plugins/mac-motion/"
    local function line(path) local f = io.open(path); if not f then return nil end local l = f:read("l"); f:close(); return l or "" end
    local function write(path, text) local f = io.open(path, "w"); if f then f:write(text, "\n"); f:close() end end
    local me = (line("/proc/self/stat") or ""):match("^%d+") or "0"
    local want = line(DIR .. "mac-motion.so") ~= nil and line(DIR .. "built-for") == hl.version()
        and line(STATE .. "skip-session") ~= os.getenv("HYPRLAND_INSTANCE_SIGNATURE") and not line(STATE .. "off")

    -- running: "PID new|old", there while a session has the plugin, gone after a clean end
    local pid, age = (line(STATE .. "running") or ""):match("^(%d+) (%a+)")
    if want and pid and pid ~= me then
        local cache = (os.getenv("XDG_CACHE_HOME") or (HOME .. "/.cache")) .. "/hyprland/hyprlandCrashReport" .. pid .. ".txt"
        local f = io.open(cache); local report = f and f:read("a"); if f then f:close() end
        -- blamed when the crash report names it, or when that session didn't live for 20 seconds
        if report and (report:find("mac%-motion%.so") or age == "new") then
            write(STATE .. "off", "session " .. pid .. " crashed")
            os.remove(STATE .. "running")
            want = false
            hl.on("hyprland.start", function()
                hl.notification.create({ text = "mac-motion: the plugin is off after a crash. Animations go on without it; bash ~/.local/opt/mac-motion/mac-motion.sh ac", duration = 12000, icon = "warning" })
            end)
        else pid = nil end
    end
    if want then
        if pid ~= me then write(STATE .. "running", me .. " new"); age = "new" end
        if age == "new" then hl.timer(function() write(STATE .. "running", me .. " old") end, { timeout = 20000, type = "oneshot" }) end
        hl.on("hyprland.shutdown", function() os.remove(STATE .. "running") end)
        pcall(hl.plugin.load, DIR .. "mac-motion.so")
    end
end
if hl.plugin.mac_motion then
    for _, name in ipairs({ "minimize", "restore" }) do
        local s = spec["genie." .. name]
        if s then hl.plugin.mac_motion.spec(name, s.response, s.damping, s.ramp or 0) end
    end
    -- shake the pointer and it grows (size 1 = off). An older plugin still loaded doesn't know it yet
    local k, g, b = spec["cursor.shake"], spec["cursor.grow"], spec["cursor.shrink"]
    if hl.plugin.mac_motion.shake and k and g and b then
        local function shake()       -- its switch: System Settings ▸ Accessibility
            local on = not orchard_look or orchard_look("shakePointer")
            hl.plugin.mac_motion.shake(on and k.size or 1, g.response, g.damping, g.ramp or 0, b.response, b.damping, b.ramp or 0)
        end
        if orchard_follow then orchard_follow(shake) else shake() end
    end
end

-- who fades: menus, panels, Spotlight, banners and the app grid fade here, blur included. Mission
-- Control and the minimise effect draw every frame themselves.
for _, n in ipairs({ "popup", "overlay", "banner", "full" }) do
    hl.layer_rule({ match = { namespace = "^orchard-" .. n .. "$" }, no_anim = false })
end
hl.layer_rule({ match = { namespace = "^orchard-mission$" }, blur = false, no_anim = true })

return M
