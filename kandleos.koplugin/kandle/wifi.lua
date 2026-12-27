--- Wi-Fi: every call to the Kindle's Wi-Fi daemon (wifid, over lipc) that KandleOS makes.
--- A call over lipc can hang, so none is made in KOReader's process. This same file runs in a LuaJIT of its
--- own (a forked child starts it, so it shares no D-Bus connection with KOReader), is told what to do on
--- its standard input, answers on its standard output, and is killed when it takes too long.
---   wifi.run(op, request, callback) -> job          callback(answer) or callback(nil, "timeout"|"failed")
---   wifi.refresh(fn), wifi.power(on, fn), wifi.label()
--- A password goes to that process through a pipe and nowhere else: not to a log, a file or the answer.

-- A name of our own beside KOReader's "com.github.koreader.networkmgr", which it may hold at the same time.
local APP = "com.github.koreader.kandlewifi"
local WIFID, CMD = "com.lab126.wifid", "com.lab126.cmd"

--- A value as Lua source: what goes through the two pipes.
local function literal(value)
    local kind = type(value)
    if kind == "string" then return (("%q"):format(value):gsub("\\\n", "\\n"):gsub("\r", "\\r")) end
    if kind == "number" or kind == "boolean" then return tostring(value) end
    if kind ~= "table" then return "nil" end
    local out = {}
    for k, v in pairs(value) do out[#out + 1] = "[" .. literal(k) .. "]=" .. literal(v) end
    return "{" .. table.concat(out, ",") .. "}"
end

local function parsed(source)
    local chunk = source and loadstring("return " .. source)
    if not chunk then return end
    setfenv(chunk, {})
    local ok, value = pcall(chunk)
    if ok and type(value) == "table" then return value end
end

-- ----------------------------------------------------------------------------------------------------------
-- The process that talks to wifid

local function agent()
    -- KOReader's library paths: libopenlipclua is its own, in common/, liblipclua the Kindle's.
    require("setupkoenv")
    local ffi = require("ffi")
    pcall(ffi.cdef, "unsigned int alarm(unsigned int);")
    pcall(ffi.cdef, "int usleep(unsigned int);")
    local test = os.getenv("KANDLE_LIPC") -- a folder with stand-ins for the two libraries, for tests
    if test then package.path = test .. "/?.lua;" .. package.path end
    local request = parsed(io.read("*a"))
    if not request then return end
    --- Whether the reader has gone on (Job:leave): then what was changed is put back at once.
    local function left()
        local file = request.leave and io.open(request.leave, "r")
        if file then file:close() end
        return file ~= nil
    end
    ffi.C.alarm(request.limit or 60) -- should KOReader be gone, we still end

    local function say(line)
        io.stdout:write(line, "\n")
        io.stdout:flush()
    end
    --- One line for the log: the property and the error's code. Never a network name or a password.
    local function diag(what, err)
        local text = tostring(err)
        local code = text:match("lipcErr%w+")
        if not code then
            for _, secret in ipairs({ request.essid, request.password }) do
                if secret ~= "" then
                    local from, to = text:find(secret, 1, true)
                    while from do
                        text = text:sub(1, from - 1) .. "*" .. text:sub(to + 1)
                        from, to = text:find(secret, from + 1, true)
                    end
                end
            end
            code = text:gsub("%s+", " "):sub(-80)
        end
        say("D " .. what .. ": " .. code)
    end

    local function library(name)
        local ok, lib = pcall(require, name)
        if ok then return lib end
        diag(name, "not loaded")
    end
    local plain, hashed = library("liblipclua"), library("libopenlipclua")
    local handle, hasher
    if plain then
        -- Should ours be refused, the one KOReader is known to get.
        for _, name in ipairs({ APP, "com.github.koreader.networkmgr" }) do
            local ok, h = pcall(plain.init, name)
            if ok and h then
                handle = h
                break
            end
            diag("lipc.init", h)
        end
    end
    if hashed then
        local ok, h = pcall(hashed.open_no_name)
        if ok and h then hasher = h else diag("open_no_name", h) end
    end

    local function get(source, prop)
        if not handle then return end
        local ok, value = pcall(handle.get_string_property, handle, source, prop)
        if ok then return value end
        diag(prop, value)
    end
    --- 0 when wifid has been told to be off, 1 when on, nil when it does not say.
    local function enabled()
        if not handle then return end
        local ok, value = pcall(handle.get_int_property, handle, CMD, "wirelessEnable")
        if ok then return value end
        diag("wirelessEnable", value)
    end
    local function set(source, prop, value)
        if not handle then return false end
        local method = type(value) == "number" and handle.set_int_property or handle.set_string_property
        local ok, err = pcall(method, handle, source, prop, value)
        if not ok then diag(prop, err) end
        return ok
    end
    --- A hasharray property as a list of tables, or nil. `fill` puts in what goes with the request.
    local function hash(prop, fill)
        if not hasher then return end
        local ok, result = pcall(function()
            local input = hasher:new_hasharray()
            if fill then fill(input) end
            local output = hasher:access_hash_property(WIFID, prop, input)
            local list = output and output:to_table()
            if output then output:destroy() end
            input:destroy()
            return list or {}
        end)
        if ok then return result end
        diag(prop, result)
    end

    local function current()
        local list = hash("currentEssid")
        local one = list and list[1]
        if one and one.essid and one.essid ~= "" and one.netid ~= -1 then
            return { essid = one.essid, netid = one.netid }
        end
    end
    --- The saved networks, without their passwords: those stay in this process.
    local function saved()
        local list = hash("profileData")
        if not list then return end
        local out = {}
        for _, p in ipairs(list) do
            if p.essid and p.essid ~= "" then
                out[#out + 1] = { essid = p.essid, netid = p.netid, secured = p.secured }
            end
        end
        return out
    end
    local function scan(seconds)
        set(WIFID, "scan", "")
        for turn = 1, seconds * 4 do
            ffi.C.usleep(250 * 1000)
            local state = get(WIFID, "scanState")
            if state == nil or (state == "idle" and turn > 1) then break end
        end
        local list = hash("scanList")
        if not list then return end
        local out = {}
        for _, n in ipairs(list) do
            if n.essid and n.essid ~= "" then
                out[#out + 1] = { essid = n.essid, netid = n.netid, signal = tonumber(n.signal),
                                  signal_max = tonumber(n.signal_max), key_mgmt = n.key_mgmt, known = n.known }
            end
        end
        return out
    end
    local function knows(list, essid)
        for _, n in ipairs(list or {}) do
            if n.essid == essid then return n end
        end
    end
    local function delete(essid, netid)
        -- The number of the saved profile: a scan's list has numbers of its own.
        local profile = knows(saved(), essid)
        netid = profile and profile.netid or netid
        set(WIFID, "deleteProfile", essid)
        local list = saved()
        if list and not knows(list, essid) then return true end
        -- Some firmware takes the profile's number instead of the name.
        if tonumber(netid) then
            set(WIFID, "deleteProfile", tonumber(netid))
            list = saved()
        end
        return list ~= nil and not knows(list, essid)
    end

    local ops = {}

    function ops.status()
        local cm = get(WIFID, "cmState")
        return { cm = cm, current = current(), enabled = enabled() }
    end

    function ops.scan()
        local list = scan(12)
        local cm, on = get(WIFID, "cmState"), enabled()
        local kinds, seen = {}, {}
        for _, n in ipairs(list or {}) do
            local kind = tostring(n.key_mgmt)
            if not seen[kind] then seen[kind], kinds[#kinds + 1] = true, kind end
        end
        say(("D scan: %s networks, key_mgmt [%s], cmState %s, wirelessEnable %s")
            :format(list and #list or "no", table.concat(kinds, "|"), tostring(cm), tostring(on)))
        return { list = list, saved = saved(), current = current(), cm = cm, enabled = on }
    end

    function ops.power()
        local ok
        if request.on then
            ok = set(CMD, "wirelessEnable", 1)
            ok = set(WIFID, "enable", 1) and ok
        else
            ok = set(WIFID, "enable", 0)
            ok = set(CMD, "wirelessEnable", 0) and ok
        end
        return { ok = ok }
    end

    function ops.forget()
        return { ok = delete(request.essid, request.netid) }
    end

    local function create(essid, password) -- no password: an open network
        return hash("createProfile", function(profile)
            profile:add_hash()
            profile:put_string(0, "essid", essid)
            if password then
                profile:put_string(0, "secured", "yes")
                profile:put_string(0, "psk", password)
                profile:put_int(0, "store_nw_user_pref", 0) -- Amazon is not to keep the password
            else
                profile:put_string(0, "secured", "no")
            end
        end)
    end

    function ops.join()
        local essid, created = request.essid, false
        local before -- the profile the new one replaces; its password never leaves this process
        if request.password or request.open then
            before = knows(hash("profileData"), essid)
            local password
            if not request.open then password = request.password end
            if not create(essid, password) then return { ok = false, why = "noanswer" } end
            created = true
        end
        local asked = set(CMD, "ensureConnection", "wifi:" .. essid)
        local trace, silent, second, gone = {}, 0, false, false
        for turn = 1, 50 do -- 25 seconds
            ffi.C.usleep(500 * 1000)
            gone = left()
            if gone then break end
            local cm = get(WIFID, "cmState")
            if cm then
                silent = 0
                if trace[#trace] ~= cm then trace[#trace + 1] = cm end
            else
                silent = silent + 1
                if silent >= 8 then break end
            end
            local now = cm == "CONNECTED" and current()
            if now and now.essid == essid then
                say("D join: connected after " .. table.concat(trace, ">"))
                return { ok = true, cm = cm, current = now }
            end
            -- Should the first request not have been heard, wifid's own.
            if not second and (turn >= 16 or not asked) then
                second = true
                asked = set(WIFID, "cmConnect", essid) or asked
            end
        end
        local seen = table.concat(trace, ">")
        say("D join: not connected, cmState " .. (seen ~= "" and seen or "none"))
        local last, why = trace[#trace], nil
        local tried = seen:find("PENDING") ~= nil
        local function absent(list) return list and #list > 0 and not knows(list, essid) end
        if gone then
            why = "left"
        elseif silent >= 8 or not asked or last == "PENDING" then
            why = "noanswer" -- still trying, perhaps: a slow router, or wifid's own test of the network
        elseif last == "CONNECTED" then
            -- On the old network still: whether wifid tried the new one at all is not known.
            why = absent(scan(8)) and "reach" or "stayed"
            say("D join: still on the earlier network")
        else
            local list = scan(8)
            local secured = not request.open and (request.password ~= nil or request.secured)
            if absent(list) then
                why = "reach"
            elseif tried and secured then
                why = knows(list, essid) and "password" or "join"
            else
                why = "noanswer"
            end
        end
        -- Only what is known not to work is not left as "saved".
        -- "stayed" after PENDING: wifid tried the new one and went back to the earlier one.
        local failed = why == "password" or why == "join" or why == "left" or (why == "stayed" and tried)
        if created and before then
            -- A network that was saved gets its old profile back, not a new password that did not join.
            local open, password = before.secured == "no", nil
            if not open then password = before.psk end
            if (failed or why == "reach") and (open or password) then
                if not create(essid, password) then say("D createProfile: not put back") end
            elseif failed then
                delete(essid) -- its password is not told: better gone than saved with one that does not work
            end
        elseif created and (failed or (why == "reach" and not request.saved)) then
            delete(essid)
        end
        return { ok = false, why = why }
    end

    local op = ops[request.op]
    if not op then return end
    local ok, answer = pcall(op)
    if ok then say("R " .. literal(answer)) else diag(request.op, answer) end
    if handle then pcall(handle.close, handle) end
    if hasher then pcall(hasher.close, hasher) end
end

if not ... then return agent() end

-- ----------------------------------------------------------------------------------------------------------
-- KOReader's side

local Device = require("device")
local Event = require("ui/event")
local UIManager = require("ui/uimanager")
local ffi = require("ffi")
local ffiutil = require("ffi/util")
local time = require("ui/time")
local util = require("util")
require("ffi/posix_h")
local log = require("kandle/log")
local root = require("kandle/env").root
local _ = require("kandle/gettext")

local POLL = 0.1
local LIMIT = { status = 8, scan = 30, join = 55, forget = 15, power = 10 } -- seconds
local STALE = time.s(20) -- how long a network's name is believed
local NAME = 22          -- characters of a name in a row's value

pcall(ffi.cdef, "int getpid(void);")
local LEAVE = "/tmp/kandle-wifi-left-" .. tonumber(ffi.C.getpid()) -- an empty file: end the join (Job:leave)

local wifi = { choices = 0, limits = LIMIT }
local queue, running = {}, nil
local known = {} -- { name, enabled, at }

--- True where there is a wifid to talk to.
function wifi.available() return os.getenv("KANDLE_LIPC") ~= nil or Device:isKindle() end

local function network() return require("ui/network/manager") end

--- Whether the radio is on. The interface may stay when it is off, so what wifid last said counts too.
function wifi.on()
    local ok, on = log.try("wifi state", function() return network():isWifiOn() end)
    if not (ok and on) then return false end
    -- Believed until something newer is heard. A connection says more: nothing connects with the radio off.
    return known.enabled ~= 0 or wifi.connected()
end

function wifi.connected()
    local ok, up = log.try("wifi state", function() return network():isConnected() end)
    return ok and up and true or false
end

local function drain(job)
    local available = ffiutil.getNonBlockingReadSize(job.fd)
    while available and available > 0 do
        local buffer = ffi.new("char[?]", available)
        local n = tonumber(ffi.C.read(job.fd, buffer, available))
        if n <= 0 then return end
        job.out[#job.out + 1] = ffi.string(buffer, n)
        available = ffiutil.getNonBlockingReadSize(job.fd)
    end
end

local function reap(pid)
    if not ffiutil.isSubProcessDone(pid) then UIManager:scheduleIn(1, reap, pid) end
end

local start

local function finish(job, failure)
    drain(job)
    ffi.C.close(job.fd)
    running = nil
    if job.op == "join" then os.remove(LEAVE) end
    local answer
    for line in table.concat(job.out):gmatch("[^\n]+") do
        local kind, rest = line:match("^([DR]) (.*)$")
        if kind == "D" then log.warn("wifi", rest) end
        if kind == "R" then answer = parsed(rest) end
    end
    if not answer then log.warn("wifi", job.op .. ": " .. (failure or "no answer")) end
    if answer and answer.cm ~= nil then
        known = { name = answer.current and answer.cm == "CONNECTED" and answer.current.essid or nil,
                  enabled = answer.enabled, at = time.now() }
    end
    start()
    if job.callback and not job.cancelled then
        log.try("wifi " .. job.op, job.callback, answer, not answer and (failure or "failed") or nil)
    end
end

local function poll()
    local job = running
    if not job then return end
    local ok, err = log.try("wifi poll", function()
        drain(job)
        if ffiutil.isSubProcessDone(job.pid) then return finish(job) end
        if time.now() >= job.deadline then
            ffiutil.terminateSubProcess(job.pid)
            reap(job.pid)
            return finish(job, "timeout")
        end
        UIManager:scheduleIn(POLL, poll)
    end)
    if not ok then
        log.warn("wifi", err)
        running = nil
    end
end

function start()
    if running then return end
    local job = table.remove(queue, 1)
    if not job then return end
    local path = root .. "/kandle/wifi.lua"
    local input = literal(job.request)
    job.request = nil -- a password is not kept
    if job.op == "join" then os.remove(LEAVE) end
    local pid, fd = ffiutil.runInSubProcess(function(_pid, write_fd)
        ffi.C.dup2(write_fd, 1)
        local child = io.popen("exec ./luajit " .. util.shell_escape({ path }), "w")
        child:write(input)
        child:close()
    end, true)
    if not pid then
        log.warn("wifi", job.op .. ": no process")
        UIManager:nextTick(function()
            if job.callback and not job.cancelled then log.try("wifi " .. job.op, job.callback, nil, "failed") end
        end)
        return start()
    end
    job.pid, job.fd, job.out, job.deadline = pid, fd, {}, time.now() + time.s(LIMIT[job.op])
    running = job
    UIManager:scheduleIn(POLL, poll)
end

local Job = {}

--- Forgets the job: its process is killed and its callback never runs.
function Job:cancel()
    self.cancelled = true
    for i, job in ipairs(queue) do
        if job == self then
            table.remove(queue, i)
            return
        end
    end
    if running == self then
        ffiutil.terminateSubProcess(self.pid)
        reap(self.pid)
        UIManager:unschedule(poll)
        ffi.C.close(self.fd)
        running = nil
        start()
    end
end

--- Forgets the job too, but a join under way first puts back what it changed: the saved network's old password,
--- or nothing saved where nothing was. Killed, it would leave a password that nobody knows to work.
function Job:leave()
    if running ~= self or self.op ~= "join" then return self:cancel() end
    self.cancelled = true
    local file = io.open(LEAVE, "w")
    if file then file:close() end -- without it the join runs to its end and tidies up then
end

--- Jobs run one at a time, in the order asked.
function wifi.run(op, request, callback)
    request = request or {}
    request.op, request.limit = op, LIMIT[op]
    if op == "join" then request.leave = LEAVE end
    local job = setmetatable({ op = op, request = request, callback = callback }, { __index = Job })
    queue[#queue + 1] = job
    start()
    return job
end

--- A name as it can be drawn: it is any bytes the router likes.
function wifi.clean(name) return util.fixUtf8(name, "\239\191\189") end

--- The name of the network in use as last heard, or nil, byte for byte. Never asks.
function wifi.current()
    if wifi.connected() then return known.name end
end

--- The same, to be shown.
function wifi.name()
    local name = wifi.current()
    return name and wifi.clean(name)
end

local asking

--- Asks again for the name; fn() runs when the answer is in.
function wifi.refresh(fn)
    if not wifi.available() then return end
    if asking then
        asking[#asking + 1] = fn
        return
    end
    asking = { fn }
    wifi.run("status", nil, function()
        local waiting = asking or {}
        asking = nil
        for _i, f in ipairs(waiting) do log.try("wifi status", f) end
    end)
end

--- A name as short as a row's value can be.
function wifi.short(name, length)
    local chars = util.splitToChars(wifi.clean(name))
    length = length or NAME
    if #chars <= length then return table.concat(chars) end
    return table.concat(chars, "", 1, length - 1) .. "\226\128\166"
end

--- The value of the Wi-Fi row in Settings: "Off", the network's name, "On" or "Not connected". It never
--- waits: an old name is asked for again, and the Settings screen redrawn when it has changed.
function wifi.label()
    local on, connected = wifi.on(), wifi.connected()
    -- Asked again when the answer is old: the name, or an "off" that may have been changed elsewhere.
    if wifi.available() and not asking and (known.enabled == 0 or (on and connected))
        and (not known.at or time.now() - known.at > STALE) then
        local before, was = known.name, known.enabled
        wifi.refresh(function()
            local router = require("kandle/router")
            local top = router.current()
            if (known.name ~= before or known.enabled ~= was) and top and top.kandle_screen == "settings" then
                top:rebuild()
            end
        end)
    end
    if not on then return _("Off") end
    if not connected then return _("Not connected") end
    return known.name and wifi.short(known.name) or _("On")
end

--- KOReader's NetworkMgr is told what happened, so that its other callers work.
function wifi.joined(essid)
    local mgr = network()
    known = { name = essid, at = time.now() }
    mgr.lease_ssid, mgr.pending_connection, mgr.wifi_was_on = essid, false, true
    G_reader_settings:makeTrue("wifi_was_on")
    UIManager:broadcastEvent(Event:new("NetworkConnected"))
end

--- The person turned Wi-Fi on or off: it is theirs now, and stays as they chose.
function wifi.chose()
    wifi.choices = wifi.choices + 1
    G_reader_settings:delSetting("kandleos_wifi_on") -- update_wifi's note that we turned it on
end

--- What is waiting or being asked is of no use now; whoever asked still hears that nothing came. `all`:
--- a change of power too.
local function drop_jobs(all)
    local dropped = {}
    for i = #queue, 1, -1 do
        if all or queue[i].op ~= "power" then dropped[#dropped + 1] = table.remove(queue, i) end
    end
    local job = running
    if job and (all or job.op ~= "power") then
        dropped[#dropped + 1] = { op = job.op, callback = job.callback }
        job:cancel()
    end
    for _i, old in ipairs(dropped) do
        UIManager:nextTick(function()
            if old.callback and not old.cancelled then log.try("wifi " .. old.op, old.callback, nil, "cancelled") end
        end)
    end
end

--- NetworkMgr is told that the radio is going off.
local function going_off(mgr)
    mgr.lease_ssid, mgr.pending_connection, mgr.wifi_was_on = nil, false, false
    G_reader_settings:makeFalse("wifi_was_on")
    log.try("wifi", function()
        mgr:unscheduleConnectivityCheck()
        UIManager:broadcastEvent(Event:new("NetworkDisconnecting"))
    end)
end

--- Off without waiting, for the moment the Kindle goes to sleep: the process of its own is started and
--- left to finish by itself, within its own time limit. False if there is none.
function wifi.off_now()
    drop_jobs(true) -- a turning on still under way would undo this
    known = { enabled = 0, at = time.now() }
    going_off(network())
    local path = root .. "/kandle/wifi.lua"
    local input = literal({ op = "power", on = false, limit = LIMIT.power })
    local pid = ffiutil.runInSubProcess(function()
        local child = io.popen("exec ./luajit " .. util.shell_escape({ path }), "w")
        child:write(input)
        child:close()
    end, false, true)
    return pid and true or false
end

--- Turns the radio on or off; fn(ok) when done. Without wifid, KOReader's own way.
function wifi.power(on, fn)
    local mgr = network()
    if not wifi.available() then
        local ok = log.try("wifi", function()
            if on then mgr:restoreWifiAsync() else mgr:disableWifi(nil, true) end
        end)
        if fn then fn(ok) end
        return
    end
    known = {}
    local asked_at = known -- a later change of power leaves another table
    if not on then going_off(mgr) end
    drop_jobs(false)
    wifi.run("power", { on = on }, function(answer, failure)
        local ok = answer ~= nil and answer.ok
        -- Our process could not do it: KOReader's own call, in this process, as before. Not after a time
        -- out: a call that hangs would hold the screen.
        if not ok and failure ~= "timeout" then
            log.warn("wifi power: KOReader's way instead")
            ok = log.try("wifi", function()
                if on then mgr:restoreWifiAsync() else mgr:turnOffWifi() end
            end)
        end
        if not on then
            if answer and answer.ok and known == asked_at then known = { enabled = 0, at = time.now() } end
            UIManager:broadcastEvent(Event:new("NetworkDisconnected"))
        end
        if fn then fn(ok) end
    end)
end

return wifi
