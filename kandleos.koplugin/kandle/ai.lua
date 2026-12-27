--- Asks the AI about words in a book, without ever holding the screen: the request is made by a forked
--- process (kandle/ai/child.lua), which this side reads and watches from the UI loop.
---   ai.ready()  ai.name()
---   ai.ask{ kind, text, before, after, title, author, question, history, search, on_text, on_status,
---           on_done } -> job
---   job:cancel()   ai.stop()   every job cancelled
--- on_text(text so far), at most about three a second; on_done once, unless cancelled, with
--- { ok = true, text, cut, used = { book, web }, places, sources } or { ok = false, reason }.
--- search(query) -> { total, places } looks in the book; it is called only in the forked process.
--- on_status("book"|"web", fresh) when a search starts; fresh: the text told so far is taken back.
--- places: those of the book the text cites; sources: { title, url, host } of the web. None of the
--- callbacks is called before ask returns.
--- The key, the words and the answers are in no log, file, argument or environment.
local ffi = require("ffi")
local C = ffi.C
local UIManager = require("ui/uimanager")
local ffiutil = require("ffi/util")
local json = require("rapidjson")
local time = require("ui/time")
local log = require("kandle/log")
local store = require("kandle/ai/store")
local prompts = require("kandle/ai/prompts")
local service = require("kandle/ai/claude")

pcall(ffi.cdef, "int getpid(void);")

local ai = {}

local POLL = 0.1
local BATCH = time.s(0.34)
local TEXT_LIMIT = 64 * 1024 -- bytes of one answer
local TAIL_LIMIT = 256 * 1024 -- bytes of what was searched and cited
local REASONS = { bad_key = true, no_credit = true, busy = true, refused = true, no_answer = true,
                  insecure = true, network = true }

-- Seconds. cafile is KOReader's own list, in the folder it runs in.
local DEFAULTS = { host = service.host, port = service.port, cafile = "data/ca-bundle.crt",
                   connect = 15, idle = 45, whole = 120, whole_tools = 180, retry_wait = 1.5 }
local config = DEFAULTS
local jobs = {}

--- For the tests only: nothing on a device calls this, and no setting or environment reaches it.
function ai.configure(overrides)
    config = setmetatable(overrides or {}, { __index = DEFAULTS })
end

function ai.ready() return store.key() ~= nil end
function ai.name() return service.name end

local function offline()
    local ok, off = pcall(function()
        local wifi = require("kandle/wifi")
        return not (wifi.on() and wifi.connected())
    end)
    return ok and off
end

local function reap(pid)
    if not ffiutil.isSubProcessDone(pid) then UIManager:scheduleIn(POLL, reap, pid) end
end

--- Kills the job's process, if it still has one, and closes the pipe.
local function stop_child(job)
    if not job.pid then return end
    if not ffiutil.isSubProcessDone(job.pid) then
        ffiutil.terminateSubProcess(job.pid)
        C.kill(job.pid, 9) -- in case it has not made its own process group yet
        reap(job.pid)
    end
    C.close(job.fd)
    job.pid = nil
end

local Job = {}
Job.__index = Job

function Job:cancel()
    if self.over then return end
    self.over = true
    jobs[self] = nil
    if self.tick then UIManager:unschedule(self.tick) end
    stop_child(self)
end

function ai.stop()
    for job in pairs(jobs) do job:cancel() end
end

--- A callback of the sheet. Of an error only the place is logged: its message may quote the answer.
local function call(fn, ...)
    if not fn then return end
    local ok, err = pcall(fn, ...)
    if not ok then log.err("ai callback failed", tostring(err):match("^[^\n]-:%d+:") or "") end
end

local function is(value, kind) return type(value) == kind end

--- A decoded value without the JSON nulls, which would pass for something.
local function plain(value, depth)
    if is(value, "userdata") then return nil end
    if not is(value, "table") or depth > 8 then return value end
    for k, v in pairs(value) do value[k] = plain(v, depth + 1) end
    return value
