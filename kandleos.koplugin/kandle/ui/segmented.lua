--- One bordered bar of actions in equal cells, icon over label.
--- segmented{ cells = { { id, icon, label, on, on_tap, on_hold } }, w = 504, h = 64, size = 15 }
--- on: the cell stands for something that is on. A box inset 4 and bold text, as in choice_bar.
local Canvas = require("kandle/ui/canvas")
local Tap = require("kandle/ui/tap")
local Box = require("kandle/ui/box")
local Text = require("kandle/ui/text")
local Icon = require("kandle/ui/icon")
local theme = require("kandle/theme")

return function(o)
    local w, h, size = o.w or theme.size.content, o.h or 64, o.size or 15
    local bar = Canvas:new{ w = w, h = h }
    bar:add(0, 0, Box:new{
        w = w, h = h, radius = theme.size.radius, border = theme.size.border,
        border_color = theme.color("ink"), fill = theme.color("paper"),
    })
    local cw = (w - 3) / #o.cells
    local top = (h - 3 - 24 - 4 - 18) / 2
    for i, cell in ipairs(o.cells) do
        local x = 1.5 + (i - 1) * cw
        local tap = Tap:new{ id = cell.id, label = cell.label, w = cw, h = h - 3, on_tap = cell.on_tap, on_hold = cell.on_hold }
        if cell.on then
            tap:add(4, 4, Box:new{ w = cw - 8, h = h - 11, radius = 4, border = 3, border_color = theme.color("ink") })
        end
        tap:add((cw - 24) / 2, top, Icon:new{ name = cell.icon, size = 24 })
        tap:add(8, top + 28, Text:new{ text = cell.label, size = size, weight = cell.on and 700 or 600, lh = 18,
                                       width = cw - 16, align = "center" })
        bar:add(x, 1.5, tap)
        if i > 1 then bar:add(x, 1.5, Box:new{ w = 1, h = h - 3, fill = theme.color("ink") }) end
    end
    return bar
end
