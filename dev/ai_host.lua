-- Runs kandle/ai on the bundled luajit for dev/ai_test.py: the real fork, pipe, sockets, TLS and files,
-- with just enough of KOReader around it. A command is one line of JSON on standard input; what happens is
-- told on standard output as lines starting with "@".
package.path = "/plugin/?.lua;" .. package.path
require("setupkoenv")

local ffi = require("ffi")
local C = ffi.C
pcall(ffi.cdef, "int getpid(void);")
local json = require("rapidjson")
local socket = require("socket")
require("ffi/posix_h")
pcall(ffi.cdef, "int usleep(unsigned int);")
pcall(ffi.cdef, "unsigned int umask(unsigned int);")

local tasks, soon = {}, {}
local device = { screen_saver_mode = false }
local network = { on = true }
-- Web search off unless a case turns it on: the others are about one request.
local settings = { kandleos_ai_web = false }
package.loaded["datastorage"] = {
    getDataDir = function() return "/work/data" end,
    getSettingsDir = function() return "/work/data/settings" end,
}
package.loaded["device"] = device
package.loaded["ui/uimanager"] = {
    scheduleIn = function(_, seconds, fn, arg)
        tasks[#tasks + 1] = { at = socket.gettime() + seconds, fn = fn, arg = arg }
    end,
    nextTick = function(_, fn) soon[#soon + 1] = fn end,
    unschedule = function(_, fn)
        for i = #tasks, 1, -1 do
            if tasks[i].fn == fn then table.remove(tasks, i) end
        end
        for i = #soon, 1, -1 do
            if soon[i] == fn then table.remove(soon, i) end
        end
    end,
}
package.loaded["kandle/wifi"] = { on = function() return network.on end, connected = function() return network.on end }
G_reader_settings = {
    readSetting = function(_, key) return settings[key] end,
    saveSetting = function(_, key, value) settings[key] = value end,
    nilOrTrue = function(_, key) return settings[key] == nil or settings[key] == true end,
    flush = function() end,
}

local ai = require("kandle/ai")
local store = require("kandle/ai/store")
local child = require("kandle/ai/child")
local tail = child.tail

local function tell(event)
    io.stdout:write("@", json.encode(event), "\n")
    io.stdout:flush()
end

local jobs = {}
local longest, ask_time = 0, 0

--- Everything run on the loop is timed: the screen would be frozen that long.
local function timed(fn, ...)
    local from = socket.gettime()
    fn(...)
    longest = math.max(longest, socket.gettime() - from)
end

local commands = {}

function commands.configure(c) ai.configure(c.to) end

function commands.key(c)
    local ok, reason = true, nil
    if c.key then
        local old = C.umask(c.umask or 18)
        ok, reason = store.saveKey(c.key)
        C.umask(old)
    elseif not c.look then
        store.removeKey()
    end
    local lfs = require("libs/libkoreader-lfs")
    tell({ ev = "key", ok = ok, reason = reason, ready = ai.ready(), name = ai.name(), read = store.key() or "",
           mode = lfs.attributes(store.path(), "permissions") or "" })
end

--- A search of the book for the tests, run where the real one is: in the forked process.
--- { places = { [query] = {...} }, any = {...}, fail = bool, delay = seconds }
local function stub(book)
    return function(query)
        if book.delay then socket.sleep(book.delay) end
        if book.fail then error("no " .. query) end
        local places = book.places and book.places[query] or book.any or {}
        return { total = #places, places = places }
    end
end

function commands.web(c) store.setWebSearch(c.on) end

--- What the forked process says of what it searched, replaced; nothing: as it is.
function commands.tail(c)
    child.tail = c.text and function() return c.text end or tail
end

function commands.ask(c)
    local request = c.request
    if request.stub then request.search, request.stub = stub(request.stub), nil end
    request.on_status = function(what, fresh)
        tell({ ev = "status", id = c.id, what = what, fresh = fresh, t = socket.gettime() })
        if c.cancel_in_status then jobs[c.id]:cancel() end
    end
    request.on_text = function(text)
        tell({ ev = "text", id = c.id, text = text, t = socket.gettime() })
        if c.cancel_in_text then
            jobs[c.id]:cancel()
            jobs[c.id]:cancel()
        end
    end
    request.on_done = function(result)
        -- Empty lists stay lists on the way to the test.
        for _, list in ipairs({ result.places, result.sources }) do setmetatable(list, { __jsontype = "array" }) end
        tell({ ev = "done", id = c.id, result = result, t = socket.gettime() })
    end
    local returned = false
    local done = request.on_done
    request.on_done = function(result)
        if not returned then tell({ ev = "early" }) end
        done(result)
    end
    local from = socket.gettime()
    jobs[c.id] = ai.ask(request)
    ask_time = math.max(ask_time, socket.gettime() - from)
    returned = true
    if c.cancel_now then jobs[c.id]:cancel() end
    tell({ ev = "asked", id = c.id })
end

function commands.cancel(c)
    jobs[c.id]:cancel()
    jobs[c.id]:cancel()
    tell({ ev = "cancelled", id = c.id })
end

function commands.stop()
    ai.stop()
    tell({ ev = "stopped" })
end

--- The clock set back an hour, in the request's process only, a second into its life.
local real_time, own = socket.gettime, C.getpid()
function commands.clock(c)
    if not c.back then
        socket.gettime = real_time
        return
    end
    local born
    socket.gettime = function()
        local now = real_time()
        if C.getpid() == own then return now end
        born = born or now
        return now - born > 1 and now - 3600 or now
    end
end
function commands.sleep(c) device.screen_saver_mode = c.on end
function commands.wifi(c) network.on = c.on end
function commands.times() tell({ ev = "times", task = longest * 1000, ask = ask_time * 1000 }) end
function commands.abandon() C._exit(0) end -- KOReader dies without cancelling

-- Should a case forget to configure, it must not leave this computer.
ai.configure{ host = "api.test", port = 1 }
tell({ ev = "up" })

local input = ""
while true do
    local available = require("ffi/util").getNonBlockingReadSize(0)
    if available and available > 0 then
        local buffer = ffi.new("char[?]", available)
        local n = tonumber(C.read(0, buffer, available))
        local piece = ffi.string(buffer, n)
        input = input .. piece
        -- A long line arrives in pieces: matched only once it has ended.
        input = piece:find("\n", 1, true) == nil and input or input:gsub("([^\n]*)\n", function(line)
            local command = json.decode(line)
            commands[command.cmd](command)
            return ""
        end)
    end
    while #soon > 0 do timed(table.remove(soon, 1)) end
    local now = socket.gettime()
    local i = 1
    while i <= #tasks do
        if now >= tasks[i].at then
            local task = table.remove(tasks, i)
            timed(task.fn, task.arg)
        else
            i = i + 1
        end
    end
    C.usleep(10000)
end
