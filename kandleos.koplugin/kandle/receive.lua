--- Books from a phone or computer on the same Wi-Fi. The server (receive_server.lua) runs in a forked
--- child, so the screen never freezes; this side opens the firewall, hears the child and cleans up.
---   start{ dir, on_change = function(state) } -> { url, address, code } or nil, reason, no_address
---   stop()   state() -> { items = { { name, status, percent, reason } }, connected, locked }
--- `locked`: too many wrong codes from all senders together (one address is locked out by itself sooner and
--- not told of here), only a new start gives a new one (the URL still works).
--- state().ended: the server's process ended by itself, without stop().
--- start{ accept = "update", dir, max, on_change } takes one .kandle file of at most `max` bytes
--- (400 MB), saved as update.kandle, and no books (kandle/update.lua).
--- start{ accept = "photo", on_change } takes one JPEG or PNG of at most 20 MB for the lockscreen, checked
--- and decoded in a process of its own (kandle/lock_style.lua), and the "if found" words; state().words is
--- what was last typed, already saved.
--- start{ accept = "key", on_change } takes one API key and saves it with kandle/ai/store; state().saved
--- says that it has. The url then ends in "#" and a secret, which the browser keeps to itself and the
--- page seals the key with.
local ffi = require("ffi")
local C = ffi.C
local DataStorage = require("datastorage")
local Device = require("device")
local UIManager = require("ui/uimanager")
local ffiutil = require("ffi/util")
local lfs = require("libs/libkoreader-lfs")
local _ = require("kandle/gettext")
local log = require("kandle/log")
local server = require("kandle/receive_server")

pcall(ffi.cdef, "int getppid(void);")

local receive = {}

local PORTS = { 8780, 8781, 8782, 8783 }
local POLL_SECONDS = 1

local job
local items, by_id, connected, locked, ended_alone, saved = {}, {}, false, false, false, false
local words

local function marker() return DataStorage:getDataDir() .. "/cache/kandleos-receive" end

--- A Kindle drops incoming connections. The rules as KOReader's SSH plugin writes them; "D" removes
--- what "A" added.
local function firewall(action, port)
    if not Device:isKindle() then return end
    os.execute(("iptables -%s INPUT -p tcp --dport %d -m conntrack --ctstate NEW,ESTABLISHED -j ACCEPT"):format(action, port))
    os.execute(("iptables -%s OUTPUT -p tcp --sport %d -m conntrack --ctstate ESTABLISHED -j ACCEPT"):format(action, port))
end

--- Closes the port and removes unfinished files.
local function tidy(port, dir)
    firewall("D", port)
    if lfs.attributes(dir, "mode") == "directory" then
        for entry in lfs.dir(dir) do
            if entry:match(server.PART) then os.remove(dir .. "/" .. entry) end
        end
    end
    os.remove(marker())
end

--- What an earlier run left behind if it was killed.
local function tidy_leftover()
    local f = io.open(marker(), "r")
    if not f then return end
    local port, dir = tonumber(f:read("*l") or ""), f:read("*l")
    f:close()
    if port and dir then tidy(port, dir) end
end

local function find_ip()
    local net = require("ffi/netinfo"):new()
    local ok, interfaces = pcall(net.retrieve, net)
    net:free()
    local found
    for _, interface in ipairs(ok and interfaces or {}) do
        local ip = interface.ipv4 and interface.ipv4:match("^[%d%.]+")
        if ip and (interface.wireless or not found) then found = ip end
    end
    return found
end

local function hex(bytes)
    return (bytes:gsub(".", function(b) return ("%02x"):format(b:byte()) end))
end

local function random(n)
    local f = assert(io.open("/dev/urandom", "rb"))
    local bytes = f:read(n)
    f:close()
    return bytes
end

function receive.state()
    local list = {}
    for i, item in ipairs(items) do
        list[i] = { name = item.name, status = item.status, percent = item.percent, reason = item.reason }
    end
    return { items = list, connected = connected, locked = locked, ended = ended_alone, words = words,
             saved = saved }
end

