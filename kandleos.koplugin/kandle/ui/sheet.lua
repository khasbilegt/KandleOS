--- A sheet docked at the top and/or bottom. The page behind does not move. Tap outside closes it.
---   local S = Sheet:extend{ dock = "top", edge = 492 }   -- edge: y in units where the white ground ends
---   local Controls = Sheet:extend{ regions = { { dock = "top", edge = 80 },
---                                              { dock = "bottom", edge = 556, refresh = "ui" } } }
---   function S:build(canvas) ... end                     -- canvas is the whole screen, in units
--- Open with router.open(name). flash = true (sheet or region) when closing should clear ghosting.
--- A sheet that ends in a row of keys leaves Sheet.KEY_GAP units under it, to where its ground ends (the
--- edge of a top sheet, the screen's end for a bottom one).
local InputContainer = require("ui/widget/container/inputcontainer")
local GestureRange = require("ui/gesturerange")
local UIManager = require("ui/uimanager")
local Geom = require("ui/geometry")
local Screen_ = require("device").screen
local Canvas = require("kandle/ui/canvas")
local fields = require("kandle/ui/fields")
local log = require("kandle/log")
local theme = require("kandle/theme")
local units = require("kandle/units")

local Sheet = InputContainer:extend{ dock = "top", edge = 400, regions = nil, flash = false, modal = true, is_sheet = true,
                                     pull_down = false }

Sheet.KEY_GAP = 28 -- units, under the last row of keys (NoWifi drawing)

function Sheet:init()
    units.init(Screen_:getWidth(), Screen_:getHeight())
    self.screen_dimen = Geom:new{ x = 0, y = 0, w = Screen_:getWidth(), h = Screen_:getHeight() }
    local w, h = self.screen_dimen.w, self.screen_dimen.h
    self.areas = {}
    for _, region in ipairs(self.regions or { { dock = self.dock, edge = self.edge } }) do
        local y = units.u(region.edge)
        local area = region.dock == "top" and Geom:new{ x = 0, y = 0, w = w, h = y }
            or Geom:new{ x = 0, y = y, w = w, h = h - y }
        table.insert(self.areas, { dimen = area, dock = region.dock, edge = region.edge,
                                   refresh = region.refresh or "ui", flash = region.flash or self.flash })
        self.dimen = self.dimen and self.dimen:combine(area) or area:copy()
    end
    self.ges_events = {
        KandleSheetTap = { GestureRange:new{ ges = "tap", range = self.screen_dimen } },
        KandleSheetSwipe = { GestureRange:new{ ges = "swipe", range = self.screen_dimen } },
    }
    self.failed = not self:compose()
end

function Sheet:compose()
    local canvas = Canvas:new{ w = self.screen_dimen.w / units.scale(), h = self.screen_dimen.h / units.scale() }
    local ok = log.try("build sheet", self.build, self, canvas)
    if not ok then return false end
    self[1] = canvas
    return true
end

function Sheet:build() end

--- Redraws; region (index into regions) limits the refresh to that one.
function Sheet:rebuild(mode, region)
    if not self:compose() then return end
    for i, area in ipairs(self.areas) do
        if not region or region == i then UIManager:setDirty(self, mode or area.refresh, area.dimen) end
    end
end

function Sheet:paintTo(bb)
    for _, area in ipairs(self.areas) do
        local d = area.dimen
        bb:paintRect(d.x, d.y, d.w, d.h, theme.color("paper"))
        local rule_y = area.dock == "top" and units.u(area.edge - 4 - theme.size.sheet_edge) or d.y + units.u(3)
        bb:paintRect(0, rule_y, d.w, units.u(theme.size.sheet_edge), theme.color("ink"))
    end
    if not self.failed and self[1] then
        local ok, err = log.try("paint sheet", self[1].paintTo, self[1], bb, 0, 0)
        if not ok then
            self.failed = true
            require("kandle/router").fail(self, err)
        end
    end
end

function Sheet:handleEvent(event)
    local verdict = fields.filter(self, event)
    if verdict ~= nil then return verdict end
    local ok, result = log.try("event " .. event.handler, InputContainer.handleEvent, self, event)
    if not ok then
        require("kandle/router").fail(self, result)
        return true
    end
    return result
end

function Sheet:close()
    require("kandle/router").forget(self)
    if UIManager:isWidgetShown(self) then UIManager:close(self) end
end

function Sheet:onShow()
    for _, area in ipairs(self.areas) do UIManager:setDirty(self, area.refresh, area.dimen) end
end

function Sheet:onKandleSheetTap(_, ges)
    for _, area in ipairs(self.areas) do
        if area.dimen:contains(ges.pos) then return true end
    end
    -- With the keyboard up, a tap elsewhere only puts it away.
    if fields.open(self) then
        fields.hide(self)
    else
        self:close()
    end
    return true
end

--- A pull from the top opens the quick panel in the place of a sheet with pull_down: one that loses nothing by
--- closing. The others keep a swipe to themselves.
function Sheet:onKandleSheetSwipe(_, ges)
    local router = require("kandle/router")
    if self.pull_down and ges and ges.direction == "south" and ges.pos.y <= self.screen_dimen.h / 8
        and router.registered("quick_panel") then
        self:close()
        require("kandle/ui/reader_overlay").upright()
        router.open("quick_panel")
    end
    return true
end

function Sheet:onCloseWidget()
    require("kandle/router").forget(self)
    fields.hide(self)
    for _, area in ipairs(self.areas) do
        UIManager:setDirty(nil, area.flash and "flashui" or "ui", area.dimen)
    end
end

return Sheet
