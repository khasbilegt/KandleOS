--- The HTTP server behind kandle/receive; it runs in the forked child. One request per connection, one
--- file per request with the bytes as the body, streamed to disk. Every connection is a coroutine under
--- one select loop, so several files can arrive at once.
--- No KOReader modules at the top: the specs load this on bare luajit.
local shelf = require("kandle/shelf")

local server = {}

server.PART = "^%.kandle%-upload%-.*%.part$"

local RESERVE = 100 * 1024 * 1024 -- storage left free
local MAX_SIZE = 4 * 1024 * 1024 * 1024 - 1 -- FAT32
local MAX_NAME = 200 -- bytes: with " (99)" or ".sdr" it stays under the 255 of a file system
local MAX_HEAD, CHUNK = 8192, 65536
-- One address may not take every connection; 8 is above the 6 a browser opens.
local MAX_CONNECTIONS, MAX_PER_PEER = 24, 8
-- Wrong codes: from one address, and from all of them together, after which the code is dead.
local CODE_TRIES, CODE_TRIES_ALL = 5, 20
local MAX_UPDATE = 400 * 1024 * 1024
local UPDATE_NAME = "update.kandle" -- whatever the sender called it
local MAX_PHOTO = 20 * 1024 * 1024
local DECODE_SECONDS = 90
local MAX_WORDS, MAX_WORDS_BODY = 240, 1000 -- bytes
local MAX_KEY, MAX_KEY_BODY = 512, 1200 -- bytes; sealed, a key is sent as hex
local NONCE, TAG = 16, 32
local HEAD_SECONDS, IDLE_SECONDS, LINGER_SECONDS = 15, 60, 10

local REASONS = {
    type = "Not a book format the Kindle can open.",
    space = "There is not enough space on the Kindle.",
    empty = "The file is empty.",
    large = "The file is too large.",
    lost = "The connection was lost.",
    write = "The Kindle could not save the file.",
    update = "This is not a KandleOS update.",
    one = "The Kindle already has an update to work on.",
    photo = "This is not a JPEG or PNG picture.",
    pixels = "The picture has too many pixels.",
    picture = "The Kindle could not read this picture.",
    one_photo = "To send another photo, leave this screen on the Kindle and open it again.",
    key = "That does not look like a key.",
    key_damaged = "The key did not arrive whole. Scan the code on your Kindle again.",
    key_write = "The Kindle could not save the key.",
    one_key = "To send another key, leave this screen on the Kindle and open it again.",
}
server.REASONS = REASONS

function server.decode(s)
    return (s:gsub("%%(%x%x)", function(hex) return string.char(tonumber(hex, 16)) end))
end

-- The second byte's narrower range: no overlong forms, surrogates or values past U+10FFFF.
local SECOND = { [0xE0] = "[\160-\191]", [0xED] = "[\128-\159]", [0xF0] = "[\144-\191]", [0xF4] = "[\128-\143]" }
-- Characters that reorder the text around them, so that "fdp.epub" can show as a PDF.
local REORDER = { "^\216\156$", "^\226\128[\142\143\170-\174]$", "^\226\129[\166-\169]$" }

local function reorders(char)
    for _, pattern in ipairs(REORDER) do
        if char:find(pattern) then return true end
    end
end

