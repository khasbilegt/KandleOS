--- Fills in the direction read, with a knob and chapter ticks. Tap, swipe or drag along it to move;
--- a drag takes effect when the finger lifts.
--- scrubber{ id, w, h = 48, fraction, ticks = { 0.1, ... }, on_change = function(fraction), window }
--- window: the screen or sheet to repaint, default the current one.
local Tap = require("kandle/ui/tap")
local Widget = require("ui/widget/widget")
local GestureRange = require("ui/gesturerange")
local UIManager = require("ui/uimanager")
local Geom = require("ui/geometry")
local theme = require("kandle/theme")
local units = require("kandle/units")

local Track = Widget:extend{ w = 0, h = 48, fraction = 0, ticks = nil }

function Track:getSize() return Geom:new{ w = units.u(self.w), h = units.u(self.h) } end

function Track:paintTo(bb, x, y)
    local u = units.u
    local ink, paper = theme.color("ink"), theme.color("paper")
    local mid = y + u(self.h / 2)
    local span = self.w - 24
    local knob = 12 + span * self.fraction
    bb:paintRect(x, y, u(self.w), u(self.h), paper)
    bb:paintRect(x + u(12), mid - 1, u(span), u(1), ink)
    for _, t in ipairs(self.ticks or {}) do
        local tx = 12 + span * t
        if math.abs(tx - knob) >= 17 then bb:paintRect(x + u(tx - 0.75), mid - u(7), u(1.5), u(14), ink) end
    end
    bb:paintRect(x + u(12), mid - u(3), u(knob - 12), u(6), ink)
    local r = u(11)
    bb:paintCircle(x + u(knob), mid, r, paper)
    bb:paintCircle(x + u(knob), mid, r, ink, u(3))
end

local Scrubber = Tap:extend{ track = nil, on_change = nil, window = nil }

function Scrubber:init()
    if self.on_change then
        self.on_tap = function(ges) self:moveTo(ges.pos) end
    end
    Tap.init(self)
    if not self.on_change then return end
    local range = function() return self.dimen end
    self.ges_events.KandleScrubSwipe = { GestureRange:new{ ges = "swipe", range = range } }
    self.ges_events.KandleScrubPan = { GestureRange:new{ ges = "pan", range = range } }
    -- The finger may lift outside the strip.
    local anywhere = function()
        local Screen = require("device").screen
        return Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() }
    end
    self.ges_events.KandleScrubRelease = { GestureRange:new{ ges = "pan_release", range = anywhere } }
end

function Scrubber:moveTo(pos)
    local f = (pos.x - self.dimen.x - units.u(12)) / units.u(self.w - 24)
    f = math.max(0, math.min(1, f))
    self.track.fraction = f
    local window = self.window or require("kandle/router").current()
    if window then UIManager:setDirty(window, "ui", self.dimen) end
    self:run(function() self.on_change(f) end)
end

function Scrubber:onKandleScrubSwipe(_, ges)
    if ges.direction ~= "east" and ges.direction ~= "west" then return end
    self.dragging = false
    local to = ges.end_pos
        or Geom:new{ x = ges.pos.x + (ges.direction == "east" and 1 or -1) * ges.distance, y = ges.pos.y }
    self:moveTo(to)
    return true
end

function Scrubber:onKandleScrubPan()
    self.dragging = true
    return true
end

function Scrubber:onKandleScrubRelease(_, ges)
    if not self.dragging then return end
    self.dragging = false
    self:moveTo(ges.pos)
    return true
end

return function(o)
    local w, h = o.w, o.h or 48
    local track = Track:new{ w = w, h = h, fraction = o.fraction, ticks = o.ticks }
    local scrubber = Scrubber:new{ id = o.id, w = w, h = h, track = track, on_change = o.on_change, window = o.window }
    scrubber:add(0, 0, track)
    return scrubber
end
