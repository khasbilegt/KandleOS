--- The quick panel (design BarPanel): the status bar, light and warmth, and a row of buttons: Wi-Fi (a long press
--- opens its networks), Night, Sleep, Settings. A tap below it or on the bar, or a swipe up, closes it.
--- router.open("quick_panel"); a tap on the status bar or a swipe down from the top edge runs the quick_panel hook.
local Device = require("device")
local Geom = require("ui/geometry")
local UIManager = require("ui/uimanager")
local ffiutil = require("ffi/util")
local Sheet = require("kandle/ui/sheet")
local Text = require("kandle/ui/text")
local key = require("kandle/ui/key")
local Tap = require("kandle/ui/tap")
local Icon = require("kandle/ui/icon")
local segmented = require("kandle/ui/segmented")
local status_bar = require("kandle/ui/status_bar")
local scrubber = require("kandle/ui/scrubber")
local hooks = require("kandle/hooks")
local clock = require("kandle/clock")
local wifi = require("kandle/wifi")
local router = require("kandle/router")
local theme = require("kandle/theme")
local units = require("kandle/units")
local _ = require("kandle/gettext")

--- The minus and plus beside a slider.
local function step_key(o)
    return key{ id = o.id, label = o.label, icon_only = true, lead = o.icon, w = 56, disabled = o.disabled, on_tap = o.on_tap }
end

local function power()
    if Device:hasFrontlight() then return Device:getPowerDevice() end
end

local LEVELS_Y, LEVEL_H, ROW_H = 54, 92, 68 -- units

--- Where the row of buttons stands: under the sliders there are.
local function row_y()
    if not Device:hasFrontlight() then return LEVELS_Y end
    return LEVELS_Y + (Device:hasNaturalLight() and 2 or 1) * LEVEL_H + 16
end

local Panel = Sheet:extend{ dock = "top", flash = true }

