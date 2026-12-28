-- books: dune fieldnotes kubernetes
-- portable: yes
-- Home -> book -> Home: the snapshot written on suspend and on close shows on Home.
return {
    setup = function(h)
        h.seed("dune", { percent = 0.40, ago = 60 })
        local FileManager = require("apps/filemanager/filemanager")
        local paint = FileManager.paintTo
        FileManager.paintTo = function(...)
            h.fm_paints = (h.fm_paints or 0) + 1
            return paint(...)
        end
    end,
    run = function(h)
        local router = require("kandle/router")
        local function home() router.tab("home"); h.idle() end
        h.log("file manager paints before Home", h.fm_paints or 0)
        h.assert(not h.fm_paints, "file manager was painted")
        home()
        h.shot("1-home")
        h.tap("continue")
        h.wait(2)
        h.idle()
        local reader = h.assert(h.reader(), "reader did not open: " .. h.stack())
        h.assert(not router.current(), "Home still open under the book: " .. h.stack())
        h.log("page", reader:getCurrentPage(), "of", reader.document:getPageCount(), "stack", h.stack())
        h.shot("2-book")

        -- Fifty pages on.
        local Event = require("ui/event")
        reader:handleEvent(Event:new("GotoViewRel", 50))
        h.idle()
        local page = reader:getCurrentPage()

        -- Suspend writes the snapshot before the lockscreen is drawn. The hook only returns a widget;
        -- resume alone must close it.
        require("kandle/hooks").set("screensaver", function()
            local canvas = require("kandle/ui/canvas"):new{}
            canvas:add(48, 370, require("kandle/ui/text"):new{ text = "Lockscreen override", family = "serif",
                italic = true, size = 30, lh = 48, width = 504, align = "center" })
            local snapshot = require("kandle/snapshot")
            local data, path = snapshot.latest()
            h.seen = data and snapshot.read(path).page
            return true, canvas
        end)
        h.log("device", require("device").model, "data", require("datastorage"):getDataDir())
        reader.doc_settings:delSetting("kandleos")
        h.suspend()
        local snap = h.assert(reader.doc_settings:readSetting("kandleos"), "no snapshot on suspend")
        h.log("chapter", tostring(snap.chapter), "| passage", tostring(snap.passage))
        h.assert(snap.passage and h.seen == page, "lockscreen saw a stale snapshot")
        h.shot("3-asleep")
        h.resume()
        h.idle()
        h.assert(not require("device").screen_saver_mode, "still in screensaver mode")
        h.log("after resume", h.stack())
        h.shot("3b-awake")

        reader:onHome()
        h.wait(2)
        h.idle()
        h.assert(router.current().kandle_screen == "home", "not back at Home: " .. h.stack())
        home()
        h.assert(not h.reader(), "reader still open")
        h.assert(router.current() and router.current().kandle_screen == "home", "not home: " .. h.stack())
        h.shot("4-home-again")
        h.log("stack", h.stack())

        h.tap("where_you_stopped")
        h.wait(2)
        h.idle()
        h.assert(h.reader(), "passage did not open the book")
        h.assert(h.reader():getCurrentPage() == page, "not at the position left")
        h.reader():onHome()
        h.wait(2)
        h.idle()
        home()

        -- A PDF gets a snapshot too.
        h.tap("next_1")
        h.wait(2)
        h.idle()
        h.assert(h.reader(), "second book did not open: " .. h.stack())
        h.log("opened", h.reader().document.file)
        h.reader():onHome()
        h.wait(2)
        h.idle()
        home()
        h.shot("5-home-after-second")
        local strikes = require("datastorage"):getSettingsDir() .. "/kandleos_strikes"
        h.assert(not require("libs/libkoreader-lfs").attributes(strikes), "strike left after a good session")
    end,
}
