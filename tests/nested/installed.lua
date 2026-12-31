-- the whole desktop as installed in the rehearsal home, the way hyprland.lua starts it
local ok = loadfile(os.getenv("HOME") .. "/.local/share/rice/hook.lua")()
MM_ERR = not ok and "rice hook failed" or nil
hl.monitor({ output = "WAYLAND-1", disabled = true })
