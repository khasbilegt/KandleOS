-- books: empty
-- A widget that throws while painting leaves the stock screen too.
return {
    setup = function()
        package.preload["kandle/ui/tabs"] = function()
            local Widget = require("ui/widget/widget")
            local Geom = require("ui/geometry")
            local Broken = Widget:extend{}
            function Broken:getSize() return Geom:new{ w = 1, h = 1 } end
            function Broken:paintTo() error("thrown on purpose while painting") end
            return function(canvas) canvas:add(0, 0, Broken:new{}) end
        end
    end,

    run = function(h)
        local router = require("kandle/router")
        h.wait(1)
        h.log("stack", h.stack())
        h.assert(not router.current(), "a KandleOS screen is still open: " .. h.stack())
        h.shot("stock-after-paint-error")
    end,
}
