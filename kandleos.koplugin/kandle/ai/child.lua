--- The process that answers one question, forked from KOReader by kandle/ai: one request, and more while the
--- answer asks for searches. It touches no screen, setting or file, logs nothing, and tells the other side only
--- through the pipe, in messages of a letter, a length, a newline and that many bytes:
---   C seconds   connecting (after waiting that long)     S   connected, the request is going out
---   A           bytes have arrived                       T   a piece of the answer
---   B 1|        a search of the book starts              W 1|   of the web; 1: the text so far is taken back
---   K seconds   the book is being searched               R   the text so far is replaced by what follows
---   M json      what was searched and cited              E ok|cut|<reason> [for the log]   the end
local ffi = require("ffi")
local C = ffi.C
local socket = require("socket")
local json = require("rapidjson")
require("ffi/posix_h")
local http = require("kandle/ai/http")
local prompts = require("kandle/ai/prompts")

pcall(ffi.cdef, "int getppid(void);")
pcall(ffi.cdef, "int prctl(int, ...);")
pcall(ffi.cdef, "unsigned int alarm(unsigned int);")
pcall(ffi.cdef, "typedef void (*kandle_handler)(int); kandle_handler signal(int, kandle_handler);")

local child = {}

local RETRY_AFTER_LIMIT = 5 -- seconds; asked to wait longer, we do not try again
local REQUESTS, SEARCHES = 6, 5 -- for one question
local WEB_SEARCHES = 6 -- for one question; so many and no more rounds are begun (one request may make three)
local SEARCH_SECONDS = 60
local PREAMBLE = 300 -- bytes; shorter, uncited text before a search is taken back
local PLACES = 10 -- of one search, sent to the service
local CITED = 20 -- places, and sources, told at the end
local TAIL_LIMIT = 128 * 1024

local function writer(fd)
    return function(kind, payload)
        payload = payload or ""
        local data = kind .. #payload .. "\n" .. payload
        local at = ffi.cast("const char *", data)
        local left = #data
        while left > 0 do
            local n = tonumber(C.write(fd, at, left))
            if n <= 0 then C._exit(0) end -- nobody is listening
            at, left = at + n, left - n
        end
    end
end