--- Keeps whole, valid UTF-8 characters; any other byte becomes "_", and reordering characters go.
local function utf8_only(s)
    local out, i = {}, 1
    while i <= #s do
        local b = s:byte(i)
        local n = b < 0x80 and 1 or (b >= 0xC2 and b < 0xE0) and 2 or (b >= 0xE0 and b < 0xF0) and 3
            or (b >= 0xF0 and b < 0xF5) and 4 or 0
        local char = s:sub(i, i + n - 1)
        if n > 0 and #char == n and not char:sub(2):find("[^\128-\191]")
            and (not SECOND[b] or char:sub(2, 2):find(SECOND[b])) then
            if not reorders(char) then out[#out + 1] = char end
            i = i + n
        else
            out[#out + 1], i = "_", i + 1
        end
    end
    return table.concat(out)
end

--- At most `max` bytes, cut between characters.
local function cut(s, max)
    if #s <= max then return s end
    while max > 0 and (s:byte(max + 1) or 0) >= 0x80 and s:byte(max + 1) < 0xC0 do max = max - 1 end
    return s:sub(1, max)
end

local function split_extension(name)
    local lower = name:lower()
    local at = lower:find("%.fb2%.zip$") or lower:find("%.[^%.]*$")
    if not at then return name, "" end
    return name:sub(1, at - 1), name:sub(at)
end

--- A safe file name for what the sender called it, or nil if nothing is left or it is not a book.
function server.cleanName(raw)
    local name = raw:match("[^/\\]*$")
    name = utf8_only(name):gsub("[%z\1-\31\127]", ""):gsub('[<>:"|%?%*]', "_")
    name = name:gsub("^[%. ]+", ""):gsub("[%. ]+$", "")
    local stem, ext = split_extension(name)
    if #ext > 16 then return end
    stem = cut(stem, MAX_NAME - #ext):gsub("[%. ]+$", "")
    name = stem .. ext
    if stem == "" or not shelf.isBook(name) then return end
    return name
end

--- The name an update is saved under, or nil if what was sent is not one.
function server.updateName(raw)
    if raw:lower():match("[^/\\]*$"):match("%.kandle$") then return UPDATE_NAME end
end

--- What to call a picture on the screen. It is judged by its content, not by this.
function server.photoName(raw)
    local name = cut(utf8_only(raw:match("[^/\\]*$")):gsub("[%z\1-\31\127]", ""), MAX_NAME)
    return name ~= "" and name or "photo"
end

--- One line of the "if found" words.
function server.cleanWords(raw)
    local words = utf8_only(raw):gsub("[\r\n\t]+", " "):gsub("[%z\1-\31\127]", "")
    words = cut(words:match("^%s*(.-)%s*$"), MAX_WORDS)
    return (words:match("^(.-)%s*$"))
end

local ENTITIES = { ["&"] = "&amp;", ["<"] = "&lt;", [">"] = "&gt;", ['"'] = "&quot;", ["'"] = "&#39;" }

--- `name`, or "name (2).ext" and so on until `taken` says no.
function server.freeName(name, taken)
    local stem, ext = split_extension(name)
    local candidate, n = name, 1
    while taken(candidate) do
        n = n + 1
        candidate = ("%s (%d)%s"):format(stem, n, ext)
    end
    return candidate
end

--- The key that web/key.html sealed with the secret from the QR code's fragment, or nil if a byte of it
--- was changed. `hex` is nonce, ciphertext and tag: an HMAC-SHA256 keystream in counter mode, then an
--- HMAC of nonce and ciphertext, with a key of its own for each.
function server.unseal(secret, hex)
    local size = #hex / 2
    if size % 1 ~= 0 or size <= NONCE + TAG or size > NONCE + MAX_KEY + TAG or hex:find("%X") then return end
    local sha = require("ffi/sha2")
    local function hmac(key, message) return sha.hex2bin(sha.hmac(sha.sha256, key, message)) end
    local data = sha.hex2bin(hex)
    local nonce, sealed, tag = data:sub(1, NONCE), data:sub(NONCE + 1, -TAG - 1), data:sub(-TAG)
    local expected = hmac(hmac(secret, "kandle-key mac v1"), nonce .. sealed)
    -- Every byte is looked at, so that the time taken says nothing about the tag.
    local differs = 0
    for i = 1, TAG do differs = bit.bor(differs, bit.bxor(tag:byte(i), expected:byte(i))) end
    if differs ~= 0 then return end
    local enc = hmac(secret, "kandle-key enc v1")
    local out, stream = {}, nil
    for i = 1, #sealed do
        local at = (i - 1) % 32
        if at == 0 then
            local n = (i - 1) / 32
            stream = hmac(enc, nonce .. string.char(0, 0, math.floor(n / 256), n % 256))
        end
        out[i] = string.char(bit.bxor(sealed:byte(i), stream:byte(at + 1)))
    end
    return table.concat(out)
end

--- method, path, query, headers (names in lower case); nil if it is not HTTP.
function server.parseHead(head)
    local method, target = head:match("^(%u+) (/[^ \r\n]*) HTTP/1%.[01]\r\n")
    if not method then return end
    local path, query = target:match("^([^?]*)%??(.*)$")
    local headers = {}
    for name, value in head:gmatch("\r\n([^:\r\n]+):[ \t]*([^\r\n]*)") do
        name = name:lower()
        -- A repeated Host, Origin or length is nobody's browser.
        if headers[name] and (name == "host" or name == "origin" or name == "content-length") then return end
        headers[name] = value:match("^(.-)[ \t]*$")
    end
    return method, path, query, headers
end

--- Addressed to us by our own address, and not sent by a page from somewhere else.
function server.sameSite(headers, address)
    if headers.host ~= address then return false end
    return headers.origin == nil or headers.origin == "http://" .. address
end

local STATUS = {
    [200] = "OK", [303] = "See Other", [400] = "Bad Request", [403] = "Forbidden", [404] = "Not Found", [409] = "Conflict",
    [411] = "Length Required", [413] = "Payload Too Large", [415] = "Unsupported Media Type",
    [422] = "Unprocessable Content", [500] = "Internal Server Error", [507] = "Insufficient Storage",
}

local function response(code, body, type, extra)
    return table.concat({
        ("HTTP/1.1 %d %s"):format(code, STATUS[code]),
        "Content-Type: " .. (type or "text/plain") .. "; charset=utf-8",
        "Content-Length: " .. #(body or ""),
        "Connection: close",
        "Cache-Control: no-store",
        "X-Content-Type-Options: nosniff",
        "X-Frame-Options: DENY",
        -- Not "no-referrer": browsers then send "Origin: null" with our own form.
        "Referrer-Policy: same-origin",
        "Content-Security-Policy: default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; "
            .. "connect-src 'self'; form-action 'self'",
        extra,
    }, "\r\n") .. "\r\n\r\n" .. (body or "")
end

--- conf: listener, address, token, code, dir, page, reserve, accept, max, report(...), alive();
--- for accept = "photo" also photo (lock_style.photoSizes()) and words (the "if found" line);
--- for accept = "key" also secret (32 bytes), typed (a second token, where the code leads), check(key)
--- and save(key), as kandle/ai/store has them.
--- The key is saved here and only the news of it goes up the pipe.
--- Returns when alive() says no.
function server.run(conf)
    local socket = require("socket")
    local ffiutil = require("ffi/util")
    local lfs = require("libs/libkoreader-lfs")
    local reserve = conf.reserve or RESERVE
    local connections, count, uploads, wrong = {}, 0, 0, 0
    local peers, wrong_by = {}, {} -- open connections and wrong codes, by address
    local owed = {} -- bytes still to come, by connection
    local update, photo, keyed = conf.accept == "update", conf.accept == "photo", conf.accept == "key"
    local arrived, working = false, false
    local max_size = update and (conf.max or MAX_UPDATE) or photo and (conf.max or MAX_PHOTO) or MAX_SIZE
    local words = conf.words or ""
    local lock_style = photo and require("kandle/lock_style")
    local ffi = photo and require("ffi")

    local function path_of(name) return conf.dir .. "/" .. name end

    local function room(length, me)
        local _, _, free = ffiutil.df(conf.dir)
        if not free then return false end
        for other, bytes in pairs(owed) do
            if other ~= me then free = free - bytes end
        end
        return free - length >= reserve
    end

    local function page(view, note)
        -- The words are often contact details: only for whoever has given the code.
        local shown = view == "send" and words:gsub("[&<>\"']", ENTITIES) or ""
        return (conf.page:gsub("{{(%a+)}}", { view = view, note = note or "", words = shown }))
    end

    local function read(c, max)
        if not coroutine.yield("read") then return end
        local data, err, partial = c.client:receive(max)
        data = data or partial
        if data == "" and err ~= "timeout" then return end
        return data
    end

    local function send(c, data)
        local sent = 0
        c.deadline = socket.gettime() + IDLE_SECONDS
        while sent < #data do
            if not coroutine.yield("write") then return end
            local last, err, partial = c.client:send(data, sent + 1)
            if not last and err ~= "timeout" then return end
            sent = last or partial
        end
        return true
    end

    --- Answers, then swallows what is still on its way: closing on unread data would reset the
    --- connection and the browser would never see the reason. `brief`: one deadline for all of it, so that
    --- a stranger cannot hold a connection by sending a byte now and then.
    local function reply(c, data, rest, brief)
        if not send(c, data) then return end
        c.client:shutdown("send")
        c.deadline = socket.gettime() + LINGER_SECONDS
        while rest > 0 do
            local chunk = read(c, math.min(CHUNK, rest))
            if not chunk then return end
            rest = rest - #chunk
            if not brief then c.deadline = socket.gettime() + LINGER_SECONDS end
        end
    end

    --- nil, or status and reason for refusing a book of this name and size.
    local function refusal(name, length, me)
        if not name then return 415, update and REASONS.update or REASONS.type end
        if length == 0 then return 422, REASONS.empty end
        if length > max_size then return 413, REASONS.large end
        if not room(length, me) then return 507, REASONS.space end
    end

    local clean = update and server.updateName or photo and server.photoName or server.cleanName
    -- One update or photo: not two at once, and no second one after it.
    local function busy() return (update or photo) and (arrived or working or next(owed) ~= nil) end
    local busy_reason = photo and REASONS.one_photo or REASONS.one

    --- Has the picture at `part` decoded by a process of our own group (so that stopping the server
    --- stops it too), while the other connections go on. Returns nil, or why it failed.
    local function decode(c, part)
        local C = ffi.C
        local head = io.open(part, "rb")
        local magic = head and head:read(8) or ""
        if head then head:close() end
        if magic ~= "\137PNG\r\n\26\n" and magic:sub(1, 3) ~= "\255\216\255" then return REASONS.photo end
        local pid = C.fork()
        if pid == 0 then
            -- Nothing may leave this branch: a second server would go on in the fork.
            local ran, result = pcall(function()
                local fine, code = pcall(lock_style.decode, part, conf.dir, conf.photo)
                if not fine then print("KandleOS photo:", code) end
                return fine and code
            end)
            C._exit(ran and result or lock_style.UNREADABLE)
        end
        if pid < 0 then return REASONS.picture end
        local status = ffi.new("int[1]")
        local function kill()
            C.kill(pid, 9)
            C.waitpid(pid, status, 0)
        end
        c.kill = kill
        c.deadline = socket.gettime() + (tonumber(os.getenv("KANDLE_DECODE_SECONDS")) or DECODE_SECONDS) -- tests
        while C.waitpid(pid, status, 1) == 0 do -- 1: WNOHANG
            if not coroutine.yield("wait") then
                c.kill = nil
                kill()
                return REASONS.picture
            end
        end
        c.kill = nil
        local result = bit.band(status[0], 0x7f) == 0 and bit.rshift(status[0], 8) or lock_style.UNREADABLE
        if result == lock_style.TOO_MANY then return REASONS.pixels end
        if result ~= 0 then return REASONS.picture end
    end

    local function upload(c, raw, length, body)
        if busy() then return reply(c, response(409, busy_reason), length - #body) end
        local name = clean(raw)
        uploads = uploads + 1
        local id, shown = uploads, name or cut(utf8_only(raw):gsub("[%z\1-\31\127]", ""), MAX_NAME)
        local status, reason = refusal(name, length, c)
        if status then
            conf.report("item", id, "failed", 0, shown, reason)
            return reply(c, response(status, reason), length - #body)
        end
        local part = path_of((".kandle-upload-%s-%d.part"):format(conf.token:sub(1, 8), id))
        local file = io.open(part, "wb")
        local got, percent, told = 0, 0, 0
        local function fail(why)
            if file then file:close() end
            file, owed[c], c.abort = nil, nil, nil
            os.remove(part)
            conf.report("item", id, "failed", percent, name, why)
        end
        if not file then
            fail(REASONS.write)
            return reply(c, response(500, REASONS.write), length - #body)
        end
        c.abort = function() fail(REASONS.lost) end
        owed[c] = length
        conf.report("item", id, "receiving", 0, name, "")
        local chunk = body
        while true do
            chunk = chunk:sub(1, length - got)
            if #chunk > 0 then
                if not file:write(chunk) then
                    fail(REASONS.write)
                    return reply(c, response(500, REASONS.write), length - got - #chunk)
                end
                got = got + #chunk
                owed[c] = length - got
                c.deadline = socket.gettime() + IDLE_SECONDS
                local now = math.min(99, math.floor(got * 100 / length))
                if now > percent and socket.gettime() - told >= 0.5 then
                    percent, told = now, socket.gettime()
                    conf.report("item", id, "receiving", percent, name, "")
                end
            end
            if got == length then break end
            chunk = read(c, math.min(CHUNK, length - got))
            if not chunk then return fail(REASONS.lost) end
        end
        local saved = file:flush() and (photo or ffiutil.fsyncOpenedFile(file))
        saved = file:close() and saved
        file = nil
        if photo then
            if not saved then
                fail(REASONS.write)
                return reply(c, response(500, REASONS.write), 0)
            end
            owed[c], working = nil, true
            conf.report("item", id, "receiving", 99, name, "")
            c.abort = function()
                if c.kill then c.kill() end
                c.kill, working = nil, false
                fail(REASONS.lost)
            end
            local why = decode(c, part)
            working = false
            if why then
                fail(why)
                return reply(c, response(422, why), 0)
            end
            os.remove(part)
            c.abort, arrived = nil, true
            conf.report("item", id, "done", 100, name, "")
            return reply(c, response(200, name), 0)
        end
        -- The name is picked right before the rename, which would replace what is there.
        local final = update and name
            or server.freeName(name, function(n) return lfs.attributes(path_of(n), "mode") ~= nil end)
        if not (saved and os.rename(part, path_of(final))) then
            fail(REASONS.write)
            return reply(c, response(500, REASONS.write), 0)
        end
        owed[c], c.abort = nil, nil
        arrived = update
        conf.report("item", id, "done", 100, final, "")
        return reply(c, response(200, final), 0)
    end

    --- One key: "sealed=<hex>" under the QR code's token, "key=<as typed>" under the typed address's. The
    --- QR code's token is seen by whoever listens, so no unsealed key is taken under it.
    local function take_key(c, body, typed)
        if arrived then return reply(c, response(409, REASONS.one_key), 0) end
        local key
        if typed then
            key = body:match("^key=(.*)$")
        else
            local sealed = body:match("^sealed=(%x+)$")
            key = sealed and server.unseal(conf.secret, sealed)
            if not key then return reply(c, response(403, REASONS.key_damaged), 0) end
        end
        key = key and key:match("^%s*(.-)%s*$")
        -- What these raise is not printed: it could hold the key.
        local fine, right = pcall(conf.check, key or "")
        if not (fine and right) then return reply(c, response(422, REASONS.key), 0) end
        local ran, saved = pcall(conf.save, key)
        if not (ran and saved) then return reply(c, response(500, REASONS.key_write), 0) end
        arrived = true
        -- Answered first: the screen stops this process as soon as it hears.
        reply(c, response(200, "Saved"), 0)
        conf.report("saved")
    end

    local function handle(c)
        local head, body = "", nil
        c.deadline = socket.gettime() + HEAD_SECONDS
        while not body do
            local data = read(c, 4096)
            if not data then return end
            head = head .. data
            local at = head:find("\r\n\r\n", 1, true)
            if at then
                head, body = head:sub(1, at + 1), head:sub(at + 4)
            elseif #head > MAX_HEAD then
                return
            end
        end
        local method, path, query, headers = server.parseHead(head)
        if not method or #head > MAX_HEAD then return end
        local length = headers["content-length"]
        length = length and (length:match("^%d+$") and tonumber(length))
        local rest = math.max(0, (length or 0) - #body)
        local function refuse(status, text) return reply(c, response(status, text), math.min(rest, CHUNK * 4), true) end
        if not server.sameSite(headers, conf.address) then return refuse(403) end

        local home = "/" .. conf.token
        -- An update comes from the computer: no page for it, only words.
        local function view(name, note)
            if update then return response(note and 403 or 200, note or "KandleOS update. Send it from your computer.") end
            return response(note and 403 or 200, page(name, note), "text/html")
        end
        if method == "GET" and path == "/" then
            return reply(c, view("code"), 0)
        elseif method == "POST" and path == "/code" then
            if not length or length > 100 then return refuse(400) end
            while #body < length do
                local data = read(c, length - #body)
                if not data then return end
                body = body .. data
            end
            local mine = wrong_by[c.peer] or 0
            local open = mine < CODE_TRIES and wrong < CODE_TRIES_ALL
            if open and body:sub(1, length):match("^code=(%d+)$") == conf.code then
                return reply(c, response(303, nil, nil, "Location: /" .. (conf.typed or conf.token)), 0)
            end
            -- Tries that were not looked at do not count, or one address could use up everyone's.
            if open then
                mine, wrong = mine + 1, wrong + 1
                wrong_by[c.peer] = mine
                if wrong == CODE_TRIES_ALL then conf.report("locked") end
            end
            if mine >= CODE_TRIES or wrong >= CODE_TRIES_ALL then
                return reply(c, view("code", "Too many wrong codes. Close "
                    .. (update and "Software update" or photo and "Send a photo" or keyed and "Claude key"
                        or "Add books")
                    .. " on your Kindle and open it again for a new code."), 0)
            end
            return reply(c, view("code", "That is not the code on your Kindle."), 0)
        end

        local function under(prefix) return path == prefix or path:sub(1, #prefix + 1) == prefix .. "/" end
        local typed = conf.typed and under("/" .. conf.typed)
        if typed then home = "/" .. conf.typed end
        if not under(home) then return refuse(403) end
        conf.report("connected")
        if method == "GET" and (path == home or path == home .. "/") then
            -- Told by us, not by the address: a phone may lose the secret at its end, and then the key must
            -- not go out as it is.
            return reply(c, view(typed and "send typed" or "send"), 0)
        end
        if keyed then
            if method ~= "POST" or path ~= home .. "/key" then return refuse(404) end
            if not length or headers["transfer-encoding"] then return refuse(411) end
            if length > MAX_KEY_BODY then return refuse(413) end
            while #body < length do
                local data = read(c, length - #body)
                if not data then return end
                body = body .. data
            end
            return take_key(c, body:sub(1, length), typed)
        end
        if photo and method == "POST" and path == home .. "/words" then
            if not length or length > MAX_WORDS_BODY or headers["transfer-encoding"] then return refuse(400) end
            while #body < length do
                local data = read(c, length - #body)
                if not data then return end
                body = body .. data
            end
            words = server.cleanWords(body:sub(1, length))
            conf.report("words", words)
            return reply(c, response(200, words), 0)
        end
        local raw = server.decode(query:match("^name=([^&]*)") or "")
        if method == "POST" and path == home .. "/check" then
            -- Asked before the bytes are sent, so that nothing travels only to be refused.
            local size = tonumber(query:match("&size=(%d+)$") or "")
            if raw == "" or not size then return refuse(400) end
            if busy() then return reply(c, response(409, busy_reason), rest) end
            local name = clean(raw)
            local status, reason = refusal(name, size)
            if not status then return reply(c, response(200, name), rest) end
            uploads = uploads + 1
            conf.report("item", uploads, "failed", 0, name or cut(utf8_only(raw):gsub("[%z\1-\31\127]", ""), MAX_NAME), reason)
            return reply(c, response(status, reason), rest)
        elseif method == "POST" and path == home .. "/upload" then
            if not length or headers["transfer-encoding"] then return refuse(411) end
            if raw == "" then return refuse(400) end
            return upload(c, raw, length, body)
        end
        return refuse(404)
    end

    local function close(c)
        if c.abort then c.abort() end
        owed[c] = nil
        c.client:close()
        connections[c.client] = nil
        count = count - 1
        peers[c.peer] = peers[c.peer] > 1 and peers[c.peer] - 1 or nil
    end

    local function resume(c, ready)
        local ok, want = coroutine.resume(c.thread, ready)
        if not ok then print("KandleOS receive:", want) end
        if not ok or coroutine.status(c.thread) == "dead" then return close(c) end
        c.want = want
    end

    conf.listener:settimeout(0)
    while conf.alive() do
        local reading, writing, waiting = {}, {}, {}
        if count < MAX_CONNECTIONS then reading[1] = conf.listener end
        for client, c in pairs(connections) do
            if c.want == "wait" then
                waiting[#waiting + 1] = c
            else
                local set = c.want == "write" and writing or reading
                set[#set + 1] = client
            end
        end
        local readable, writable = socket.select(reading, writing, #waiting > 0 and 0.1 or 1)
        -- One waiting on a decoder looks again each turn.
        for _, c in ipairs(waiting) do resume(c, true) end
        if readable[conf.listener] then
            local client = conf.listener:accept()
            local peer = client and (client:getpeername() or "?")
            if client and (peers[peer] or 0) >= MAX_PER_PEER then
                client:close()
            elseif client then
                client:settimeout(0)
                local c = { client = client, peer = peer, thread = coroutine.create(handle) }
                connections[client], count = c, count + 1
                peers[peer] = (peers[peer] or 0) + 1
                resume(c, c) -- runs up to its first wait
            end
        end
        for _, list in ipairs({ readable, writable }) do
            for _, client in ipairs(list) do
                if connections[client] then resume(connections[client], true) end
            end
        end
        local now = socket.gettime()
        local late = {}
        for _, c in pairs(connections) do
            if now > c.deadline then late[#late + 1] = c end
        end
        -- Waking it with false makes its read or write fail, and it tidies up.
        for _, c in ipairs(late) do
            resume(c, false)
            -- One that now has a new deadline has an answer to send.
            if connections[c.client] and c.deadline <= now then close(c) end
        end
    end
end

return server
