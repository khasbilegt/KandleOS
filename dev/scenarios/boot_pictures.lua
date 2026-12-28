-- books: nocover
-- Draws the start-up pictures (kandleos.koplugin/art/boot), the KandleOS tile for Amazon's library and the sample
-- books' covers. dev/tools/export_art.py --shots .dev/shots/boot_pictures puts them in their places.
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
            { "tap", "unlit", "KandleOS", "Tap anywhere for Amazon\226\128\153s system", 600 },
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

        --- A cover, w x w * 1.5 pixels, from a drawing `across` wide in the design, with lines of words in the middle:
        --- { text, baseline, size, weight, italic, white }.
        local function cover(name, drawing, w, across, lines)
            local tall, k = w * 1.5, w / across
            local bb = Blitbuffer.new(w, tall, Blitbuffer.TYPE_BB8)
            bb:fill(Blitbuffer.COLOR_WHITE)
            local image = assert(RenderImage:renderSVGImageFile("/dev-kandle/art/" .. drawing .. ".svg", w, tall))
            bb:alphablitFrom(image, 0, 0, 0, 0, w, tall)
            for _, line in ipairs(lines) do
                local text, baseline, size, weight, italic, white = unpack(line, 1, 6)
                local u = k / units.scale() -- the design's pixels as units of this screen
                local widget = Text:new{ text = text, family = "serif", italic = italic, weight = weight, size = size * u,
                    lh = size * 1.25 * u, width = across * u, align = "center", lines = 1,
                    color = white and Blitbuffer.COLOR_WHITE or Blitbuffer.COLOR_BLACK }
                widget:paintTo(bb, 0, math.floor((baseline - size * 0.875) * k))
            end
            bb:paintBorder(0, 0, w, tall, 4, Blitbuffer.COLOR_BLACK)
            bb:writePNG(h.out .. "/" .. name .. ".png")
        end
        -- As library_cover() in design/v1/screens.py, and COVERS in design/lib/kandle.py.
        cover("tile", "library_cover", 400, 600, { { "KandleOS", 806, 112, 500, true } })
        cover("dune", "dune", 600, 150, { { "Dune", 104, 26, 700 }, { "Frank Herbert", 215, 13, 400, true, true } })
        cover("three_body", "three_body", 600, 150, { { "The Three-Body", 171, 16, 700 }, { "Problem", 189, 16, 700 },
                                                      { "Liu Cixin", 215, 13, 400, true } })
        cover("guide", "guide", 600, 150, { { "The Hitchhiker\226\128\153s", 34, 14, 700, false, true },
            { "Guide to the", 50, 14, 700, false, true }, { "Galaxy", 66, 14, 700, false, true },
            { "Douglas Adams", 215, 13, 400, true, true } })
        cover("kubernetes", "kubernetes", 600, 150, { { "The Kubernetes", 34, 17, 700 }, { "Book", 53, 17, 700 },
                                                      { "Nigel Poulton", 215, 13, 400, true } })
        cover("hamming", "hamming", 600, 150, { { "The Art of Doing", 34, 14, 700, false, true },
            { "Science and", 50, 14, 700, false, true }, { "Engineering", 66, 14, 700, false, true },
            { "Richard W. Hamming", 215, 13, 400, true, true } })
    end,
}
