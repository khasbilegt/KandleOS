--- Base of every full screen. Subclass and implement build(canvas); canvas is the 600-unit page.
---   local Home = Screen:extend{}
---   function Home:build(canvas) canvas:add(48, 96, ...) end
--- Optional: onPage(-1 or 1) for swipes right/left, onLeave() when closed.
--- self:rebuild() redraws after a change. Errors fall back to the stock screen.
local InputContainer = require("ui/widget/container/inputcontainer")
local GestureRange = require("ui/gesturerange")
local UIManager = require("ui/uimanager")
local Geom = require("ui/geometry")
local Screen_ = require("device").screen
local Canvas = require("kandle/ui/canvas")
local fields = require("kandle/ui/fields")
local status_bar = require("kandle/ui/status_bar")
local hooks = require("kandle/hooks")
local log = require("kandle/log")
local theme = require("kandle/theme")
local units = require("kandle/units")

local Screen = InputContainer:extend{ covers_fullscreen = true }

function Screen:init()
    units.init(Screen_:getWidth(), Screen_:getHeight())
    self.dimen = Geom:new{ x = 0, y = 0, w = Screen_:getWidth(), h = Screen_:getHeight() }
    self.ges_events = { KandleScreenSwipe = { GestureRange:new{ ges = "swipe", range = self.dimen } } }
    self.failed = not self:compose()
end

function Screen:compose()
    local canvas = Canvas:new{ w = self.dimen.w / units.scale(), h = self.dimen.h / units.scale() }
    local ok, err = log.try("build", self.build, self, canvas)
    if not ok then return false, err end
    self[1] = canvas
    return true
end

--- Height of the screen in units (800 on a Paperwhite 11).
function Screen:height() return self.dimen.h / units.scale() end

function Screen:build() end

function Screen:rebuild(mode)
    local ok, err = self:compose()
    if not ok then return require("kandle/router").fail(self, err) end
    UIManager:setDirty(self, mode or "ui")
end

function Screen:paintTo(bb, x, y)
    self.dimen.x, self.dimen.y = x, y
    bb:paintRect(x, y, self.dimen.w, self.dimen.h, theme.color("paper"))
    if self.failed or not self[1] then return end
    local ok, err = log.try("paint", self[1].paintTo, self[1], bb, x, y)
    if not ok then
        self.failed = true
        require("kandle/router").fail(self, err)
    end
end

function Screen:handleEvent(event)
    if self.kandle_status then status_bar.event(self, event.handler) end
    local verdict = fields.filter(self, event)
    if verdict ~= nil then return verdict end
    local ok, result = log.try("event " .. event.handler, InputContainer.handleEvent, self, event)
    if not ok then
        require("kandle/router").fail(self, result)
        return true
    end
    return result
end

function Screen:onKandleScreenSwipe(_, ges)
    local direction = ges.direction
    if direction == "south" then
        hooks.run("quick_panel", self, ges)
    elseif self.onPage and direction == "west" then
        self:onPage(1)
    elseif self.onPage and direction == "east" then
        self:onPage(-1)
    end
    return true
end

function Screen:onShowingReader()
    require("kandle/router").clear()
end

function Screen:onSetDimensions()
    self.dimen.w, self.dimen.h = Screen_:getWidth(), Screen_:getHeight()
    units.init(self.dimen.w, self.dimen.h)
    self:rebuild()
end
Screen.onScreenResize = Screen.onSetDimensions

function Screen:onCloseWidget()
    require("kandle/router").forget(self)
    fields.hide(self)
    if self.onLeave then log.try("leave", self.onLeave, self) end
end

return Screen
