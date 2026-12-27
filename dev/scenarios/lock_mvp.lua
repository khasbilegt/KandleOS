-- books: moby pride longtitle spiritual mongol nocover
-- portable: yes
-- The lockscreen: no book, the last read one from the Library, the open one in landscape, the candle's
-- ends, and the plain one when the candle cannot be drawn. pp_lock has the other styles.
return {
    run = function(h)
        local Device = require("device")
        local Screen = Device.screen
        local UIManager = require("ui/uimanager")
        local Event = require("ui/event")
        local hooks = require("kandle/hooks")
        local theme = require("kandle/theme")
        local library = require("kandle/library")

        local function top()
            local window = UIManager._window_stack[#UIManager._window_stack]
            return window and window.widget
        end
        -- Ours is a canvas of units; stock's is not.
        local function ours()
            local w = top()
            return w and w.name == "ScreenSaver" and w[1][1] and w[1][1].at ~= nil
        end
        local function sleep(name, wanted)
            local started = h.time.now()
            h.suspend()
            h.log(name, "asleep after", h.time.to_ms(h.time.since(started)), "ms (with 600 ms wait)")
            h.assert(ours() == (wanted ~= false), name .. ": wrong sleep screen: " .. h.stack())
            h.shot(name)
            h.resume(); h.idle()
            h.assert(not Device.screen_saver_mode, name .. ": still asleep")
        end
        local function timed(name)
            local screensaver = { ui = h.reader() or require("apps/filemanager/filemanager").instance }
            for _, pass in ipairs({ "first", "again" }) do
                collectgarbage()
                local started = h.time.now()
                local handled, widget = hooks.run("screensaver", screensaver)
                h.log("build", name, pass, h.time.to_ms(h.time.since(started)), "ms")
                h.assert(handled and widget, name .. ": not built")
                widget:free()
            end
        end

        require("kandle/router").tab("library"); h.idle()
        sleep("1-no-book")

        G_reader_settings:saveSetting("kandleos_found", "If found, please write to reader@example.com")
        h.seed("moby", { percent = 0.4, ago = 60 })
        library.refresh(); library.ensureMetadata(library.books()); h.wait(1); h.idle(60)
        timed("library")
        sleep("2-library")

        library.open(h.book("moby"))
        h.wait(2); h.idle()
        h.reader():handleEvent(Event:new("GotoPercent", 40)); h.idle()
        h.reader():handleEvent(Event:new("SetRotationMode", 1)); h.wait(2); h.idle()
        local width = Screen:getWidth()
        h.assert(width > Screen:getHeight(), "not landscape")
        timed("reader")
        sleep("3-reader-landscape")
        h.assert(Screen:getWidth() == width, "rotation not restored")
        h.reader():handleEvent(Event:new("SetRotationMode", 0)); h.wait(1); h.idle()
        h.reader():onClose(); require("apps/filemanager/filemanager"):showFiles(h.books_dir); h.idle()

        h.seed("longtitle", { percent = 0.92, ago = 0 })
        library.refresh(); require("readhistory"):reload()
        -- The book read in this run is still the latest: forget it to reach the history.
        local snapshot = require("kandle/snapshot")
        local latest = snapshot.latest
        snapshot.latest = function() end
        sleep("4-long-title")
        h.seed("pride", { percent = 1, status = "complete", ago = 0 })
        library.refresh()
        G_reader_settings:delSetting("kandleos_found")
        sleep("5-finished")
        -- Read to the last page without "Mark as finished": the same, not "1% left".
        h.seed("spiritual", { percent = 1, ago = -60 })
        library.refresh(); require("readhistory"):reload()
        local _, read_through = hooks.run("screensaver", { ui = require("apps/filemanager/filemanager").instance })
        local words = {}
        for _, w in ipairs(read_through) do words[#words + 1] = type(w.text) == "string" and w.text or nil end
        h.assert(table.concat(words, "|"):match("Finished"), "read to the end: " .. table.concat(words, "|"))
        read_through:free()
        sleep("5-read-through")
        snapshot.latest = latest

        -- The drawing's two states, by the words it uses; then Mongolian, an unread book, and Night.
        G_reader_settings:saveSetting("kandleos_found", "If found, please write to reader@example.com")
        local library_books = library.books
        -- Built for one made-up book and shown on the paper ground, as the screensaver widget does.
        local function only(book, name)
            library.books = function() return { book } end
            snapshot.latest = function() end
            local handled, widget = hooks.run("screensaver", { ui = require("apps/filemanager/filemanager").instance })
            library.books, snapshot.latest = library_books, latest
            h.assert(handled and widget, name .. ": not built")
            local page = require("kandle/ui/canvas"):new{}
            page:add(0, 0, require("kandle/ui/box"):new{ w = 600, h = 800, fill = theme.color("paper") })
            page:add(0, 0, widget)
            UIManager:show(page)
            h.shot(name)
            UIManager:close(page)
        end
        local function sample(title, author, percent)
            return { path = h.books_dir .. "/moby.epub", title = title, author = author, percent = percent, opened = os.time() }
        end
        local read = snapshot.read
        snapshot.read = function() end
        only(sample("Moby-Dick", "Herman Melville", 0.4), "7-as-drawn")
        only(sample("Moby-Dick", "Herman Melville", 0.97), "8-three-left")
        only(sample("Монголын нууц товчоо", nil, 0.75), "9-mongolian")
        only(sample("Өөрийгөө үүрд өөрчлөх тухай үлгэр домог ба түүний учир шалтгааны түүх", "Ү. Өлзийбаяр", nil),
             "10-long-mongolian-new")
        theme.set("night")
        only(sample("Moby-Dick", "Herman Melville", 0.4), "11-night")
        theme.set("paper")
        snapshot.read = read
        snapshot.latest = latest
        G_reader_settings:delSetting("kandleos_found")

        -- No candle: the plain lockscreen instead. The book read above needs another candle than the
        -- finished one just drawn.
        local RenderImage = require("ui/renderimage")
        local render = RenderImage.renderSVGImageFile
        RenderImage.renderSVGImageFile = function() end
        sleep("6-fallback")
        RenderImage.renderSVGImageFile = render

        local candle = dofile(require("kandle/env").root .. "/art/candle.lua")
        for _, left in ipairs({ 0, 0.1, 0.25, 0.6, 1 }) do
            local file = io.open(("%s/candle-%.2f.svg"):format(h.out, left), "w")
            file:write(candle(left)); file:close()
        end
    end,
}
