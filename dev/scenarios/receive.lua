-- books: empty
-- Add books' server inside the real KOReader: a book arrives over HTTP on loopback while the UI loop
-- keeps running, and stop() leaves the port closed. dev/receive_test.py covers the server itself.
return {
    run = function(h)
        local socket = require("socket")
        local lfs = require("libs/libkoreader-lfs")
        local receive = require("kandle/receive")
        local changes, ticks = 0, 0
        local info, reason = receive.start{ dir = h.books_dir, ip = "127.0.0.1", on_change = function() changes = changes + 1 end }
        h.assert(info, reason)
        local token = info.url:match("/(%x+)$")
        local body = ("x"):rep(3 * 1024 * 1024)

        local function connect()
            local client = socket.connect("127.0.0.1", tonumber(info.address:match(":(%d+)$")))
            if client then client:settimeout(0) end
            return client
        end
        local client = h.assert(connect(), "cannot connect")
        local request = ("POST /%s/upload?name=sent.txt HTTP/1.1\r\nHost: %s\r\nContent-Length: %d\r\n\r\n")
            :format(token, info.address, #body) .. body
        -- Sent bit by bit between turns of the UI loop, as a phone would.
        local sent, answer = 0, ""
        while sent < #request do
            local last, err, partial = client:send(request, sent + 1, math.min(#request, sent + 256 * 1024))
            h.assert(last or err == "timeout", err)
            sent = last or partial
            ticks = ticks + 1
            h.wait(0.2)
        end
        for _ = 1, 30 do
            local data, _, partial = client:receive("*a")
            answer = answer .. (data or partial)
            if answer:find("sent.txt", 1, true) then break end
            h.wait(0.2)
        end
        client:close()
        h.assert(answer:match("^HTTP/1.1 200"), "answer: " .. answer)
        h.wait(1.5)
        local state = receive.state()
        h.assert(state.connected and state.items[1].status == "done" and state.items[1].name == "sent.txt", "state")
        h.assert(changes > 0, "on_change never called")
        h.assert(lfs.attributes(h.books_dir .. "/sent.txt", "size") == #body, "size")
        h.log("ui turns during the upload", ticks, "changes", changes)

        receive.stop()
        receive.stop()
        h.assert(not connect(), "port still open")
        h.assert(receive.start{ dir = h.books_dir, ip = "127.0.0.1" }, "second start")
        receive.stop()
        -- A lockscreen photo and the "if found" words (accept = "photo").
        local ffi = require("ffi")
        local Blitbuffer = require("ffi/blitbuffer")
        local style = require("kandle/lock_style")
        local function read(path) local f = io.open(path, "rb"); if not f then return end; local d = f:read("*a"); f:close(); return d end
        local function write(path, data) local f = assert(io.open(path, "wb")); f:write(data); f:close() end
        local function processes()
            local n = 0
            local mine = read("/proc/self/cmdline")
            for entry in lfs.dir("/proc") do
                if entry:match("^%d+$") then
                    local stat = read("/proc/" .. entry .. "/stat")
                    -- Ours that run, and ours not collected. A killed server's decoder is collected by process 1
                    -- (the Kindle's init); here that is Docker's "timeout", which does not bother.
                    local dead, parent = (stat or ""):match("%) (%a) (%d+) ")
                    if stat and (dead == "Z" and parent ~= "1" or dead ~= "Z" and read("/proc/" .. entry .. "/cmdline") == mine)
                    then n = n + 1 end
                end
            end
            return n
        end
        local function parts()
            local found = {}
            for entry in lfs.dir(style.photoDir()) do
                if entry:match("%.part$") then found[#found + 1] = entry end
            end
            return table.concat(found, " ")
        end

        -- The fixtures: a JPEG lying on its side (left half black, EXIF says turn right), a PNG, a huge one.
        local rgb = Blitbuffer.new(400, 200, Blitbuffer.TYPE_BBRGB24)
        rgb:fill(Blitbuffer.ColorRGB24(255, 255, 255))
        for y = 0, 199 do
            for x = 0, 199 do rgb:setPixel(x, y, Blitbuffer.ColorRGB24(0, 0, 0)) end
        end
        assert(require("ffi/jpeg").encodeToFile(h.out .. "/side.jpg", ffi.cast("unsigned char*", rgb.data), 400, 200, 3, 90, rgb.stride))
        local jpeg = read(h.out .. "/side.jpg")
        local exif = "Exif\0\0" .. "II*\0\8\0\0\0" .. "\1\0" .. "\18\1\3\0\1\0\0\0\6\0\0\0" .. "\0\0\0\0"
        local turned = jpeg:sub(1, 2) .. "\255\225" .. string.char(0, #exif + 2) .. exif .. jpeg:sub(3)
        local info = style.pictureInfo(turned)
        h.assert(info and info.kind == "jpeg" and info.w == 400 and info.h == 200 and info.orientation == 6, "exif")
        local big = Blitbuffer.new(4000, 3900, Blitbuffer.TYPE_BB8)
        big:fill(Blitbuffer.Color8(0x88))
        assert(big:writePNG(h.out .. "/big.png"))
        big:free()
        local png = read(h.out .. "/big.png")
        local huge = png:sub(1, 16) .. "\0\0\117\48\0\0\117\48" .. png:sub(25)

        os.remove(style.photoFile("screen")); os.remove(style.photoFile("field"))
        G_reader_settings:delSetting("kandleos_found")
        local idle = processes()
        local function open()
            info = h.assert(receive.start{ accept = "photo", ip = "127.0.0.1" }, "photo start")
            token = info.url:match("/(%x+)$")
        end
        -- One request, sent and read between turns of the UI loop: status, body.
        local function request(method, path, data, claim, wait)
            local c = assert(connect(), "cannot connect")
            local all = ("%s /%s%s HTTP/1.1\r\nHost: %s\r\n"):format(method, token, path, info.address)
                .. (data and ("Content-Length: %d\r\n"):format(claim or #data) or "") .. "\r\n" .. (data or "")
            local at, got = 0, ""
            for _ = 1, 600 do
                if at < #all then
                    local last, err, partial = c:send(all, at + 1)
                    at = last or partial or at
                    if err and err ~= "timeout" then at = #all end
                end
                if wait == false and at == #all then return c end
                local chunk, err, partial = c:receive("*a")
                got = got .. (chunk or partial or "")
                if chunk or err == "closed" then break end
                h.wait(0.05)
            end
            c:close()
            return tonumber(got:match("^HTTP/1.1 (%d+)")), got:match("\r\n\r\n(.*)$")
        end
        local function upload(name, data, claim) return request("POST", "/upload?name=" .. name, data, claim) end
        local function none(why)
            h.assert(not style.hasPhoto(), why .. ": a photo")
            h.assert(parts() == "", why .. ": left " .. parts())
        end

        open()
        local status, page = request("GET", "")
        h.assert(status == 200 and page:find('accept="image/jpeg,image/png"', 1, true), "page")
        status, page = upload("a.jpg", "this is no picture at all")
        h.assert(status == 422 and page:find("not a JPEG or PNG"), "wrong content: " .. tostring(status) .. " " .. tostring(page))
        none("wrong content")
        status, page = upload("a.png", png:sub(1, 200))
        h.assert(status == 422 and page:find("could not read"), "truncated: " .. tostring(status) .. " " .. tostring(page))
        none("truncated")
        status, page = upload("huge.png", huge)
        h.assert(status == 422 and page:find("too many pixels"), "huge: " .. tostring(status) .. " " .. tostring(page))
        none("huge")
        local over = 20 * 1024 * 1024 + 1
        h.assert(request("POST", "/check?name=a.jpg&size=" .. over) == 413, "asked first: 20 MB")
        h.assert(upload("a.jpg", "\255\216\255", over) == 413, "20 MB and a byte")
        h.assert(request("POST", "/check?name=a.jpg&size=" .. over - 1) == 200, "asked first: fine")
        none("too large")

        status, page = upload("IMG%201.jpeg", turned)
        h.assert(status == 200 and page == "IMG 1.jpeg", "upload: " .. tostring(status) .. " " .. tostring(page))
        h.wait(1.5)
        state = receive.state()
        h.assert(state.items[#state.items].status == "done", "not done")
        h.assert(style.hasPhoto() and parts() == "", "no photo, or leftovers: " .. parts())
        local sizes = style.photoSizes()
        for _, which in ipairs({ "screen", "field" }) do
            local bb = require("ui/renderimage"):renderImageFile(style.photoFile(which))
            local w, hh = bb:getWidth(), bb:getHeight()
            h.assert(w == sizes[which][1] and hh == sizes[which][2], which .. " size " .. w .. "x" .. hh)
            h.assert(bb:getPixel(w / 2, 10):getColor8().a < 30 and bb:getPixel(w / 2, hh - 10):getColor8().a > 220,
                     which .. ": not turned upright")
            for x = 0, w - 1, 7 do h.assert(bb:getPixel(x, hh / 2):getColor8().a % 17 == 0, which .. ": not 16 greys") end
            bb:free()
        end
        h.assert(upload("b.png", png) == 409, "a second photo")

        -- The words: kept as one plain line, shown again on the page as text.
        status, page = request("POST", "/words", 'Call <me> & "ask"\nfor  R. \226\128\174')
        h.assert(status == 200 and page == 'Call <me> & "ask" for  R.', "words: " .. tostring(page))
        h.wait(1.5)
        h.assert(receive.state().words == page and style.found() == page, "words not saved: " .. tostring(style.found()))
        status, page = request("GET", "")
        h.assert(page:find('value="Call &lt;me&gt; &amp; &quot;ask&quot; for  R."', 1, true), "words not escaped")
        h.assert(request("POST", "/words", ("x"):rep(2000)) == 400, "words too long")
        h.assert(request("POST", "/words", "") == 200, "empty words")
        h.wait(1.5)
        h.assert(style.found() == nil, "words not cleared")
        receive.stop()

        -- A failed one leaves the old photo.
        local old = read(style.photoFile("screen"))
        open()
        h.assert(upload("a.png", png:sub(1, 200)) == 422, "truncated again")
        h.assert(read(style.photoFile("screen")) == old, "the old photo is gone")

        -- Stopped while decoding: no process, no file of the new one.
        local c = request("POST", "/upload?name=big.png", png, nil, false)
        local decoding
        for _ = 1, 200 do
            h.wait(0.02)
            if parts():find("upload%-%x+%-%d") then
                if processes() >= idle + 2 then decoding = true break end
            end
        end
        h.assert(decoding, "never decoding: " .. processes() .. " " .. parts())
        receive.stop()
        c:close()
        h.wait(1)
        h.log("processes", idle, processes(), "parts", parts())
        h.assert(processes() == idle, "a process is left: " .. processes() .. " of " .. idle)
        h.assert(parts() == "", "left " .. parts())
        h.assert(read(style.photoFile("screen")) == old, "stopped: the old photo is gone")
        h.assert(not connect(), "port open after photo")

        -- The memory limit bites: with too little to add, the decoder gives up and the old photo stays.
        old = read(style.photoFile("screen"))
        local ffiutil = require("ffi/util")
        local function decode_with(source, allowance)
            local pid, fd = ffiutil.runInSubProcess(function(_, out)
                local ok, code = pcall(style.decode, source, style.photoDir(), sizes or style.photoSizes(), allowance)
                ffiutil.writeToFD(out, ok and tostring(code) or "error", true)
            end, true)
            local said = ffiutil.readAllFromFD(fd)
            ffiutil.isSubProcessDone(pid, true)
            return said
        end
        local said = decode_with(h.out .. "/big.png", 8 * 1024 * 1024)
        h.log("with 8 MB to add", said)
        h.assert(said ~= "0", "the limit did not bite: " .. said)
        h.assert(read(style.photoFile("screen")) == old, "out of memory: the old photo is gone")
        for entry in lfs.dir(style.photoDir()) do
            if entry:match("%.part$") then os.remove(style.photoDir() .. "/" .. entry) end
        end
        -- The largest colour PNG taken fits in what is allowed.
        local colour = Blitbuffer.new(4000, 3900, Blitbuffer.TYPE_BBRGB24)
        colour:fill(Blitbuffer.ColorRGB24(200, 100, 50))
        assert(colour:writePNG(h.out .. "/colour.png"))
        colour:free()
        said = decode_with(h.out .. "/colour.png")
        h.assert(said == "0", "15.6 megapixels in colour: " .. said)

        -- A decode that runs out of time: the phone is told why, the connection is not just dropped.
        local ffi = require("ffi")
        pcall(ffi.cdef, "int setenv(const char *, const char *, int); int unsetenv(const char *);")
        ffi.C.setenv("KANDLE_DECODE_SECONDS", "0.02", 1) -- well under what the decode takes on any host
        open()
        status, page = upload("big.png", png)
        h.assert(status == 422 and page:find("could not read"), "out of time: " .. tostring(status) .. " " .. tostring(page))
        receive.stop()
        ffi.C.unsetenv("KANDLE_DECODE_SECONDS")

        -- And a large one all the way, timed.
        open()
        local started = h.time.now()
        h.assert(upload("big.png", png) == 200, "large photo")
        h.log("15.6 megapixels decoded in", h.time.to_ms(h.time.since(started)), "ms")
        receive.stop()

        -- The key, sealed as web/key.html does it: opened and saved by the server's process, with the real
        -- store, and told to this one. dev/receive_test.py covers the construction and what is refused.
        local sha = require("ffi/sha2")
        local function hmac(k, m) return sha.hex2bin(sha.hmac(sha.sha256, k, m)) end
        local store = require("kandle/ai/store")
        store.removeKey()
        local api_key = "sk-fake-test-" .. ("Qz7"):rep(8)
        info = h.assert(receive.start{ accept = "key", ip = "127.0.0.1" }, "key start")
        local path, secret = info.url:match("/(%x+)#(%x+)$")
        token, secret = path, sha.hex2bin(secret)
        local nonce = ("n"):rep(16)
        local stream = hmac(hmac(secret, "kandle-key enc v1"), nonce .. "\0\0\0\0")
            .. hmac(hmac(secret, "kandle-key enc v1"), nonce .. "\0\0\0\1")
        local hidden = api_key:gsub("()(.)", function(i, c) return string.char(bit.bxor(c:byte(), stream:byte(i))) end)
        local tag = hmac(hmac(secret, "kandle-key mac v1"), nonce .. hidden)
        status, page = request("POST", "/key", "sealed=" .. sha.bin2hex(nonce .. hidden .. tag))
        h.assert(status == 200 and page == "Saved", "key: " .. tostring(status) .. " " .. tostring(page))
        h.wait(1.5)
        h.assert(receive.state().saved and store.key() == api_key, "key not saved")
        h.assert(lfs.attributes(store.path(), "permissions") == "rw-------", "the key file is open to others")
        receive.stop()
        store.removeKey()

        -- Nothing to find without a network.
        local none, why = receive.start{ dir = h.books_dir }
        h.assert(not none and why, "started without a network")
    end,
}
