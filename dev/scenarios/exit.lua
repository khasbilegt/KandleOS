-- books: moby
-- "Exit" from the Library with a sheet open must empty the window stack.
return {
    run = function(h)
        local router = require("kandle/router")
        local S = require("kandle/ui/sheet"):extend{ dock = "bottom", edge = 500 }
        router.register("sheet", function() return S:new{} end)
        router.open("sheet")
        h.idle()
        h.quits(function() require("ui/uimanager"):broadcastEvent(require("ui/event"):new("Exit")) end)
    end,
}