end

--- What was searched and cited, from the message of it. Anything wrong with it: nothing was.
local function told_of(payload)
    local used, places, sources = { book = false, web = false }, {}, {}
    local ok, value = false, nil
    if payload and #payload <= TAIL_LIMIT then ok, value = pcall(json.decode, payload) end
    if ok and is(value, "table") then
        if is(value.used, "table") then
            used.book, used.web = value.used.book == true, value.used.web == true
        end
        for _, place in ipairs(is(value.places, "table") and value.places or {}) do
            if is(place, "table") then places[#places + 1] = plain(place, 1) end
        end
        for _, source in ipairs(is(value.sources, "table") and value.sources or {}) do
            if is(source, "table") and is(source.title, "string") and is(source.url, "string")
                    and is(source.host, "string") then
                sources[#sources + 1] = { title = source.title, url = source.url, host = source.host }
            end
        end
    end
    return used, places, sources
end

--- `outcome` is "ok", "cut" or a reason; detail is safe to log.
local function finish(job, outcome, detail)
    if job.over then return end
    local result
    local text = (outcome == "ok" or outcome == "cut") and prompts.clean(table.concat(job.parts)) or ""
    if text ~= "" then
        if detail and detail ~= "" then log.warn("ai:", detail) end
        result = { ok = true, text = text, cut = outcome == "cut" or job.clipped == true }
        result.used, result.places, result.sources = told_of(job.tail)
    else
        if outcome == "ok" or outcome == "cut" then outcome, detail = "no_answer", "empty answer" end
        if detail and detail ~= "" then log.warn("ai:", outcome, detail) end
        if outcome == "network" then outcome = offline() and "no_wifi" or "no_answer" end
        result = { ok = false, reason = outcome }
    end
    job.parts, job.tail = {}, nil
    job:cancel()
    call(job.on_done, result)
end

--- One message from the child.
local function hear(job, kind, payload)
    if kind == "C" then
        job.connecting = true
        job.deadline = time.now() + time.s(config.connect + (tonumber(payload) or 0))
    elseif kind == "S" or kind == "A" then
        job.connecting = false
        job.deadline = time.now() + time.s(config.idle)
    elseif kind == "T" then
        job.size = job.size + #payload
        job.parts[#job.parts + 1] = payload
        job.news = true
        if job.size > TEXT_LIMIT then job.ended = { "no_answer", "answer too long" } end
    elseif kind == "B" or kind == "W" then
        job.connecting = false
        job.deadline = time.now() + time.s(config.idle)
        local fresh = payload == "1"
        if fresh then job.parts, job.size, job.news = {}, 0, false end
        job.statuses[#job.statuses + 1] = { kind == "B" and "book" or "web", fresh }
    elseif kind == "K" then
        job.connecting = false
        job.deadline = time.now() + time.s(tonumber(payload) or config.idle)
    elseif kind == "R" then
        job.parts, job.size, job.news = {}, 0, false
    elseif kind == "M" then
        job.tail = payload
    elseif kind == "E" then
        local outcome, detail = payload:match("^(%S*) ?(.*)$")
        if outcome ~= "ok" and outcome ~= "cut" and not REASONS[outcome] then outcome = "no_answer" end
        job.ended = job.ended or { outcome, (detail:gsub("[^%w _%-%.:]", " "):sub(1, 120)) }
    end
end

--- Reads what the child has said, without waiting. A message may arrive in pieces.
local function drain(job)
    local available = ffiutil.getNonBlockingReadSize(job.fd)
    while available and available > 0 do
        local buffer = ffi.new("char[?]", available)
        local n = tonumber(C.read(job.fd, buffer, available))
        if n <= 0 then break end
        job.buffer = job.buffer .. ffi.string(buffer, n)
        available = ffiutil.getNonBlockingReadSize(job.fd)
    end
    local from = 1
    while true do
        local kind, length, start = job.buffer:match("^(%u)(%d+)\n()", from)
        length = tonumber(length)
        if not kind or #job.buffer < start + length - 1 then break end
        hear(job, kind, job.buffer:sub(start, start + length - 1))
        from = start + length
    end
    job.buffer = job.buffer:sub(from)
end

local function tell_text(job)
    if not job.on_text then return end
    local text = prompts.clean(table.concat(job.parts), true)
    job.news = false
    if text ~= "" then
        job.told = time.now()
        call(job.on_text, text)
    end
end

local function watch(job)
    if job.over then return end
    -- Asleep: the request ends here, and the sheet hears of it once the screen is its own again.
    if require("device").screen_saver_mode then
        stop_child(job)
        job.ended = { "no_answer" }
        UIManager:scheduleIn(1, job.tick)
        return
    end
    if job.pid then
        -- Asked first: what a process wrote before it ended is then all in the pipe.
        local gone = ffiutil.isSubProcessDone(job.pid)
        drain(job)
        local now = time.now()
        if not job.ended then
            if gone then
                job.ended = { "no_answer", "process ended" }
            elseif now >= job.whole then
                job.ended = { "no_answer", "took too long" }
            elseif now >= job.deadline then
                job.ended = { job.connecting and "network" or "no_answer", "no reply in time" }
            end
        end
    end
    if job.ended then return finish(job, job.ended[1], job.ended[2]) end
    while job.statuses[1] do
        local what, fresh = unpack(table.remove(job.statuses, 1))
        -- Text that stays is told before the word of the search that follows it.
        if not fresh and job.news then tell_text(job) end
        if job.over then return end
        call(job.on_status, what, fresh)
        if job.over then return end
    end
    if job.news and time.now() - job.told >= BATCH then
        tell_text(job)
        if job.over then return end -- cancelled from inside it
    end
    UIManager:scheduleIn(POLL, job.tick)
end

local function start(job, request)
    if not store.enabled() then
        job.ended = { "no_answer", "switched off" }
        return UIManager:nextTick(job.tick)
    end
    local key = store.key()
    if not key then
        job.ended = { "no_key" }
        return UIManager:nextTick(job.tick)
    end
    local answer_in, translate_into = store.answerIn(), store.translateInto()
    local searching = request.kind ~= "translate"
    local web = searching and store.webSearch()
    local search = searching and type(request.search) == "function" and request.search or nil
    local function system(on) return (prompts.build(request, answer_in, translate_into, on)) end
    local _, messages, clipped = prompts.build(request, answer_in, translate_into)
    -- A translation of only the first part is not all of it.
    job.clipped = clipped and request.kind == "translate"
    local whole = (web or search) and config.whole_tools or config.whole
    local work = {
        service = service, key = key, messages = messages, system = system, web = web, search = search,
        host = config.host, port = config.port, cafile = config.cafile,
        connect = config.connect, whole = whole, retry_wait = config.retry_wait,
        online = not offline(), parent = C.getpid(),
    }
    local child = require("kandle/ai/child") -- here: what it needs is loaded before the fork
    local pid, fd = ffiutil.runInSubProcess(function(_, out) child.run(work, out) end, true)
    assert(pid, "no process")
    job.pid, job.fd = pid, fd
    job.deadline = time.now() + time.s(config.connect)
    job.whole = time.now() + time.s(whole)
    job.connecting = true
    UIManager:scheduleIn(POLL, job.tick)
end

function ai.ask(request)
    request = type(request) == "table" and request or {}
    local job = setmetatable({ on_text = request.on_text, on_status = request.on_status,
                               on_done = request.on_done, statuses = {}, buffer = "", parts = {}, size = 0, told = 0 }, Job)
    jobs[job] = true
    job.tick = function()
        local ok = pcall(watch, job)
        if not ok then
            log.err("ai watch failed")
            finish(job, "no_answer")
        end
    end
    if not pcall(start, job, request) then
        log.warn("ai: could not ask")
        job.ended = { "no_answer" }
        UIManager:nextTick(job.tick)
    end
    return job
end

return ai
