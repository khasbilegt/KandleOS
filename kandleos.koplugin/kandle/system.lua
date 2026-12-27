--- Our side of the system layer (docs/SYSTEM-LAYER.md): the files the supervisor reads, and leaving cleanly.
--- No KOReader modules at the top: the specs load this on bare luajit.
local system = {}

local ACTIONS = { stock = true, reboot = true, off = true, update = true }
local leaving, touched = false, false

function system.supervised() return os.getenv("KANDLEOS_SUPERVISED") == "1" end

--- Writes kandleos.<name> whole (renamed into place), in KANDLEOS_RUN_DIR or /var/tmp.
function system.write(name, value)
    local path = (os.getenv("KANDLEOS_RUN_DIR") or "/var/tmp") .. "/kandleos." .. name
    local f = io.open(path .. ".tmp", "w")
    if f then
        f:write(value, "\n")
        if f:close() and os.rename(path .. ".tmp", path) then return true end
    end
    require("kandle/log").err("cannot write", path)
    return false
end

--- The first handled tap.
function system.touched()
    if not touched and system.supervised() then touched = system.write("touched", 1) end
end

--- Unsupervised there is no one to reboot or power off.
function system.can(action)
    return ACTIONS[action] == true and (action == "stock" or system.supervised())
end

--- Closes the book or file manager as "Exit" does, so the position is saved, then ends with `code`.
function system.quit(code)
    if leaving then return end
    leaving = true
    local UIManager = require("ui/uimanager")
    UIManager:nextTick(function()
        local function done() UIManager:quit(code) end
        local ui = require("apps/reader/readerui").instance or require("apps/filemanager/filemanager").instance
        -- The callback marks this Exit as ours (main.lua).
        if not ui or not require("kandle/log").try("quit", ui.handleEvent, ui, require("ui/event"):new("Exit", done)) then
            done()
        end
    end)
end

--- "stock", "reboot", "off" or "update" (restart into the unpacked release). Returns false if it cannot be done.
function system.request(action)
    if not system.can(action) then return false end
    if system.supervised() and not system.write("action", action) then return false end
    system.quit(0)
    return true
end

return system
