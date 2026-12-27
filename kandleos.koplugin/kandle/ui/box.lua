--- A filled and/or bordered rectangle, sizes in units. Colours are Blitbuffer colours.
--- Also dots = colour: a dotted leader along its middle.
local Widget = require("ui/widget/widget")
local Geom = require("ui/geometry")
local units = require("kandle/units")

local Box = Widget:extend{ w = 0, h = 0, fill = nil, border = nil, border_color = nil, radius = 0, dots = nil }

function Box:getSize()
    local w, h = units.u(self.w), units.u(self.h)
    if self.h > 0 and h == 0 then h = 1 end
    return Geom:new{ w = w, h = h }
end

function Box:paintTo(bb, x, y)
    local size = self:getSize()
    local w, h = size.w, size.h
    if w <= 0 or h <= 0 then return end
    if self.dots then
        local dot, step = units.u(1.9), units.u(3.9)
        for dx = 0, w - dot, step do bb:paintRect(x + dx, y, dot, dot, self.dots) end
        return
    end
    local r = units.u(self.radius)
    if self.border then
        local bw = units.u(self.border)
        if r > 0 and self.fill then
            bb:paintRoundedRect(x, y, w, h, self.border_color, r)
            bb:paintRoundedRect(x + bw, y + bw, w - 2 * bw, h - 2 * bw, self.fill, r - bw)
        else
            if self.fill then bb:paintRect(x, y, w, h, self.fill) end
            bb:paintBorder(x, y, w, h, bw, self.border_color, r)
        end
    elseif self.fill then
        if r > 0 then
            bb:paintRoundedRect(x, y, w, h, self.fill, r)
        else
            bb:paintRect(x, y, w, h, self.fill)
        end
    end
end

return Box
