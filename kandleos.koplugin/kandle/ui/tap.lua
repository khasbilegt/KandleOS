--- The one tappable element. Every tap target has an id (used by the dev scenarios).
--- Tap:new{ id, label, w, h, on_tap, on_hold, disabled, child }  -- sizes in units; children go in via add.
local InputContainer = require("ui/widget/container/inputcontainer")
local GestureRange = require("ui/gesturerange")
local Geom = require("ui/geometry")
local Canvas = require("kandle/ui/canvas")
local log = require("kandle/log")
local units = require("kandle/units")

local Tap = InputContainer:extend{ id = nil, label = nil, w = 48, h = 48, on_tap = nil, on_hold = nil, disabled = false }

function Tap:init()
    assert(self.id, "every tappable needs an id")
    self.kandle_id, self.kandle_label = self.id, self.label
    self.dimen = Geom:new{ x = 0, y = 0, w = 0, h = 0 }
    self.canvas = Canvas:new{ w = self.w, h = self.h }
    self[1] = self.canvas
    if self.disabled then return end
    local range = function() return self.dimen end
    -- Private names: a parent re-sends its own gesture events to its children first.
    self.ges_events = {
        KandleTap = { GestureRange:new{ ges = "tap", range = range } },
        KandleHold = { GestureRange:new{ ges = "hold", range = range } },
    }
end

--- Places a widget inside, x, y units from the target's top left.
function Tap:add(x, y, widget)
    return self.canvas:add(x, y, widget)
end

function Tap:getSize()
    return Geom:new{ w = units.u(self.w), h = units.u(self.h) }
end

function Tap:paintTo(bb, x, y)
    local size = self:getSize()
    self.dimen = Geom:new{ x = x, y = y, w = size.w, h = size.h }
    self.canvas:paintTo(bb, x, y)
end

function Tap:run(callback, ges)
    if not callback or self.disabled then return end
    if ges and ges.pos and not self.dimen:contains(ges.pos) then return end
    local ok, err = log.try("tap " .. self.id, callback, ges)
    if not ok then
        local router = require("kandle/router")
        router.fail(router.current(), err)
    end
    return true
end

function Tap:onKandleTap(_, ges) return self:run(self.on_tap, ges) end
function Tap:onKandleHold(_, ges) return self:run(self.on_hold, ges) end

return Tap