--- The answer as the other side holds it: what was told, what it cites, what was taken back.
local function answer(say)
    local a = { kept = {}, cited = {}, taken = nil, broken = false }

    function a:kept_text()
        self.kept = { table.concat(self.kept) }
        return self.kept[1]
    end

    function a:tell(text)
        if text == "" then return end
        if self.broken then
            self.broken = false
            if not self:kept_text():find("%s$") then
                self.kept[#self.kept + 1] = "\n\n"
                say("T", "\n\n")
            end
        end
        self.kept[#self.kept + 1] = text
        say("T", text)
    end

    --- A search starts. A few words said before it, citing nothing, were not yet the answer.
    function a:search(what)
        local so_far, fresh = self:kept_text(), false
        if so_far ~= "" then
            if #self.cited == 0 and #so_far < PREAMBLE then
                if so_far:find("%S") then self.taken, self.taken_in = so_far, self.round end
                self.kept, self.broken, fresh = {}, false, true
            else
                self.broken = true
            end
        end
        say(what == "web" and "W" or "B", fresh and "1" or "")
    end

    --- All of it is taken back: the question is asked anew.
    function a:restart()
        if self:kept_text() ~= "" then say("R") end
        self.kept, self.broken, self.taken = {}, false, nil
    end

    --- At the end: with nothing said since the last search, what was taken back is the answer. `only`: of
    --- that request alone.
    function a:settle(only)
        if self.taken and (not only or self.taken_in == only) and not self:kept_text():find("%S") then
            say("R")
            say("T", self.taken)
        end
    end

    return a
end

--- One request. Returns how it ended, what for the log, whether another try may help and after how long; then
--- whether it told any text and, when the answer goes on, the function that gives the turn.
local function attempt(job, say, request, said, used)
    local service = job.service
    local conn, why, detail = http.connect(job.host, job.port, job.cafile, job.connect)
    if not conn then
        -- A connect that used up its time is not tried again.
        return why, detail, why == "network" and detail ~= "timeout" and detail ~= "wantread"
    end
    say("S")

    local lines = { "POST " .. request.path .. " HTTP/1.1",
                    "host: " .. job.host .. (job.port ~= 443 and ":" .. job.port or ""),
                    "accept: text/event-stream", "accept-encoding: identity", "connection: close",
                    "content-length: " .. #request.body }
    for _, header in ipairs(request.headers) do lines[#lines + 1] = header[1] .. ": " .. header[2] end
    if not http.send(conn, table.concat(lines, "\r\n") .. "\r\n\r\n" .. request.body) then
        return "no_answer", "not sent"
    end

    local outcome, again, heard = nil, false, false
    local feed, turn = service.stream()
    local events = http.events(function(data)
        if outcome then return end
        local what, value, retry, note = feed(data)
        if what == "text" then
            heard = true
            said:tell(value)
        elseif what == "cite" then
            said.cited[#said.cited + 1] = value
        elseif what == "search" then
            if value == "web" then used.web_searches = (used.web_searches or 0) + 1 end
            said:search(value)
        elseif what == "searched" then
            used.web = true
        elseif what == "stop" then
            outcome, detail = value, nil
        elseif what == "error" then
            outcome, again, detail = value, retry, note
        end
    end)
    local response, failure, long = nil, {}, false
    response = http.response(function(piece)
        if response.status == 200 then
            long = not events(piece) or long
        elseif #failure < 64 then
            failure[#failure + 1] = piece:sub(1, 4096)
        end
    end)

    local told = 0
    conn:settimeout(0.2)
    while true do
        local data, err, partial = conn:receive(16384)
        data = data or partial
        if data and data ~= "" then
            if not response:feed(data) or long then return "no_answer", "answer not understood" end
            if math.abs(socket.gettime() - told) >= 1 then -- the clock may be set back
                told = socket.gettime()
                say("A")
            end
        end
        if outcome then
            conn:close()
            return outcome, detail, again, nil, heard, turn
        end
        local over = response.done or (err and err ~= "wantread" and err ~= "timeout" and err ~= "wantwrite")
        if over then break end
    end

    local status = response.status
    if not status then return "no_answer", "closed with no answer" end
    if status == 200 then return "no_answer", "stream cut off", false, nil, heard end
    local body = table.concat(failure)
    if service.web_off(status, body) then return "web_off", "web search is off" end
    local reason, retry, note = service.failure(status, body)
    if status == 400 and reason == "no_answer" then return "rejected", note end
    return reason, note, retry, tonumber(response.headers["retry-after"])
end

--- A place of the book as the service reads it, about 900 bytes together.
local function excerpt(place, source)
    local text = prompts.cut(place.before, 300, true) .. prompts.cut(place.match, 300) .. prompts.cut(place.after, 300)
    if not text:find("%S") then return nil end
    local chapter = prompts.cut(place.chapter, 200)
    local label = place.label or place.page
    label = (type(label) == "string" or type(label) == "number") and prompts.cut(tostring(label), 20) or ""
    local title = chapter
    if label ~= "" then title = chapter ~= "" and chapter .. ", page " .. label or "Page " .. label end
    return { source = source, title = title ~= "" and title or "In this book", text = text }
end

--- One call for the book, answered. `book` keeps the places given out, by the name each was given.
local function look_up(job, say, call, book, used)
    local service = job.service
    if not call.query then return service.failed(call.id, "That search needs a query of some text.") end
    book.searches = book.searches + 1
    say("K", tostring(SEARCH_SECONDS))
    local ok, found = pcall(job.search, prompts.cut(call.query, 200))
    if not ok or type(found) ~= "table" or type(found.places) ~= "table" then
        return service.failed(call.id, "The search failed.")
    end
    used.book = true
    local list = {}
    for _, place in ipairs(found.places) do
        if #list == PLACES then break end
        local one = type(place) == "table" and excerpt(place, "place-" .. (book.count + 1))
        if one then
            book.count = book.count + 1
            book[one.source] = place
            list[#list + 1] = one
        end
    end
    if #list == 0 then return service.nothing(call.id) end
    return service.found(call.id, list)
end

--- A web address as it may be shown and opened: the host without "www.", or nil.
local function host_of(url)
    if #url > 500 or url:find("[%z\1-\32\127]") then return nil end
    local host = url:match("^[Hh][Tt][Tt][Pp][Ss]?://([^/?#]+)")
    if not host then return nil end
    host = host:gsub("^.*@", ""):gsub(":%d*$", ""):lower():gsub("^www%.", "")
    return host ~= "" and prompts.cut(host, 200) or nil
end

--- The message of what was searched and cited.
function child.tail(used, citations, book)
    local places, sources, seen = json.array({}), json.array({}), {}
    for _, citation in ipairs(citations) do
        if citation.source then
            local place = book[citation.source]
            local ok, key = pcall(function()
                return json.encode({ place.start, place["end"], place.page, place.before, place.match })
            end)
            if ok and not seen[key] and #places < CITED then
                seen[key] = true
                places[#places + 1] = place
            end
        elseif not seen[citation.url] and #sources < CITED then
            local host = host_of(citation.url)
            if host then
                seen[citation.url] = true
                local title = type(citation.title) == "string" and prompts.cut(citation.title, 200) or ""
                title = prompts.clean(title):gsub("%s+", " ")
                sources[#sources + 1] = { title = title ~= "" and title or host, url = citation.url, host = host }
            end
        end
    end
    while true do
        local ok, message = pcall(json.encode, { used = used, places = places, sources = sources })
        if ok and #message <= TAIL_LIMIT then return message end
        if #places == 0 then return "" end
        table.remove(places)
    end
end

local function run(job, say)
    local service = job.service
    local said = answer(say)
    local used = { book = false, web = false }
    local book = { count = 0, searches = 0 }
    local on = { web = job.web, book = job.search ~= nil }
    local plain -- why it was asked again without the searches, for the log
    local function opening()
        local messages = {}
        for i, message in ipairs(job.messages) do messages[i] = message end
        return messages
    end
    local messages = opening()

    local requests, outcome, detail, turn = 0, nil, nil, nil
    while true do
        requests = requests + 1
        said.round = requests
        local tries = 0
        while true do
            tries = tries + 1
            say("C", "0")
            local request = service.request(job.system(on), messages, job.key, service.tools(on))
            local again, after, heard
            local cited, web = #said.cited, used.web
            outcome, detail, again, after, heard, turn = attempt(job, say, request, said, used)
            local wait = after or job.retry_wait
            if outcome == "web_off" and on.web then
                on.web, tries = false, tries - 1
            elseif outcome == "rejected" and (on.web or on.book) then
                -- The service takes no such request. Better the answer without a search than none.
                on, plain = { web = false, book = false }, detail
                messages, tries = opening(), 0
                used.web, used.book, said.cited = false, false, {}
                said:restart()
            elseif tries == 2 or not again or heard or not job.online or wait > RETRY_AFTER_LIMIT then
                if outcome == "web_off" or outcome == "rejected" then outcome = "no_answer" end
                break
            else
                -- What the failed try cited or found is not part of the answer.
                for i = #said.cited, cited + 1, -1 do said.cited[i] = nil end
                used.web = web
                say("C", tostring(math.ceil(wait)))
                socket.sleep(wait)
            end
        end

        if (outcome ~= "tool_use" and outcome ~= "pause_turn") or requests == REQUESTS then break end
        local content, calls = turn()
        if #content == 0 or (outcome == "tool_use" and #calls == 0) then break end
        messages[#messages + 1] = { role = "assistant", content = content }
        if outcome == "tool_use" then
            local results = json.array({})
            for _, call in ipairs(calls) do
                if not (call.book and job.search) then
                    results[#results + 1] = service.failed(call.id, "There is no such tool.")
                elseif book.searches >= SEARCHES or requests >= REQUESTS - 1
                        or (used.web_searches or 0) >= WEB_SEARCHES then
                    results[#results + 1] = service.failed(call.id,
                        "Search limit reached. Answer now with what you have.")
                else
                    results[#results + 1] = look_up(job, say, call, book, used)
                end
            end
            messages[#messages + 1] = { role = "user", content = results }
        end
    end

    if outcome == "tool_use" or outcome == "pause_turn" then
        -- Still searching when it had to stop: what stands is the answer, or what the last request said
        -- before its search. Words from before an earlier search are not one.
        outcome, detail = "ok", nil
        said:settle(requests)
    elseif outcome == "ok" or outcome == "cut" then
        said:settle()
    end
    if outcome == "ok" or outcome == "cut" then
        say("M", child.tail(used, said.cited, book))
        detail = plain and "without searches: " .. plain or detail
    end
    say("E", outcome .. " " .. (detail or ""))
end

--- job: { service, key, messages, system(on) -> str, web = bool, search = function(query)|nil,
---        host, port, cafile, connect, whole, retry_wait, online, parent }
function child.run(job, fd)
    local say = writer(fd)
    -- KOReader gone without cancel(): end at once, also in the middle of a connect or a wait.
    if ffi.os == "Linux" then C.prctl(1, ffi.cast("unsigned long", 9)) end -- PR_SET_PDEATHSIG, SIGKILL
    if C.getppid() ~= job.parent then return end -- it went before that was said
    -- And should KOReader itself hang, we still end.
    pcall(function()
        C.signal(14, nil) -- SIGALRM: the default, to end the process
        C.alarm(math.ceil(job.whole) + 10)
    end)
    -- An error's message may hold what was sent: it is not passed on, to a log or anywhere.
    if not pcall(run, job, say) then say("E", "no_answer it failed") end
end

return child
