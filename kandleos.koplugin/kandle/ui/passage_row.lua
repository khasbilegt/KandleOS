--- A place in a book as a row: chapter and page over two lines of its text, a chevron, a hairline.
--- passage_row{ id, chapter, page, text, marks, italic, on_tap, on_hold }  -- 504 wide, 132 units high;
--- without text just the chapter and page, 66 high (the height is in .h).
local Tap = require("kandle/ui/tap")
local Text = require("kandle/ui/text")
local Box = require("kandle/ui/box")
local Icon = require("kandle/ui/icon")
local theme = require("kandle/theme")
local units = require("kandle/units")
local _ = require("kandle/gettext")

local W, H, SHORT, COLUMN = 504, 132, 66, 473

return function(o)
    local text = o.text and o.text ~= "" and o.text or nil
    local h = text and H or SHORT
    local tap = Tap:new{ id = o.id, label = o.chapter or text, w = W, h = h, on_tap = o.on_tap, on_hold = o.on_hold }
    local page_w = 0
    if o.page then
        local page = Text:new{ text = (_("Page %1"):gsub("%%1", function() return tostring(o.page) end)), size = 17, lh = 22 }
        page_w = page.natural / units.scale()
        -- Alone on its row, it starts where a chapter would.
        tap:add((o.chapter or text) and COLUMN - page_w or 0, 22, page)
    end
    if o.chapter then
        tap:add(0, 22, Text:new{ text = o.chapter, family = "serif", italic = true, size = 17, lh = 22,
            width = COLUMN - page_w - 16 })
    end
    if text then
        tap:add(0, 52, Text:new{ text = text, family = "serif", italic = o.italic, size = 19, lh = 28,
            width = COLUMN, lines = 2, marks = o.marks })
    end
    tap:add(W - 15, (h - 20) / 2, Icon:new{ name = "open", size = 20 })
    tap:add(0, h - 1, Box:new{ w = W, h = 1, fill = theme.color("ink") })
    return tap
end
