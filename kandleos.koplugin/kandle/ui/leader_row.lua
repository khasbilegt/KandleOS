--- A row that opens: title, dotted leader, value, chevron.
--- leader_row{ id, title, value, sub, w = 504, h = 52, size = 21, on_tap }
local Tap = require("kandle/ui/tap")
local Text = require("kandle/ui/text")
local Box = require("kandle/ui/box")
local Icon = require("kandle/ui/icon")
local theme = require("kandle/theme")
local units = require("kandle/units")

local function line_of(size) return math.floor(size * 1.3 + 0.5) end

return function(o)
    local w, h, size = o.w or theme.size.content, o.h or 52, o.size or 21
    local tap = Tap:new{ id = o.id, label = o.title, w = w, h = h, on_tap = o.on_tap, on_hold = o.on_hold }
    local function width_of(widget) return widget:getSize().w / units.scale() end

    local value = o.value and Text:new{ text = o.value, size = 17, lh = line_of(17) }
    -- A value too long for the row is cut: the title keeps at least a third.
    if value and width_of(value) > w * 2 / 3 - 57 then
        value:free()
        value = Text:new{ text = o.value, size = 17, lh = line_of(17), width = w * 2 / 3 - 57 }
    end
    local value_w = value and width_of(value) or 0
    local right = 20 + 8 - 5 -- chevron, its margins
    local room = w - value_w - right - 24 - 20
    local sub = o.sub and o.sub ~= "" and Text:new{
        text = o.sub, family = "serif", italic = true, size = 17, lh = line_of(17), color = theme.color("soft"),
    }
    if sub and width_of(sub) + 10 > room / 2 then sub = nil end
    local title_room = room - (sub and width_of(sub) + 10 or 0)
    local title = Text:new{ text = o.title, family = "serif", size = size, lh = 28, width = title_room }
    local title_w = math.min(title_room, title.natural / units.scale())

    tap:add(0, (h - 28) / 2, title)
    local x = title_w
    if sub then
        tap:add(x + 10, (h - line_of(17)) / 2, sub)
        x = x + 10 + width_of(sub)
    end
    local value_x = w - right - value_w
    tap:add(x + 10, h / 2 + 4, Box:new{ w = value_x - x - 20, h = 2, dots = theme.color("mid") })
    if value then tap:add(value_x, (h - line_of(17)) / 2, value) end
    tap:add(w - 15, (h - 20) / 2, Icon:new{ name = "open", size = 20 })
    return tap
end
