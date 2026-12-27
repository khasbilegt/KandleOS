--- An icon from icons/, painted in one colour. size in units.
local Widget = require("ui/widget/widget")
local Geom = require("ui/geometry")
local icons = require("kandle/icons")
local theme = require("kandle/theme")
local units = require("kandle/units")

local Icon = Widget:extend{ name = nil, size = 24, color = nil }

function Icon:getSize()
    local px = units.u(self.size)
    return Geom:new{ w = px, h = px }
end

function Icon:paintTo(bb, x, y)
    local mask, px = icons.mask(self.name, self.size)
    if mask then bb:colorblitFrom(mask, x, y, 0, 0, px, px, self.color or theme.color("ink")) end
end

return Icon
