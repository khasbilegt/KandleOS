--- The handles at the two ends of selected text, and dragging them (designs SelectFirst, SelectEnd, SelectDone). A handle is
--- a bar as high as the line with a dot outside it. While one is dragged the words round it are shown large,
--- so that the finger does not hide them.
---
--- local handles = SelectHandles:new{ ends = , lines = , white = , refresh = fn(region), started = fn(), stopped = fn() }
--- ends: kandle/selection_ends. lines: the page's, kandle/ui/page_lines. white: the page is, in every theme, as
--- a PDF's. refresh repaints that part of the
--- screen, the page under it too. started and stopped: a drag begins and has ended.
--- Also corner(pos), where a finger that stays moves the text to the next or the previous page, and
--- move(where), which does it; without them the ends stay on the page. See kandle/selection_drag.
local UIManager = require("ui/uimanager")
local Geom = require("ui/geometry")
local Device = require("device")
local Blitbuffer = require("ffi/blitbuffer")
local time = require("ui/time")
local log = require("kandle/log")
local page_lines = require("kandle/ui/page_lines")
local theme = require("kandle/theme")
local units = require("kandle/units")
local u = units.u

local BAR, DOT, RIM = 3, 6, 2 -- units: the bar's width, the dot's radius, the white round it
local REACH = 24              -- a finger this near takes the handle
local PAUSE = 0.1             -- seconds between two redraws at least: the screen is slow
local STILL = 4               -- a finger that moves less than this does not drag; KOReader's own is 35
local STAY = 0.6              -- seconds in the corner before the text moves
local LARGE = 1.45            -- how much larger the words are shown

local Handles = {}
Handles.__index = Handles

function Handles:new(o)
    setmetatable(o, self)
    o.redraw = function() o:step() end
    o.stay = function() o:turn() end
    return o
end

--- { start =, stop = } of the ends that are on the screen.
function Handles:edges()
    return { start = self.ends.edge("start"), stop = self.ends.edge("stop") }
end

local function dot(side, edge)
    return edge.x + (side == "start" and -1 or 1) * u(BAR / 2), side == "start" and edge.y - u(3) or edge.y + edge.h + u(1)
end

--- All that a handle is drawn on.
local function region(edge)
    local r, over = u(DOT + RIM) + 1, u(DOT + RIM + 3) + 1
    return Geom:new{ x = math.floor(edge.x) - r - u(BAR), y = math.floor(edge.y) - over, w = 2 * (r + u(BAR)),
                     h = math.ceil(edge.h) + 2 * over }
end

--- The page's colours, not the theme's: the handles are drawn on the page.
function Handles:colors()
    if self.white then return Blitbuffer.COLOR_BLACK, Blitbuffer.COLOR_WHITE end
    return theme.color("ink"), theme.color("paper")
end

