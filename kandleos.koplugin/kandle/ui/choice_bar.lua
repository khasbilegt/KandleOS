--- One bar of 2 to 5 choices (Type panel, On | Off). The current one has a box inset 4 and bold text.
--- choice_bar{ id, cells = { { label, id, family, size, italic } }, on = index, w, h, on_pick = function(i) }
local Canvas = require("kandle/ui/canvas")
local Tap = require("kandle/ui/tap")
local Box = require("kandle/ui/box")
local Text = require("kandle/ui/text")
local theme = require("kandle/theme")

return function(o)
    local w, h = o.w, o.h or 56
    local bar = Canvas:new{ w = w, h = h }
    bar:add(0, 0, Box:new{ w = w, h = h, radius = theme.size.radius, border = theme.size.border, border_color = theme.color("ink") })
    local cw = (w - 3) / #o.cells
    for i, cell in ipairs(o.cells) do
        local x = 1.5 + (i - 1) * cw
        local selected, size = i == o.on, cell.size or 17
        local tap = Tap:new{
            id = cell.id or (o.id .. "_" .. i), label = cell.label, w = cw, h = h - 3,
            on_tap = o.on_pick and function() o.on_pick(i) end,
        }
        if selected then
            tap:add(4, 4, Box:new{ w = cw - 8, h = h - 11, radius = 4, border = 3, border_color = theme.color("ink") })
        end
        local lh = math.floor(size * 1.3 + 0.5)
        tap:add(4, (h - 3 - lh) / 2, Text:new{
            text = cell.label, family = cell.family, italic = cell.italic, size = size, lh = lh,
            weight = selected and 700 or 400, width = cw - 8, align = "center",
        })
        bar:add(x, 1.5, tap)
        if i > 1 then bar:add(x, 1.5, Box:new{ w = 1, h = h - 3, fill = theme.color("ink") }) end
    end
    return bar
end
