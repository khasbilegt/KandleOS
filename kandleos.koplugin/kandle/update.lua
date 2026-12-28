--- Software update: a package sent from the computer goes into the slot that is not running, and
--- session.sh switches to it (docs/SYSTEM-LAYER.md).
---   installed() -> { version, build }          "development", 0 when there is no release file
---   last() -> nil, "installed" or "returned"   what the last update came to, told once
---   start{ on_change } -> { url, address, code } or nil, reason         waits for the computer to send one
---   get(release, { on_change }) -> true or nil, reason                  downloads one (kandle/releases)
---   state() -> { phase, percent, reason, version }; phase: waiting, receiving, downloading, checking,
---              copying, ready, failed or ended
---   pending() -> version of an update that is unpacked and waits for a restart, or nil
---   restart() -> true if on its way            stop()
---   can() -> true, or nil, the reason no update can be taken now and its code: "here", "key" or "trial"
---
--- The package: "KANDLEOS-UPDATE 1", the base64 Ed25519 signature, the manifest's length, each a line;
--- the manifest; the bytes of its "+" files in order. Signed: "KandleOS update 1\n" and the manifest.
--- Manifest: "version X", "build N", then "<sha256> <size> <+|=> <path>" for every file of the slot.
local ffi = require("ffi")
local C = ffi.C
local DataStorage = require("datastorage")
local UIManager = require("ui/uimanager")
local ffiutil = require("ffi/util")
local lfs = require("libs/libkoreader-lfs")
local format = require("kandle/update_format")
local log = require("kandle/log")
local system = require("kandle/system")
local _ = require("kandle/gettext")

pcall(ffi.cdef, "int getppid(void);")
pcall(ffi.cdef, "void sync(void);")

local update = {}

local POLL_SECONDS = 1
local ANSWER_SECONDS = 2 -- for the sender to get its answer before the server stops
local MAX_PACKAGE = 400 * 1024 * 1024
local PACKAGE = "update.kandle"

local configured, job, last_told
local state = { phase = "ended" }

local WORDS = {
    signature = "This update could not be trusted.",
    format = "This is not a KandleOS update.",
    old = "You already have this version or a newer one.",
    damaged = "The update file is damaged.",
    full = "Needs the full update.",
    space = "There is not enough space on the Kindle.",
    trial = "This version is still new. Try again in a few minutes.",
    write = "The Kindle could not save the update.",
    stopped = "The update stopped. Nothing changed.",
    locked = "Too many wrong codes.",
    here = "Updates work only when KandleOS starts the Kindle.",
    key = "This version cannot take updates.",
    network = "The download stopped. Try again.",
    insecure = "The connection to GitHub was not safe. Check the date and time.",
    answer = "GitHub gave no usable answer. Try again later.",
}
local function words(code) return _(WORDS[code] or WORDS.stopped) end

