-- books: dune kubernetes mongol crime fieldnotes
-- portable: yes
-- Lockscreen: the picker and what a tap redraws, every style with and without words, under Night, with no
-- book, the fallbacks, and Send a photo's states with stand-ins for Wi-Fi (receive.lua sends a real one).
return {
    run = function(h)
        local Device = require("device")
        local UIManager = require("ui/uimanager")
        local lfs = require("libs/libkoreader-lfs")
        local hooks = require("kandle/hooks")
        local router = require("kandle/router")
        local library = require("kandle/library")
        local style = require("kandle/lock_style")
        local theme = require("kandle/theme")
        local snapshot = require("kandle/snapshot")
        local units = require("kandle/units")

        local function top() return UIManager._window_stack[#UIManager._window_stack].widget end
        local function words_of(widget, out)
            out = out or {}
            if type(rawget(widget, "text")) == "string" then out[#out + 1] = widget.text end
            for _, child in ipairs(widget) do words_of(child, out) end
            return out
        end
        local function ui() return h.reader() or require("apps/filemanager/filemanager").instance end
        -- Builds the lockscreen, shows it on paper as the screensaver widget does, returns its words.
        local function lock(name, shot)
            local started = h.time.now()
            local handled, widget = hooks.run("screensaver", { ui = ui() })
            h.log("build", name, h.time.to_ms(h.time.since(started)), "ms")
            h.assert(handled and widget, name .. ": not built")
            local text = table.concat(words_of(widget), "|")
            if shot ~= false then
                local page = require("kandle/ui/canvas"):new{}
                page:add(0, 0, require("kandle/ui/box"):new{ w = 600, h = 800, fill = theme.color("paper") })
                page:add(0, 0, widget)
                UIManager:show(page, "full")
                h.shot(name)
                UIManager:close(page, "full")
                h.wait(0.3)
            end
            return text
        end
        -- In a process of its own, as the receiver does: decode() limits its process's memory for good.
        local function decode(source, sizes)
            local ffiutil = require("ffi/util")
            local pid, fd = ffiutil.runInSubProcess(function(_, out)
                ffiutil.writeToFD(out, tostring(style.decode(source, style.photoDir(), sizes)), true)
            end, true)
            local said = ffiutil.readAllFromFD(fd)
            ffiutil.isSubProcessDone(pid, true)
            return said
        end
        local function has(text, part, name) h.assert(text:find(part, 1, true), name .. ": no '" .. part .. "' in " .. text) end
        local function lacks(text, part, name) h.assert(not text:find(part, 1, true), name .. ": '" .. part .. "' in " .. text) end

        router.tab("settings"); h.idle()
        h.assert(router.registered("lock_style") and router.registered("send_photo"), "routes")
        h.assert(style.current() == "candle" and style.label() == "Candle", "default")
        G_reader_settings:saveSetting("kandleos_lock_style", { "junk" })
        h.assert(style.current() == "candle", "a damaged style")
        G_reader_settings:delSetting("kandleos_lock_style")

        router.open("lock_style"); h.idle()
        h.shot("1-picker-no-book")

        -- What a tap redraws: the two tiles and the note, never the whole screen.
        local list = h.watchRefreshes()
        local function parts(name, wanted)
            h.idle()
            local seen = {}
            for _, r in ipairs(list) do
                h.assert(not r.whole, name .. ": the whole screen was refreshed")
                seen[#seen + 1] = ("%d,%d %dx%d"):format(r.region.x, r.region.y, r.region.w, r.region.h)
            end
            h.log("refresh", name, table.concat(seen, "; "))
            h.assert(#seen > 0 and #seen <= wanted, name .. ": " .. #seen .. " regions")
            for i = #list, 1, -1 do list[i] = nil end
        end
        for i = #list, 1, -1 do list[i] = nil end
        h.tap("lock_quote"); parts("style", 3)
        h.assert(style.current() == "quote" and style.label() == "Quote", "not chosen")
        h.shot("2-picker-quote")
        h.tap("lock_progress_2"); parts("switch", 1)
        h.assert(not style.shows("progress"), "progress still on")
        h.shot("3-picker-progress-off")
        h.tap("lock_progress_1"); parts("switch back", 1)
        h.assert(style.shows("progress"), "progress still off")
        h.tap("lock_candle"); h.idle()

        -- No book: each style still shows something.
        for _, s in ipairs(style.STYLES) do
            style.set(s.id)
            has(lock("no book " .. s.id, false), "KandleOS", s.id .. " without a book")
        end
        style.set("candle")

        style.setFound("If found, please write to reader@example.com")
        h.seed("dune", { percent = 0.4, ago = 60, data = { percent = 0.4, chapter = "CHAPTER 58. Shade.",
            passage = "For as this restless desert surrounds the sheltered cliff, so in every traveler there lies one hidden sietch." } })
        library.refresh(); library.ensureMetadata(library.books()); h.wait(1); h.idle(60)
        snapshot.latest = function() end

        -- "Show it": the real one, until a tap.
        h.tap("show_it"); h.idle()
        h.assert(top().name ~= "ScreenSaver" and top().lock, "no preview: " .. h.stack())
        h.shot("4-show-it")
        h.tap(618, 824); h.idle()
        h.assert(router.current().kandle_screen == "lock_style" and not top().lock, "preview stays: " .. h.stack())

        for _, s in ipairs(style.STYLES) do
            style.set(s.id)
            local text = lock("5-" .. s.id)
            has(text, "Dune", s.id); has(text, "60% left", s.id); has(text, "If found", s.id)
        end

        -- Quote: without highlights the passage; with them a new one each time.
        style.set("quote")
        has(lock("passage", false), "restless desert", "passage")
        local path = h.book("dune")
        local doc = require("docsettings"):open(path)
        doc:saveSetting("annotations", {
            { drawer = "lighten", text = "Call it Arrakis.", chapter = "CHAPTER 1. First Light.",
              page = "/body/DocFragment[2]/body/p[1]/text().0", pos0 = "/body/DocFragment[2]/body/p[1]/text().0", pos1 = "/body/DocFragment[2]/body/p[1]/text().0" },
            { page = "/body/DocFragment[2]/body/p[2]/text().0", text = "a plain bookmark" },
            { drawer = "underscore", text = ("The sand was wide and the night was very long indeed. "):rep(40),
              page = "/body/DocFragment[2]/body/p[3]/text().0", pos0 = "/body/DocFragment[2]/body/p[3]/text().0", pos1 = "/body/DocFragment[2]/body/p[3]/text().0" },
        })
        doc:flush()
        local first = lock("6-quote-one")
        local second = lock("6-quote-long")
        local third = lock("third", false)
        lacks(first, "bookmark", "a bookmark is no quote")
        h.assert(first ~= second and first == third, "no turn: " .. first .. " / " .. second)
        has(first .. second, "Arrakis", "highlight"); has(first .. second, "First Light", "chapter")
        has(first .. second, "\226\128\166\226\128\157", "a long one is cut and closed")

        -- A passage-less book of no highlights falls back to the candle.
        h.seed("kubernetes", { percent = 0.1, ago = 0, data = { percent = 0.1 } })
        library.refresh(); require("readhistory"):reload()
        has(lock("7-quote-nothing"), "Kubernetes", "nothing to quote")

        -- The switches.
        style.setShows("title", false)
        local text = lock("8-no-title", false)
        lacks(text, "Kubernetes", "title off"); has(text, "90% left", "title off")
        style.set("plain"); style.setShows("progress", false); style.setShows("found", false)
        h.assert(lock("8-nothing") == "", "everything off")
        style.set("cover")
        lock("8-cover-alone")
        style.setShows("title", true); style.setShows("progress", true); style.setShows("found", true)

        -- Photo: none yet gives the candle; with one, in the candle's place or, with no words, all over.
        style.set("photo")
        has(lock("9-photo-none"), "Kubernetes", "no photo")
        local Blitbuffer = require("ffi/blitbuffer")
        local sizes = style.photoSizes()
        style.photoDir()
        local source = h.out .. "/source.png"
        local bb = Blitbuffer.new(900, 1200, Blitbuffer.TYPE_BB8)
        for y = 0, 1199 do
            for x = 0, 899 do bb:setPixel(x, y, Blitbuffer.Color8(math.floor((x + y) * 255 / 2098))) end
        end
        bb:paintRect(100, 100, 250, 250, Blitbuffer.COLOR_BLACK)
        assert(bb:writePNG(source))
        h.assert(decode(source, sizes) == "0", "decode")
        h.assert(style.hasPhoto(), "no photo after decoding")
        has(lock("9-photo"), "Kubernetes", "photo with words")
        style.setShows("title", false); style.setShows("progress", false); style.setShows("found", false)
        h.assert(lock("9-photo-full") == "", "photo alone")
        style.setShows("title", true); style.setShows("progress", true); style.setShows("found", true)
        -- A damaged photo file: the candle.
        local file = io.open(style.photoFile("field"), "w"); file:write("junk"); file:close()
        has(lock("9-photo-damaged"), "Kubernetes", "damaged photo")
        h.assert(decode(source, sizes) == "0", "decode again")

        -- Long Mongolian words, no author, Night.
        local mongol = require("docsettings"):open(h.book("mongol"))
        mongol:saveSetting("annotations", { { drawer = "lighten", page = 1, chapter = "Нэгдүгээр бүлэг",
            text = "Монгол орны уудам тал нутагт өглөө эрт нар мандахад өвсний үзүүр дэх шүүдэр гялалзана." } })
        mongol:flush()
        local books = library.books
        local function only(title, author)
            library.books = function()
                return { { path = h.book("mongol"), title = title, author = author, percent = 0.75, opened = os.time() } }
            end
        end
        only("Өөрийгөө үүрд өөрчлөх тухай үлгэр домог ба түүний учир шалтгааны түүх", "Үндэсний өв соёлыг судлагч Өлзийбаярын Ганзориг")
        style.setFound(("Олсон бол надад буцааж өгнө үү, баярлалаа. "):rep(4))
        for _, id in ipairs({ "candle", "cover", "quote", "plain", "photo" }) do
            style.set(id)
            lock("10-long-" .. id)
        end
        theme.set("night")
        for _, s in ipairs(style.STYLES) do
            style.set(s.id)
            lock("11-night-" .. s.id)
        end
        style.set("candle")
        library.books = books
        router.tab("settings"); h.idle()
        router.open("lock_style"); h.idle()
        h.shot("11-night-picker")
        -- KOReader's own night mode on top: the screen inverts, we paint the inverse.
        G_reader_settings:makeTrue("night_mode")
        Device.screen:toggleNightMode()
        router.refresh("full"); h.idle()
        h.shot("11-night-picker-inverted")
        only("Монголын нууц товчоо", nil)
        style.set("quote"); lock("11-night-quote-inverted")
        library.books = books
        style.set("candle")
        G_reader_settings:delSetting("night_mode")
        Device.screen:toggleNightMode()
        theme.set("paper"); h.idle()
        style.setFound("If found, please write to reader@example.com")

        -- The open book: its highlights from memory, its own cover.
        library.open(h.book("fieldnotes")); h.wait(2); h.idle()
        style.set("cover")
        lock("12-open-cover-pdf")
        h.reader():onClose(); require("apps/filemanager/filemanager"):showFiles(h.books_dir); h.idle()
        library.open(h.book("dune")); h.wait(2); h.idle()
        -- The open book's cover is made once for two sleeps.
        local document, covers = h.reader().document, 0
        local get = document.getCoverPageImage
        document.getCoverPageImage = function(...) covers = covers + 1 return get(...) end
        style.set("cover")
        lock("12-cover-once"); lock("12-cover-again")
        h.assert(covers == 1, "the cover was made " .. covers .. " times in two sleeps")
        document.getCoverPageImage = get
        for _, id in ipairs({ "cover", "quote" }) do
            style.set(id)
            local drawn = lock("12-open-" .. id)
            if id == "quote" then
                h.assert(drawn:find("Arrakis", 1, true) or drawn:find("sand was wide", 1, true), "no highlight: " .. drawn)
            end
        end
        -- Nothing of ours can be drawn: still a screen.
        local Text = require("kandle/ui/text")
        local format = require("kandle/format")
        local progress = format.progress
        format.progress = function() error("made to fail") end
        style.set("candle")
        h.assert(lock("13-bare"):find("KandleOS"), "bare")
        format.progress = progress
        h.reader():onClose(); require("apps/filemanager/filemanager"):showFiles(h.books_dir); h.idle()

        -- Send a photo: Wi-Fi and the address are stand-ins, the server is real.
        local wifi, receive = require("kandle/update_wifi"), require("kandle/receive")
        local online, released, chosen, asleep = false, 0, 0, nil
        -- The emulator has no wifid, so no Wi-Fi screen: a stand-in under its name.
        router.register("wifi", function()
            chosen = chosen + 1
            return require("kandle/ui/screen"):extend{ build = function() end }:new{}
        end)
        wifi.take = function()
            return { connected = function() return online end,
                     release = function(_, now) released, asleep = released + 1, now end }
        end
        local start = receive.start
        receive.start = function(opts) opts.ip = online and "127.0.0.1" or nil return start(opts) end
        style.set("candle")
        router.tab("settings"); h.idle()
        router.open("lock_style"); h.idle()
        h.tap("send_photo"); h.idle()
        h.assert(router.current().kandle_screen == "send_photo", h.stack())
        h.shot("14-wifi")
        h.wait(22); h.idle()
        h.shot("15-offline")
        h.tap("choose_network"); h.idle()
        h.assert(chosen == 1 and router.current().kandle_screen == "wifi", h.stack())
        router.back(); h.idle()
        h.assert(router.current().kandle_screen == "send_photo", h.stack())
        online = true
        h.wait(2); h.idle()
        h.assert(router.current().server, "no server")
        h.shot("16-ready")
        router.current():changed{ items = { { name = "a.jpg", status = "receiving", percent = 40 } }, connected = true }
        h.shot("17-receiving")
        router.current():changed{ items = { { name = "a.jpg", status = "failed", reason = "This is not a JPEG or PNG picture." } }, connected = true }
        h.shot("18-failed")
        router.current():changed{ items = {}, connected = true, words = "x" }
        h.shot("19-words")
        router.current():changed{ items = { { name = "a.jpg", status = "done" } }, connected = true }
        h.idle()
        h.assert(style.current() == "photo", "not set")
        h.shot("20-added")
        h.tap("show_it"); h.idle()
        h.shot("21-added-shown")
        h.tap(618, 824); h.idle()
        local port = tonumber(router.current().server.address:match(":(%d+)$"))
        h.tap("back"); h.idle()
        h.assert(router.current().kandle_screen == "lock_style" and released == 1, h.stack())
        h.assert(not require("socket").connect("127.0.0.1", port), "port open after leaving")
        h.shot("22-picker-photo")

        -- Sleep stops the server; waking goes back.
        h.tap("send_photo"); h.wait(2); h.idle()
        port = tonumber(router.current().server.address:match(":(%d+)$"))
        h.suspend()
        h.assert(not require("socket").connect("127.0.0.1", port), "port open asleep")
        h.assert(asleep == true, "going to sleep, Wi-Fi was not let go at once")
        h.resume(); h.idle()
        h.assert(router.current().kandle_screen == "lock_style" and released == 2, h.stack())

        -- The photo's bitmap is made once and kept from one sleep to the next: its memory is outside what
        -- the garbage collector counts.
        local RenderImage = require("ui/renderimage")
        local Blitbuffer = require("ffi/blitbuffer")
        for _, which in ipairs({ "screen", "field" }) do
            local size = style.photoSizes()[which]
            local bb = Blitbuffer.new(size[1], size[2], Blitbuffer.TYPE_BB8)
            style.photoDir()
            assert(bb:writePNG(style.photoFile(which)))
            bb:free()
        end
        style.set("photo")
        local render, renders = RenderImage.renderImageFile, 0
        RenderImage.renderImageFile = function(...) renders = renders + 1 return render(...) end
        local function sleep_once()
            local handled, widget = require("kandle/hooks").run("screensaver", { ui = require("apps/filemanager/filemanager").instance })
            h.assert(handled and widget, "no lockscreen")
        end
        sleep_once(); sleep_once(); sleep_once()
        h.assert(renders == 1, "the photo was read " .. renders .. " times in three sleeps")
        RenderImage.renderImageFile = render
        h.assert(not Device.screen_saver_mode, "still asleep")
        receive.start = start
    end,
}
