--- Design units: the canvas is 600 units wide. Screen:scaleBySize rounds up, so we do not use it.
local units = {}

local scale

function units.init(width, height)
    scale = math.min(width, height) / 600
end

local function current()
    if not scale then
        local Screen = require("device").screen
        units.init(Screen:getWidth(), Screen:getHeight())
    end
    return scale
end

--- Pixels for n units.
function units.u(n)
    return math.floor(n * current() + 0.5)
end

function units.scale() return current() end

return units
