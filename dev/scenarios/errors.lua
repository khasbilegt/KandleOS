-- books: dune kubernetes
-- A broken book returns to the start screen, the strike is cleared after a good start, a throwing tap falls back.
return {
    setup = function(h)
        local f = assert(io.open(h.books_dir .. "/broken.pdf", "w"))
        f:write("not a pdf")
        f:close()
        -- Read as soon as the plugin is loaded: a slow machine can pass the 5 s before the scenario runs.
        require("ui/uimanager"):nextTick(function()
            h.struck = require("libs/libkoreader-lfs").attributes(require("datastorage"):getSettingsDir() .. "/kandleos_strikes") ~= nil
        end)
    end,
    run = function(h)
        local router = require("kandle/router")
        local library = require("kandle/library")
        local strikes = require("datastorage"):getSettingsDir() .. "/kandleos_strikes"
        local lfs = require("libs/libkoreader-lfs")

        h.assert(h.struck, "no strike recorded at start")
        h.wait(6)
        h.assert(not lfs.attributes(strikes), "strike not cleared after a good start")

        library.open(h.book("broken"))
        h.wait(2)
        h.idle()
        h.log("after broken book", h.stack())
        h.assert(not h.reader(), "broken book opened")
        h.shot("1-broken-book")
        h.wait(3.5) -- the message is a strip that goes by itself
        h.idle()
        h.assert(router.current() and router.current().kandle_screen == router.START,
                 "not at the start screen: " .. h.stack())

        router.tab("library"); h.idle()
        router.read = function() error("thrown on purpose from a tap") end
        h.tap("book_1")
        h.wait(0.5)
        h.log("after throwing tap", h.stack())
        h.assert(not router.current(), "KandleOS screen still open: " .. h.stack())
        h.shot("2-after-tap-error")
    end,
}