function Handles:regions()
    local out = {}
    for _side, edge in pairs(self:edges()) do out[#out + 1] = region(edge) end
    return out
end

--- The handle under a finger, the nearer of two; keep: what lies over them there, the bar.
function Handles:hit(pos, keep)
    if not pos or keep and keep:contains(pos) then return end
    local best, distance
    for side, edge in pairs(self:edges()) do
        local x, y = dot(side, edge)
        local top, bottom = math.min(y - u(REACH), edge.y), math.max(y + u(REACH), edge.y + edge.h)
        if math.abs(pos.x - x) <= u(REACH) and pos.y >= top and pos.y <= bottom then
            local away = (pos.x - x) ^ 2 + (pos.y - y) ^ 2
            if not best or away < distance then best, distance = side, away end
        end
    end
    return best
end

--- KOReader takes a finger for still until it has moved 5 mm: too far for one letter. While a handle is
--- held, and not longer.
function Handles:fine(on)
    local detector = Device.input and Device.input.gesture_detector
    if not detector then return end
    if on and not self.threshold then
        self.threshold = detector.PAN_THRESHOLD
        detector.PAN_THRESHOLD = Device.screen:scaleByDPI(STILL)
    elseif not on and self.threshold then
        detector.PAN_THRESHOLD, self.threshold = self.threshold, nil
    end
end

--- A finger comes down. True if on a handle.
function Handles:touch(pos, keep)
    -- The screen can lose a lift: the drag before this one ends first.
    self:release()
    local side = self:hit(pos, keep)
    if not side then return false end
    local edge = self.ends.edge(side)
    -- From the finger to the middle of the line, so that the end does not jump to the finger.
    self.held = { side = side, dx = edge.x - pos.x, dy = edge.y + edge.h / 2 - pos.y }
    self:fine(true)
    return true
end

--- The finger has moved. True if it holds a handle.
function Handles:drag(pos)
    if not self.held then return false end
    local corner = self.corner and self.corner(pos)
    -- The text moved under a finger that stays: it means nothing by that.
    if self.parked and corner then return true end
    self.finger, self.parked = pos, nil
    if not corner then
        self.out, self.staying = true, nil
        UIManager:unschedule(self.stay)
    elseif self.out and not self.staying then
        self.staying = corner
        UIManager:scheduleIn(STAY, self.stay)
    end
    if not self.dragging then
        self.dragging = true
        self.started()
        self:place()
        self.refresh(self.ground)
    end
    if not self.waiting then
        self.waiting = true
        UIManager:scheduleIn(PAUSE, self.redraw)
    end
    return true
end

--- The finger stayed in a corner: the text goes on under it, and the end stays with its letter.
function Handles:turn()
    local where = self.staying
    self.staying = nil
    if not where or not self.dragging then return end
    UIManager:unschedule(self.redraw)
    self.waiting, self.out = false, nil
    local ok, moved = log.try("move the text", self.move, where)
    if ok and not moved then return self:step() end -- the end of the book: the finger still moves the end
    self.parked, self.ground = true, nil
    self:place()
end

--- The point of the text the finger means: on a line, also when it is between two or below the last.
function Handles:point()
    local x, y = self.finger.x + self.held.dx, self.finger.y + self.held.dy
    return page_lines.nearest(self.lines, x, y)
end

function Handles:step()
    self.waiting = false
    if not self.held or not self.finger then return end
    local side = self.held.side
    local before = self.ends.edge(side)
    local x, y, inside = self:point()
    local ok, moved = log.try("move an end", self.ends.move, side, x, y, inside)
    if not ok or not moved then return end
    local after = self.ends.edge(side)
    if not after then return end
    local area = region(after)
    if before then area = area:combine(region(before)) end
    -- Whole lines: what is selected between the two places changes too.
    area.x, area.w = 0, Device.screen:getWidth()
    self.refresh(area)
    local old = self.ground
    self:place()
    self.refresh(self.ground)
    if old and self.ground and old.y ~= self.ground.y then self.refresh(old) end
end

--- The finger is lifted, or the drag ends otherwise. True if a handle was held.
function Handles:release(pos)
    self:fine(false)
    if not self.held then return false end
    local dragged = self.dragging
    if dragged then
        UIManager:unschedule(self.redraw)
        UIManager:unschedule(self.stay)
        self.finger = pos or self.finger
        if not self.parked then self:step() end
    end
    local ground = self.ground
    self.held, self.finger, self.dragging, self.waiting, self.ground = nil, nil, nil, nil, nil
    self.out, self.staying, self.parked = nil, nil, nil
    if dragged then
        self.refresh(ground)
        self.stopped()
    end
    return true
end

--- The sheet goes: nothing may run or stay changed after it.
function Handles:free()
    UIManager:unschedule(self.redraw)
    UIManager:unschedule(self.stay)
    self:fine(false)
    self.held, self.dragging = nil, nil
end

--- Where the large words are shown: above the selection, like the bar. They stay there until the end that is
--- dragged comes near, then go above its line, or well below the finger at the top of the page.
function Handles:place()
    local edge = self.ends.edge(self.held.side)
    if not edge then return end
    self.scale = math.max(LARGE, math.min(2.5, 46 / (edge.h / units.scale())))
    local room = math.ceil(edge.h * self.scale) + 2 * u(1.5) + u(12)
    local above, below = edge.y, edge.y + edge.h + 3 * edge.h
    local ground = self.ground
    if ground and (ground.y + ground.h <= above or ground.y >= below) then return end
    local first = self.ends.edge("start")
    local top = first and math.min(first.y, above) or above
    if top < room then top = above end
    local y0, y1
    if top >= room then
        y0, y1 = math.max(0, page_lines.clear_of(self.lines, top - room, -1)), top
    else
        y0 = page_lines.clear_of(self.lines, below, 1)
        y1 = page_lines.clear_of(self.lines, y0 + room, 1)
    end
    local w = u(504)
    self.ground = Geom:new{ x = math.floor((Device.screen:getWidth() - w) / 2), y = math.floor(y0), w = w,
                            h = math.ceil(y1 - y0) }
end

--- painted: the regions of the handles that are on the screen, also when the book is gone.

--- The page round the end that is dragged, taken from the screen before the handles are on it.
function Handles:paintLarge(bb)
    local edge, ground = self.ends.edge(self.held.side), self.ground
    if not edge or not ground then return end
    local ink, paper = self:colors()
    local line = u(theme.size.border)
    local h = math.ceil(edge.h * self.scale)
    local w = ground.w - 2 * line
    local from_w, from_h = math.floor(w / self.scale), math.floor(edge.h)
    local from_x, from_y = math.floor(edge.x - from_w / 2), math.floor(edge.y)
    local strip = Blitbuffer.new(from_w, from_h, bb:getType())
    strip:paintRect(0, 0, from_w, from_h, paper)
    local left, right = math.max(0, from_x), math.min(bb:getWidth(), from_x + from_w)
    local top, bottom = math.max(0, from_y), math.min(bb:getHeight(), from_y + from_h)
    if right > left and bottom > top then
        strip:blitFrom(bb, left - from_x, top - from_y, left, top, right - left, bottom - top)
    end
    local large = require("ui/renderimage"):scaleBlitBuffer(strip, w, h, true)
    bb:paintRect(ground.x, ground.y, ground.w, ground.h, paper)
    local y = math.floor(ground.y + (ground.h - h) / 2)
    bb:blitFrom(large, ground.x + line, y, 0, 0, w, h)
    large:free()
    bb:paintBorder(ground.x, y - line, ground.w, h + 2 * line, line, ink, u(theme.size.radius))
    bb:paintRect(math.floor(ground.x + ground.w / 2 - u(BAR) / 2), y + u(3), u(BAR), h - 2 * u(3), ink)
end

function Handles:paintTo(bb)
    local edges = self:edges()
    if self.dragging then log.try("large words", self.paintLarge, self, bb) end
    local ink, paper = self:colors()
    self.painted = {}
    for side, edge in pairs(edges) do
        self.painted[#self.painted + 1] = region(edge)
        local x, y = dot(side, edge)
        x, y = math.floor(x), math.floor(y)
        bb:paintCircle(x, y, u(DOT + RIM), paper)
        bb:paintRect(math.floor(side == "start" and edge.x - u(BAR) or edge.x), math.floor(edge.y), u(BAR),
                     math.ceil(edge.h), ink)
        bb:paintCircle(x, y, u(DOT), ink)
    end
end

return Handles