function Panel:build(canvas)
    self:buildClock(canvas)
    local pd = power()
    if pd then
        self:level(canvas, "light", _("Light"), LEVELS_Y, pd:frontlightIntensity(), pd.fl_min, pd.fl_max)
        if Device:hasNaturalLight() then
            self:level(canvas, "warmth", _("Warmth"), LEVELS_Y + LEVEL_H, pd:toNativeWarmth(pd:frontlightWarmth()),
                       pd.fl_warmth_min, pd.fl_warmth_max)
        end
    end
    local cells = {}
    if Device:hasWifiToggle() then
        cells[#cells + 1] = { id = "quick_wifi", icon = status_bar.wifiSign(self.wifi_on), label = self:networkWords(),
                              on_tap = function() self:toggleWifi() end,
                              on_hold = router.registered("wifi") and function() self:networks() end or nil }
    end
    cells[#cells + 1] = { id = "quick_night", icon = "night", label = _("Night"), on = theme.current().id == "night",
                          on_tap = theme.toggleNight }
    if Device:canSuspend() then
        cells[#cells + 1] = { id = "quick_sleep", icon = "sleep", label = _("Sleep"), on_tap = function() self:sleep() end }
    end
    if router.registered("settings") then
        cells[#cells + 1] = { id = "quick_settings", icon = "settings", label = _("Settings"),
                              on_tap = function() self:settings() end }
    end
    canvas:add(theme.size.margin, row_y(), segmented{ cells = cells, h = ROW_H })
end

--- The status bar of the screens, in the same place and without its line. A tap closes the panel.
function Panel:buildClock(canvas)
    local ask = not clock.known(self.tz) and router.registered("time_zone")
    if ask then -- in the date's place, and first in line for the tap
        local words = Text:new{ text = _("Set the time zone"), weight = 600, lh = 24 }
        local words_w = words.natural / units.scale()
        local tap = Tap:new{ id = "quick_time_zone", label = _("Set the time zone"), w = words_w + 28, h = theme.size.touch,
                             on_tap = function() self:close(); router.open("time_zone", { from = "panel" }) end }
        tap:add(0, 5.5, words)
        tap:add(words_w + 4, 8, Icon:new{ name = "open", size = 20 })
        canvas:add(theme.size.margin, 0, tap)
    end
    status_bar(canvas, self, { line = false, now = self.now, tz = self.tz, no_date = ask,
                               on_tap = function() self:close() end })
end

--- Label, "14 of 24", and a slider between a minus and a plus key.
function Panel:level(canvas, id, label, y, value, min, max)
    local function set(v) self:setLevel(id, math.max(min, math.min(max, v)), y) end
    canvas:add(48, y, Text:new{ text = label, size = 17, weight = 600, lh = 22, width = 320 })
    local of = Text:new{ text = ffiutil.template(_("%1 of %2"), value, max), size = 17, lh = 22 }
    canvas:add(552 - of.natural / units.scale(), y, of)
    canvas:add(48, y + 28, step_key{ id = id .. "_down", label = _("Less"), icon = "minus", disabled = value <= min,
                                     on_tap = function() set(value - 1) end })
    canvas:add(120, y + 28, scrubber{ id = id, w = 360, fraction = math.max(0, math.min(1, (value - min) / (max - min))),
                                      window = self,
                                      on_change = function(f) set(math.floor(min + f * (max - min) + 0.5)) end })
    canvas:add(496, y + 28, step_key{ id = id .. "_up", label = _("More"), icon = "add", disabled = value >= max,
                                    on_tap = function() set(value + 1) end })
end

--- Redraws, refreshing only the rows from y, h units high.
function Panel:update(y, h)
    if not self:compose() then return end
    UIManager:setDirty(self, "ui", Geom:new{ x = 0, y = units.u(y), w = self.screen_dimen.w, h = units.u(h) })
end

function Panel:setLevel(id, value, y)
    local pd = power()
    if id == "warmth" then
        pd:setWarmth(pd:fromNativeWarmth(value))
    else
        -- as KOReader's own light dialog does it: the lowest step is off, and resume remembers the choice
        if value <= pd.fl_min then
            if pd:isFrontlightOn() then pd:turnOffFrontlight() end
        else
            pd:setIntensity(value)
        end
        pd:updateResumeFrontlightState()
    end
    self:update(y, 76)
end

--- The network in use, as far as it is known; "Wi-Fi off" as soon as off was asked for.
function Panel:networkWords()
    if not self.wifi_on then return _("Wi-Fi off") end
    local name = wifi.name()
    if name then return name end
    return wifi.connected() and _("Wi-Fi on") or _("Not connected")
end

--- The row of buttons and the bar above, which says the same of Wi-Fi.
function Panel:updateWifi()
    status_bar.forget()
    self:update(0, 40)
    self:update(row_y(), ROW_H)
end

function Panel:toggleWifi()
    local on = not self.wifi_on
    -- The interface takes a few seconds to go or come, so show what was asked for.
    self.wifi_on, self.switched = on, true
    wifi.chose()
    wifi.power(on, function(ok)
        if not ok then self.wifi_on = wifi.on() end
        if not UIManager:isWidgetShown(self) then return end
        self:updateWifi()
        if ok and on then self:awaitNetwork() end
    end)
    self:updateWifi()
end

local LOOK, LOOKS = 2, 20 -- seconds between two looks, and how many

--- Turned on, the Kindle joins a network it knows by itself some seconds later, and nothing tells of it.
function Panel:awaitNetwork()
    if self.kandle_look then UIManager:unschedule(self.kandle_look) end
    local left = LOOKS
    self.kandle_look = function()
        if not self.wifi_on or not UIManager:isWidgetShown(self) then return end
        if wifi.connected() then
            local function show()
                if UIManager:isWidgetShown(self) then self:updateWifi() end
            end
            show()
            local before = wifi.name()
            return wifi.refresh(function() if wifi.name() ~= before then show() end end)
        end
        left = left - 1
        if left > 0 then UIManager:scheduleIn(LOOK, self.kandle_look) end
    end
    UIManager:scheduleIn(LOOK, self.kandle_look)
end

--- The Wi-Fi screen (screens/wifi.lua), over a book too.
function Panel:networks()
    self:close()
    router.open("wifi")
end

function Panel:sleep()
    self:close()
    UIManager:suspend()
end

function Panel:settings()
    self:close()
    local current = router.current()
    if not (current and current.kandle_screen == "settings") then router.open("settings") end
end

function Panel:onKandleSheetSwipe(_, ges)
    if ges and ges.direction == "north" then self:close() end
    return true
end

--- Settings under it says how Wi-Fi is.
function Panel:onCloseWidget()
    Sheet.onCloseWidget(self)
    if not self.switched then return end
    UIManager:nextTick(function()
        local current = router.current()
        if current and current.kandle_screen == "settings" then current:rebuild() end
    end)
end

--- The bar keeps the time and hears of Wi-Fi and the charger; the row's Wi-Fi follows.
function Panel:handleEvent(event)
    status_bar.event(self, event.handler)
    if event.handler == "onNetworkConnected" or event.handler == "onNetworkDisconnected" then
        self:update(row_y(), ROW_H)
    end
    return Sheet.handleEvent(self, event)
end

--- The thick line stands Sheet.KEY_GAP under the row; the white ground ends 4 units under it. Over a book it
--- ends between two lines of the page, so that no line is cut in half.
local function panel_edge()
    local y = row_y() + ROW_H + Sheet.KEY_GAP + theme.size.sheet_edge + 4
    local reader = require("apps/reader/readerui").instance
    if reader then
        local screen = Device.screen
        units.init(screen:getWidth(), screen:getHeight())
        y = require("kandle/ui/reader_overlay").edges(reader, y)
    end
    return y
end

router.register("quick_panel", function(params)
    local on = Device:hasWifiToggle() and wifi.on() or false
    local panel = Panel:new{ edge = panel_edge(), wifi_on = on, now = params.now, tz = params.tz }
    if not panel.failed and on and wifi.connected() then
        local before = wifi.name()
        wifi.refresh(function()
            if UIManager:isWidgetShown(panel) and wifi.name() ~= before then panel:update(row_y(), ROW_H) end
        end)
    end
    return panel
end)

-- Settings has no tab: the panel is the way in, and closes over it when it is open already.
local PLACES = { home = true, library = true, settings = true }

-- Only a swipe that starts in the top eighth opens; in a book, kandle/patches/reader_quick.lua decides.
hooks.set("quick_panel", function(screen, ges)
    if not PLACES[screen.kandle_screen] then return false end
    if ges and ges.pos and ges.pos.y > screen.dimen.h / 8 then return false end
    return router.open("quick_panel") ~= nil
end)
