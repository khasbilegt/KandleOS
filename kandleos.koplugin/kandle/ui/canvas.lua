--- Absolute placement in design units, like the design's boxes. Children paint in the order added.
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local Geom = require("ui/geometry")
local units = require("kandle/units")

local Canvas = WidgetContainer:extend{}

function Canvas:init()
    self.at = {}
    self.dimen = self.dimen or Geom:new{ x = 0, y = 0, w = units.u(self.w or 600), h = units.u(self.h or 800) }
end

--- Places `widget` at x, y units from the canvas origin and returns it.
function Canvas:add(x, y, widget)
    table.insert(self, widget)
    self.at[#self] = { units.u(x), units.u(y) }
    return widget
end

function Canvas:getSize() return self.dimen end

function Canvas:paintTo(bb, x, y)
    self.dimen.x, self.dimen.y = x, y
    for i, widget in ipairs(self) do
        widget:paintTo(bb, x + self.at[i][1], y + self.at[i][2])
    end
end

return Canvas
