-- books: dune
-- "Exit" from a book with a sheet open over it.
return {
    run = function(h)
        local router = require("kandle/router")
        local S = require("kandle/ui/sheet"):extend{ dock = "bottom", edge = 500 }
        router.register("sheet", function() return S:new{} end)
        require("kandle/library").open(h.book("dune"))
        h.wait(2)
        h.idle()
        h.assert(h.reader(), "no reader")
        router.open("sheet")
        h.idle()
        h.quits(function() require("ui/uimanager"):broadcastEvent(require("ui/event"):new("Exit")) end)
    end,
}
