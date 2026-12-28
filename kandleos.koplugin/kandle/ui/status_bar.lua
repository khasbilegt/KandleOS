--- The status bar (design TabHome): date, time, Wi-Fi and battery. Adds itself to a canvas.
---   status_bar(canvas, window)                      -- on a screen: a tap opens the quick panel
---   status_bar(canvas, window, { line = false, on_tap = fn, now = time, tz = path, no_date = true })
--- The bar reads the clock as it is painted, so it is never older than the page around it. Its window sends
--- its events through status_bar.event, which repaints the bar alone each minute and when Wi-Fi or the
--- charger comes or goes.
local Device = require("device")
local UIManager = require("ui/uimanager")
local Widget = require("ui/widget/widget")
local Geom = require("ui/geometry")
local Box = require("kandle/ui/box")
local Canvas = require("kandle/ui/canvas")
local Icon = require("kandle/ui/icon")
local Tap = require("kandle/ui/tap")
local Text = require("kandle/ui/text")
local rule = require("kandle/ui/rule")
local clock = require("kandle/clock")
local wifi = require("kandle/wifi")
local log = require("kandle/log")
local theme = require("kandle/theme")
local units = require("kandle/units")
local _ = require("kandle/gettext")

local HEIGHT, LH, LOW = 35, 24, 10

local bar = {}
local version = 0 -- counts the news: a bar drawn before the last is out of date

--- Which sign says how Wi-Fi is, or nil without Wi-Fi.
function bar.wifiSign(on)
    if not Device:hasWifiToggle() then return end
    if on == nil then on = wifi.on() end
    if not on then return "wifi_off" end
    return wifi.connected() and "wifi" or "wifi_none"
end

--- Percent and whether it charges, or nil when the Kindle does not say.
local function battery()
    if not Device:hasBattery() then return end
    local pd = Device:getPowerDevice()
    local percent = pd:getCapacity()
    if percent and percent > 0 then return math.min(100, percent), pd:isCharging() end
end

local Signs = Widget:extend{ now = nil, tz = nil, no_date = false }

function Signs:getSize() return Geom:new{ w = units.u(600), h = units.u(HEIGHT) } end

function Signs:compose()
    local m, y = theme.size.margin, (HEIGHT - LH) / 2
    local canvas = Canvas:new{ w = 600, h = HEIGHT }
    local t = clock.local_time(self.now or os.time(), self.tz)
    self.time, self.date = clock.time_words(t), clock.date_words(t)
    local time = Text:new{ text = self.time, weight = 700, lh = LH }
    local time_w = time.natural / units.scale()
    canvas:add(300 - time_w / 2, y, time)
    if not self.no_date then
        canvas:add(m, y, Text:new{ text = self.date, lh = LH, width = 300 - time_w / 2 - 12 - m })
    end
    local right = 600 - m
    local percent, charging = battery()
    self.battery, self.charging = percent and percent .. "%", charging
    if percent then
        right = right - 24
        canvas:add(right, (HEIGHT - 24) / 2 + 0.8, Icon:new{ name = charging and "charging" or "battery", size = 24 })
        if not charging then -- the level, inside the icon's 28 grid
            local k = 24 / 28
            canvas:add(right + 4.7 * k, (HEIGHT - 24) / 2 + 0.8 + 10.7 * k,
                       Box:new{ w = math.max(1, 16.6 * k * percent / 100), h = 6.6 * k, fill = theme.color("ink") })
        end
        local words = Text:new{ text = self.battery, weight = percent <= LOW and 700 or 400, lh = LH }
        right = right - 6 - words.natural / units.scale()
        canvas:add(right, y, words)
        right = right - 12
    end
    self.sign = bar.wifiSign()
    if self.sign then canvas:add(right - 22, (HEIGHT - 22) / 2 + 0.4, Icon:new{ name = self.sign, size = 22 }) end
    self[1] = canvas
end

function Signs:paintTo(bb, x, y)
    local at = version .. ":" .. math.floor(os.time() / 60)
    if self.at ~= at then
        self.at = at
        log.try("status bar", self.compose, self)
    end
    if self[1] then self[1]:paintTo(bb, x, y) end
end

--- Something the bar shows has changed. Every bar looks again when it is next painted.
function bar.forget() version = version + 1 end

--- Whether nothing but its own keyboard is over the window.
local function on_top(window)
    if not UIManager:isWidgetShown(window) then return false end
    local top = UIManager:getTopmostVisibleWidget()
    return top == window or (top and top.inputbox and top.inputbox.parent == window) or false
end

local function redraw(window)
    if not on_top(window) then return end
    UIManager:setDirty(window, "ui", Geom:new{ x = 0, y = 0, w = Device.screen:getWidth(), h = units.u(HEIGHT + 1) })
end

local function stop(window)
    if window.kandle_tick then UIManager:unschedule(window.kandle_tick) end
    window.kandle_tick = nil
end

local function start(window)
    stop(window)
    local function tick()
        redraw(window)
        UIManager:scheduleIn(61 - os.time() % 60, window.kandle_tick)
    end
    window.kandle_tick = tick
    UIManager:scheduleIn(61 - os.time() % 60, tick)
end

local NEWS = { onNetworkConnected = true, onNetworkDisconnected = true, onCharging = true, onNotCharging = true }

--- Called with every event a window with a bar gets. Nothing ticks while the Kindle sleeps.
function bar.event(window, name)
    if name == "onShow" or name == "onResume" then
        bar.forget()
        start(window)
    elseif name == "onSuspend" or name == "onCloseWidget" then
        stop(window)
    elseif NEWS[name] then
        bar.forget()
        redraw(window)
    end
end

return setmetatable(bar, { __call = function(_self, canvas, window, o)
    o = o or {}
    window.kandle_status = true
    -- Down to where the first row of keys begins: easy to hit, though the bar is thin.
    local tap = Tap:new{ id = "status_bar", label = _("Time and status"), w = 600, h = theme.size.touch,
        on_tap = o.on_tap or function() require("kandle/hooks").run("quick_panel", window) end }
    tap:add(0, 0, Signs:new{ now = o.now, tz = o.tz, no_date = o.no_date })
    if o.line ~= false then tap:add(0, HEIGHT, rule(600)) end
    canvas:add(0, 0, tap)
end })