--- Where things are. Only code running in this process can say otherwise (the tests):
--- { slot = the running slot's folder, state = the folder of the state files }.
function update.configure(paths) configured = paths end

--- The folder of the running release, the other slot's, and the folder of the state files.
--- other is nil when this is not running from a slot.
local function places()
    local dir
    if configured then
        dir = configured.slot
    else
        local root = require("kandle/env").root
        root = ffiutil.realpath(root) or root
        dir = root:match("^(.*)/koreader/plugins/kandleos%.koplugin$")
    end
    local top, slot = (dir or ""):match("^(.*)/([ab])$")
    return dir, top and top .. "/" .. (slot == "a" and "b" or "a"),
        configured and configured.state or "/var/local/kandleos", slot
end

local function read(path)
    local f = io.open(path, "rb")
    if not f then return end
    local data = f:read(4096)
    f:close()
    return data
end

local function release_of(dir) return dir and format.release(read(dir .. "/release")) end

function update.installed()
    local release = release_of(places())
    return release or { version = "development", build = 0 }
end

--- Ours in the data folder, outside both slots and on the same storage: the note for last() and the folder
--- a package is received into.
local function note() return DataStorage:getDataDir() .. "/kandleos-update" end
local function inbox() return note() .. "-inbox" end

local function write(path, text)
    local f = io.open(path .. ".tmp", "wb")
    if not f then return false end
    local ok = f:write(text) and ffiutil.fsyncOpenedFile(f)
    ok = f:close() and ok
    return ok and os.rename(path .. ".tmp", path) or false
end

--- session.sh marks a slot once it has switched to it. Asking for a restart proves nothing: the power may
--- go, or the switch may be refused.
local function switched(dir) return lfs.attributes(dir .. "/switched", "mode") ~= nil end

function update.last()
    if last_told then return end
    last_told = true
    local target, seen = (read(note()) or ""):match("^build (%d+)\n?(%a*)")
    target = tonumber(target)
    if not target then return end
    local _dir, other, state_dir = places()
    if update.installed().build ~= target then
        os.remove(note())
        local release = release_of(other)
        if release and release.build == target and switched(other) then return "returned" end
        return
    end
    -- While the new release is on trial it may still give way: keep the note for the old one.
    if lfs.attributes(state_dir .. "/trial", "mode") then
        write(note(), ("build %d\nseen\n"):format(target))
    else
        os.remove(note())
    end
    if seen ~= "seen" then return "installed" end
end

--- An unpacked update that nobody has restarted into yet.
function update.pending()
    local _dir, other, state_dir = places()
    if not other or lfs.attributes(state_dir .. "/trial", "mode") then return end
    if not lfs.attributes(other .. "/ready", "mode") then return end
    local release = release_of(other)
    -- Offered once: a release that was switched to and gave way is not offered again.
    if release and release.build > update.installed().build and not switched(other) then
        return release.version
    end
end

function update.state()
    return { phase = state.phase, percent = state.percent, reason = state.reason, version = state.version }
end

local function public_key()
    local ok, text = pcall(require, "kandle/update_key")
    if not ok or type(text) ~= "string" then return end
    local key = require("kandle/update_crypto").unbase64((text:gsub("%s", "")))
    return key and #key == 32 and key or nil
end

local function set(phase, fields)
    local changed = state.phase ~= phase
    fields = fields or {}
    for _, name in ipairs({ "percent", "reason", "version" }) do
        changed = changed or state[name] ~= fields[name]
    end
    state = { phase = phase, percent = fields.percent, reason = fields.reason, version = fields.version }
    if changed and job and job.on_change then log.try("update on_change", job.on_change, update.state()) end
end

--- What an update leaves behind, however it ended: the half-unpacked slot and the package.
local function clean(other)
    if other then require("kandle/update_install").purge(other .. ".new") end
    local dir = inbox()
    if lfs.attributes(dir, "mode") == "directory" then
        local entries = {}
        for entry in lfs.dir(dir) do
            if entry ~= "." and entry ~= ".." then entries[#entries + 1] = entry end
        end
        for _, entry in ipairs(entries) do os.remove(dir .. "/" .. entry) end
    end
end

--- Ends the server and the child, and removes what they were working on.
local function shut()
    if not job then return end
    local ended = job
    UIManager:unschedule(ended.begin)
    UIManager:unschedule(ended.poll)
    if ended.receiving then
        log.try("update receive stop", function() require("kandle/receive").stop() end)
        ended.receiving = false
    end
    if ended.pid then
        ffiutil.terminateSubProcess(ended.pid)
        C.kill(ended.pid, 9) -- in case it has not made its own process group yet
        ffiutil.isSubProcessDone(ended.pid, true)
        C.close(ended.fd)
        ended.pid = nil
    end
    clean(ended.other)
end

function update.stop()
    shut()
    if job then job.on_change = nil end
    job = nil
    state = { phase = "ended" }
end

local function fail(reason)
    shut()
    set("failed", { reason = reason })
end

local function hear(line)
    local kind, a, b = line:match("^(%a+)\t([^\t]*)\t?(.*)$")
    if kind == "phase" then
        set(a, { percent = tonumber(b) })
    elseif kind == "ready" then
        job.result = { version = a }
    elseif kind == "failed" then
        job.result = { code = a }
    end
end

local function drain()
    local available = ffiutil.getNonBlockingReadSize(job.fd)
    while available and available > 0 do
        local buffer = ffi.new("char[?]", available)
        local n = tonumber(C.read(job.fd, buffer, available))
        if n <= 0 then break end
        job.buffer = job.buffer .. ffi.string(buffer, n)
        available = ffiutil.getNonBlockingReadSize(job.fd)
    end
    job.buffer = job.buffer:gsub("([^\n]*)\n", function(line)
        hear(line)
        return ""
    end)
end

local function poll()
    if not job or not job.pid then return end
    drain()
    local done = ffiutil.isSubProcessDone(job.pid)
    if done then drain() end
    if not done and not job.result then return UIManager:scheduleIn(POLL_SECONDS, job.poll) end
    if not done then ffiutil.isSubProcessDone(job.pid, true) end
    C.close(job.fd)
    job.pid = nil
    local result = job.result or {}
    job.result = nil
    job.after(result)
end

--- Runs `work(say, alive)` in a child, so that the screen stays alive; then after{ version | code }.
local function in_child(work, after)
    local parent = C.getpid()
    local pid, fd = ffiutil.runInSubProcess(function(_, out)
        work(function(...) ffiutil.writeToFD(out, table.concat({ ... }, "\t") .. "\n") end,
             function() return C.getppid() == parent end)
    end, true)
    if not pid then return fail(words("write")) end
    job.pid, job.fd, job.buffer, job.after = pid, fd, "", after
    UIManager:scheduleIn(POLL_SECONDS, job.poll)
end

local download

--- The package is here: check and unpack it.
local function begin()
    if not job then return end
    if job.receiving then
        log.try("update receive stop", function() require("kandle/receive").stop() end)
        job.receiving = false
    end
    local dir, other, state_dir = places()
    local key, build = job.key, update.installed().build
    in_child(function(say, alive)
        local manifest, code = require("kandle/update_install").run{
            package = inbox() .. "/" .. PACKAGE, running = dir, other = other, build = build,
            trial = state_dir .. "/trial", key = key,
            report = function(phase, percent) say("phase", phase, percent) end,
            alive = alive, expected = job.release and job.release.build,
        }
        if manifest then say("ready", manifest.version) else say("failed", code) end
    end, function(result)
        clean(job.other)
        if result.version then return set("ready", { version = result.version }) end
        -- The engine changed too: the small package leaves it out.
        if result.code == "full" and job.release and job.release.full and job.file ~= job.release.full then
            return download(job.release.full)
        end
        set("failed", { reason = words(result.code) })
    end)
end

--- Fetches one of the release's packages into the inbox, then goes on as if it had been sent.
download = function(file)
    job.file = file
    lfs.mkdir(inbox())
    local free = select(3, ffiutil.df(inbox()))
    if file.size > MAX_PACKAGE or free and free < file.size then return fail(words("space")) end
    set("downloading", { percent = 0 })
    local net = require("kandle/releases").config()
    in_child(function(say, alive)
        local target = io.open(inbox() .. "/" .. PACKAGE, "wb")
        if not target then return say("failed", "write") end
        local got, shown, written = 0, 0, true
        local ok, code, detail = require("kandle/fetch").get(file.url, {
            cafile = net.cafile, hosts = net.hosts, limit = file.size,
            alive = function() return written and alive() end,
            on_body = function(piece)
                got, written = got + #piece, target:write(piece) and written
                local percent = math.min(99, math.floor(got * 100 / file.size))
                if percent ~= shown then
                    shown = percent
                    say("phase", "downloading", percent)
                end
            end,
        })
        written = target:close() and written
        if not written then return say("failed", "write") end
        if not ok then
            print("KandleOS update: download:", code, detail)
            return say("failed", code)
        end
        if got ~= file.size then return say("failed", "network") end
        say("ready", "downloaded")
    end, function(result)
        if result.version then return job.begin() end
        fail(words(result.code or "network"))
    end)
end

--- The receiver's news.
local function received(news)
    if not job or not job.receiving or job.arrived then return end
    local item = news.items[#news.items]
    if news.ended then
        job.receiving = false
        shut()
        return set("ended", { reason = words("stopped") })
    end
    if item and item.status == "done" then
        job.arrived = true
        set("checking", { percent = 0 })
        UIManager:scheduleIn(ANSWER_SECONDS, job.begin)
    elseif item and item.status == "failed" then
        -- Not at once: the sender is still reading why, and the screen turns Wi-Fi off on hearing this.
        job.arrived = true
        local reason = item.reason or words("stopped")
        job.begin = function() log.try("update", fail, reason) end
        UIManager:scheduleIn(ANSWER_SECONDS, job.begin)
    elseif item then
        set("receiving", { percent = item.percent })
    elseif news.locked then
        fail(words("locked"))
    end
end

--- Whether an update can be taken, asked before Wi-Fi is turned on for one.
function update.can()
    local _dir, other, state_dir, slot = places()
    if not other or not system.can("reboot")
            or (read(state_dir .. "/slot") or ""):match("^%a*") ~= slot then
        return nil, words("here"), "here"
    end
    if not public_key() then return nil, words("key"), "key" end
    if lfs.attributes(state_dir .. "/trial", "mode") then return nil, words("trial"), "trial" end
    return true
end

--- Removes a package that a crash or a power cut left, unless one is on its way.
function update.sweep() if not job then clean() end end

--- opts.on_change(state); opts.ip, port and reserve are for the tests.
function update.start(opts)
    update.stop()
    local can, why = update.can()
    if not can then return nil, why end
    local _dir, other = places()
    local key = public_key()
    clean(other)
    lfs.mkdir(inbox())
    local this = { key = key, other = other, on_change = opts.on_change }
    this.begin, this.poll = function() log.try("update", begin) end, function() log.try("update", poll) end
    local receive = require("kandle/receive")
    local server, reason, no_address = receive.start{
        accept = "update", dir = inbox(), ip = opts.ip, port = opts.port, reserve = opts.reserve,
        max = MAX_PACKAGE,
        on_change = function(news) log.try("update", received, news) end,
    }
    if not server then return nil, reason, no_address end
    job, this.receiving = this, true
    state = { phase = "waiting" }
    return server
end

--- Downloads and unpacks a release of kandle/releases. The smaller package first.
function update.get(release, opts)
    update.stop()
    local can, why = update.can()
    if not can then return nil, why end
    local _dir, other = places()
    local this = { key = public_key(), other = other, on_change = opts.on_change, release = release }
    this.begin, this.poll = function() log.try("update", begin) end, function() log.try("update", poll) end
    clean(other)
    job, state = this, { phase = "ended" }
    download(release.update or release.full)
    return state.phase ~= "failed" or nil, state.reason
end

--- session.sh makes the switch once we have ended, then restarts the Kindle.
function update.restart()
    local _dir, other, state_dir = places()
    if not update.pending() or lfs.attributes(state_dir .. "/trial", "mode") then return false end
    local release = release_of(other)
    if not write(note(), ("build %d\n"):format(release.build)) then return false end
    C.sync()
    if not system.can("reboot") or not system.write("action", "update") then
        os.remove(note())
        return false
    end
    system.quit(0)
    return true
end

return update
