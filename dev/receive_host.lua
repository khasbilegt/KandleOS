-- Runs kandle/receive on the bundled luajit for dev/receive_test.py: the real fork, pipe, sockets and
-- files, with just enough of KOReader around it. Commands arrive as files in /work.
package.path = "/dev-kandle/?.lua;/plugin/?.lua;" .. package.path
require("setupkoenv")

local ffi = require("ffi")
local C = ffi.C
local socket = require("socket")

local tasks = {}
package.loaded["datastorage"] = { getDataDir = function() return "/work/data" end }
package.loaded["device"] = { isKindle = function() return true end }
package.loaded["ui/uimanager"] = {
    scheduleIn = function(_, seconds, fn) tasks[fn] = socket.gettime() + seconds end,
    unschedule = function(_, fn) tasks[fn] = nil end,
}
package.loaded["kandle/env"] = { root = "/plugin" }
G_reader_settings = { readSetting = function() end, saveSetting = function() end, flush = function() end }

local receive = require("kandle/receive")

local function write(name, text)
    local f = assert(io.open("/work/" .. name .. ".tmp", "w"))
    f:write(text)
    f:close()
    os.rename("/work/" .. name .. ".tmp", "/work/" .. name)
end

local function dump()
    local state = receive.state()
    local out = { ("connected=%s locked=%s ended=%s"):format(tostring(state.connected), tostring(state.locked),
        tostring(state.ended)) }
    for _, item in ipairs(state.items) do
        out[#out + 1] = table.concat({ item.name, item.status, item.percent, item.reason or "" }, "\t")
    end
    write("state", table.concat(out, "\n") .. "\n")
end

local changes, longest, last = 0, 0, socket.gettime()

while true do
    local f = io.open("/work/command", "r")
    -- Just renamed into place, the file can read as empty for a moment across the container's mount.
    local line = f and f:read("*l")
    if f then f:close() end
    if line then
        local command, reserve = line:match("^(%a+) ?(%d*)$")
        os.remove("/work/command")
        if command == "start" or command == "lan" or command == "update" or command == "photo" then -- lan: finds its own address
            local info, reason = receive.start{
                dir = command == "update" and "/work/update" or command ~= "photo" and "/work/books" or nil,
                ip = command ~= "lan" and "127.0.0.1" or nil, port = tonumber(os.getenv("PORT")),
                accept = (command == "update" or command == "photo") and command or nil,
                photo = command == "photo" and { screen = { 1236, 1648 }, field = { 1137, 1187 } } or nil,
                max = command == "update" and tonumber(reserve) or nil,
                reserve = command ~= "update" and tonumber(reserve) or nil, on_change = function() changes = changes + 1; dump() end,
            }
            dump()
            write("info", info and table.concat({ info.url, info.address, info.code }, "\n") or "error\n" .. reason)
        elseif command == "stop" then
            receive.stop()
            receive.stop()
            dump()
            write("stopped", ("%d %.3f"):format(changes, longest))
        elseif command == "abandon" then -- KOReader dies without stop()
            C._exit(0)
        end
    end
    for fn, at in pairs(tasks) do
        if socket.gettime() >= at then
            tasks[fn] = nil
            fn()
        end
    end
    C.usleep(20000)
    -- The longest this loop was ever away: the screen would have been frozen that long.
    local now = socket.gettime()
    longest, last = math.max(longest, now - last), now
end
