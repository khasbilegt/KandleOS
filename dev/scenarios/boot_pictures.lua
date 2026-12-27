-- books: moby
-- Draws the start-up pictures (kandleos.koplugin/art/boot). Copy the three from .dev/shots/boot_pictures there.
return {
    run = function(h)
        local Blitbuffer = require("ffi/blitbuffer")
        local RenderImage = require("ui/renderimage")
        local UIManager = require("ui/uimanager")
        local Widget = require("ui/widget/widget")
        local Canvas = require("kandle/ui/canvas")
        local Text = require("kandle/ui/text")
        local units = require("kandle/units")
        local candle_svg = dofile(require("kandle/env").root .. "/art/candle.lua")

        -- The lockscreen's page (design Lock): the field at 24,24, centred words in the 154 units from 608.
        local function field(state)
            local w, h_ = units.u(552), units.u(576)
            local path = os.tmpname()
            local file = assert(io.open(path, "w"))
            file:write(candle_svg(1, state)); file:close()
            local image = assert(RenderImage:renderSVGImageFile(path, w, h_))
            os.remove(path)
            local art = Widget:new{ dimen = require("ui/geometry"):new{ x = 0, y = 0, w = w, h = h_ } }
            function art:getSize() return self.dimen end
            function art:paintTo(bb, x, y) bb:alphablitFrom(image, x, y, 0, 0, w, h_) end
            return art
        end
        local function words(o)
            o.width, o.align, o.lines = 504, "center", 1
            return Text:new(o)
        end
        for _, picture in ipairs({
            { "tap", "lit", "KandleOS", "Tap anywhere for Amazon\226\128\153s system", 600 },
            { "opening", "lit", "KandleOS", "Opening your library", 400 },
            { "amazon", "out", "Amazon\226\128\153s system", "Starting. This takes about two minutes.", 400 },
        }) do
            local name, state, title, line, weight = unpack(picture)
            local canvas = Canvas:new{}
            canvas:add(0, 0, require("kandle/ui/box"):new{ w = 600, h = 800, fill = Blitbuffer.COLOR_WHITE })
            canvas:add(24, 24, field(state))
            local y = 608 + (154 - 46 - 6 - 28) / 2
            canvas:add(48, y, words{ text = title, family = "serif", italic = true, size = 40, weight = 500, lh = 46 })
            canvas:add(48, y + 52, words{ text = line, size = 20, weight = weight, lh = 28 })
            UIManager:show(canvas)
            h.shot(name)
            UIManager:close(canvas)
        end
    end,
}