--- One tab-separated line from the child. Returns true if something changed.
local function hear(line)
    local field = {}
    for value in (line .. "\t"):gmatch("([^\t]*)\t") do field[#field + 1] = value end
    if field[1] == "connected" then
        local was = connected
        connected = true
        return not was
    elseif field[1] == "locked" then
        locked = true
        return true
    elseif field[1] == "saved" then
        saved = true
        return true
    elseif field[1] == "words" then
        -- The server cannot write settings.
        words = field[2]
        log.try("if found", function()
            require("kandle/lock_style").setFound(words)
            G_reader_settings:flush()
        end)
        return true
    end
    local id = tonumber(field[2])
    if field[1] ~= "item" or not id then return false end
    local item = by_id[id]
    if not item then
        item = {}
        by_id[id] = item
        items[#items + 1] = item
    end
    item.status, item.percent, item.name = field[3], tonumber(field[4]), field[5]
    item.reason = field[6] ~= "" and _(field[6]) or nil
    return true
end

--- Reads what the child has said, without waiting.
local function drain()
    local changed = false
    local available = ffiutil.getNonBlockingReadSize(job.fd)
    while available and available > 0 do
        local buffer = ffi.new("char[?]", available)
        local n = tonumber(C.read(job.fd, buffer, available))
        if n <= 0 then break end
        job.buffer = job.buffer .. ffi.string(buffer, n)
        available = ffiutil.getNonBlockingReadSize(job.fd)
    end
    job.buffer = job.buffer:gsub("([^\n]*)\n", function(line)
        changed = hear(line) or changed
        return ""
    end)
    return changed
end

local function changed()
    if job and job.on_change then log.try("receive on_change", job.on_change, receive.state()) end
end

local function end_job()
    local ended = job
    drain()
    C.close(ended.fd)
    job = nil
    UIManager:unschedule(ended.poll)
    tidy(ended.port, ended.dir)
    connected = false
    for i = 1, #items do -- "_" is gettext here
        local item = items[i]
        if item.status == "receiving" then item.status, item.reason = "failed", _("Stopped before it arrived.") end
    end
end

function receive.stop()
    if not job then return end
    ffiutil.terminateSubProcess(job.pid)
    C.kill(job.pid, 9) -- in case it has not made its own process group yet
    ffiutil.isSubProcessDone(job.pid, true)
    end_job()
end

local function poll()
    if not job then return end
    local news = drain()
    if ffiutil.isSubProcessDone(job.pid) then
        log.warn("receive server ended")
        local on_change = job.on_change
        ended_alone = true
        end_job()
        if on_change then log.try("receive on_change", on_change, receive.state()) end
        return
    end
    UIManager:scheduleIn(POLL_SECONDS, job.poll)
    if news then changed() end
end

--- ip, port and reserve are for the tests.
function receive.start(opts)
    receive.stop()
    tidy_leftover()
    items, by_id, connected, locked, ended_alone, saved = {}, {}, false, false, false, false
    words = nil
    local photo = opts.accept == "photo"
    local lock_style = photo and require("kandle/lock_style")
    local keyed = opts.accept == "key"
    local store = keyed and require("kandle/ai/store")
    local cache = DataStorage:getDataDir() .. "/cache"
    lfs.mkdir(cache)
    -- A key is no file of its own here: the store saves it.
    local dir = opts.dir or photo and lock_style.photoDir() or keyed and cache
    if not dir or lfs.attributes(dir, "mode") ~= "directory" then return nil, _("The books folder is missing.") end
    local ip = opts.ip or find_ip()
    if not ip then return nil, _("Connect to Wi-Fi first."), true end

    local socket = require("socket")
    local listener, port
    for _, candidate in ipairs(opts.port and { opts.port } or PORTS) do
        listener = socket.bind("*", candidate)
        if listener then
            port = candidate
            break
        end
    end
    if not listener then return nil, _("Could not start receiving. Restart the Kindle and try again.") end

    local name = photo and "/web/photo.html" or keyed and "/web/key.html" or "/web/send.html"
    local file = io.open(require("kandle/env").root .. name, "rb")
    if not file then
        listener:close()
        return nil, _("Could not start receiving. Restart the Kindle and try again.")
    end
    local page = file:read("*a")
    file:close()

    local token = hex(random(16))
    local secret = keyed and random(32)
    local typed = keyed and hex(random(16)) -- the address typed by hand leads here, not to the QR code's
    local a, b, c = random(3):byte(1, 3)
    local code = ("%04d"):format((a * 65536 + b * 256 + c) % 10000)
    local address = ip .. ":" .. port

    local note = io.open(marker(), "w")
    if note then
        note:write(port, "\n", dir, "\n")
        note:close()
    end
    firewall("A", port)

    local parent = C.getpid()
    local pid, fd = ffiutil.runInSubProcess(function(_, out)
        server.run{
            listener = listener, address = address, token = token, code = code, dir = dir, page = page,
            reserve = opts.reserve, accept = opts.accept, max = opts.max,
            photo = photo and (opts.photo or lock_style.photoSizes()),
            words = photo and (lock_style.found() or "") or nil,
            secret = secret, typed = typed, check = store and store.looksRight, save = store and store.saveKey,
            report = function(...)
                local field = { ... }
                for i = 1, select("#", ...) do field[i] = tostring(field[i]):gsub("[\t\n]", " ") end
                ffiutil.writeToFD(out, table.concat(field, "\t") .. "\n")
            end,
            -- KOReader gone without stop(): do not keep the port open.
            alive = function() return C.getppid() == parent end,
        }
        tidy(port, dir)
    end, true)
    listener:close()
    if not pid then
        tidy(port, dir)
        return nil, _("Could not start receiving. Restart the Kindle and try again.")
    end
    job = { pid = pid, fd = fd, port = port, dir = dir, buffer = "", on_change = opts.on_change }
    job.poll = function() poll() end
    UIManager:scheduleIn(POLL_SECONDS, job.poll)
    local url = "http://" .. address .. "/" .. token .. (secret and "#" .. hex(secret) or "")
    return { url = url, address = address, code = code }
end

return receive
