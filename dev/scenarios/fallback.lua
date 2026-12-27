-- books: moby
-- A start screen that throws while it is built must leave the stock file manager.
return {
    setup = function()
        package.preload["kandle/ui/tabs"] = function()
            return function() error("thrown on purpose while building the start screen") end
        end
    end,
    run = function(h)
        local router = require("kandle/router")
        h.log("stack", h.stack())
        h.assert(not router.current(), "a KandleOS screen is open: " .. h.stack())
        h.assert(require("apps/filemanager/filemanager").instance, "no file manager")
        h.shot("stock-after-build-error")
    end,
}
