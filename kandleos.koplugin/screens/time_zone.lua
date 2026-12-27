--- Time zone: Amazon's choice where it gives one, then places over the whole world with their offsets,
--- in pages. The line under the head shows the time as it now is, to check the choice against.
local UIManager = require("ui/uimanager")
local Geom = require("ui/geometry")
local Screen = require("kandle/ui/screen")
local Tap = require("kandle/ui/tap")
local Text = require("kandle/ui/text")
local Icon = require("kandle/ui/icon")
local rule = require("kandle/ui/rule")
local pager = require("kandle/ui/pager")
local screen_head = require("kandle/ui/screen_head")
local router = require("kandle/router")
local log = require("kandle/log")
local theme = require("kandle/theme")
local units = require("kandle/units")
local clock = require("kandle/clock")
local _ = require("kandle/gettext")

local NOW, TOP, H, PER_PAGE, PAGER = 70, 108, 54, 11, 724

local function now_words()
    local t = os.date("*t")
    local days = { _("Sunday"), _("Monday"), _("Tuesday"), _("Wednesday"), _("Thursday"), _("Friday"), _("Saturday") }
    local months = { _("January"), _("February"), _("March"), _("April"), _("May"), _("June"), _("July"),
                     _("August"), _("September"), _("October"), _("November"), _("December") }
    local time = ("%02d:%02d"):format(t.hour, t.min)
    if G_reader_settings:isTrue("twelve_hour_clock") then
        time = ("%d:%02d %s"):format((t.hour - 1) % 12 + 1, t.min, t.hour < 12 and _("am") or _("pm"))
    end
    local words = _("It is %1, %2 %3 %4")
    local values = { time, days[t.wday], t.day, months[t.month] }
    return (words:gsub("%%(%d)", function(n) return tostring(values[tonumber(n)]) end))
end

local function entries()
    local list = {}
    local kindle = clock.kindle()
    if kindle then
        local minutes = kindle.offset
        -- a zone with summer time: what it is today
        if kindle.dst and clock.chosen() == "kindle" then minutes = clock.offset() end
        list[1] = { id = "kindle", name = _("From Amazon\226\128\153s system"), value = clock.words(minutes) }
    end
    for _i, z in ipairs(clock.zones) do
        local zone = clock.zone(z[1])
        list[#list + 1] = { id = zone.id, name = zone.name, value = clock.words(zone.std) }
    end
    return list
end

local Zones = Screen:extend{}

function Zones:build(canvas)
    self.status_rects = {}
    -- opened from the quick panel, Back goes to wherever that was, a book too
    screen_head(canvas, _("Time zone"), { back = self.params.from ~= "panel" and _("Settings") or nil })
    local x, w = theme.size.margin, theme.size.content
    canvas:add(x, NOW, Text:new{ text = now_words(), family = "serif", italic = true, size = 17, lh = 30,
                                 width = w, align = "center", color = theme.color("soft") })
    local list, chosen = entries(), clock.chosen()
    local pages = math.ceil(#list / PER_PAGE)
    if not self.page then -- the page with the choice
        self.page = 1
        -- With nothing chosen and no zone known, the page of UTC: the middle of the list.
        local at = chosen or (not clock.known() and "Etc/UTC")
        for i, entry in ipairs(list) do
            if entry.id == at then self.page = math.ceil(i / PER_PAGE) end
        end
    end
    self.page, self.pages = math.max(1, math.min(pages, self.page)), pages
    self.rows = {}
    for i = 1, PER_PAGE do
        local entry = list[(self.page - 1) * PER_PAGE + i]
        if not entry then break end
        local y, on = TOP + (i - 1) * H, entry.id == chosen
        self.rows[entry.id] = y
        local row = Tap:new{ id = "zone_" .. entry.id, label = entry.name, w = w, h = H,
                             on_tap = not on and function() self:pick(entry.id) end or nil }
        local value = Text:new{ text = entry.value, size = 17, weight = on and 700 or 400, lh = 22 }
        local value_w = value.natural / units.scale()
        row:add(0, (H - 28) / 2, Text:new{ text = entry.name, family = "serif", size = 19,
                                           weight = on and 700 or 400, lh = 28, width = w - value_w - 56 })
        row:add(w - 32 - value_w, (H - 22) / 2, value)
        if on then row:add(w - 24, (H - 24) / 2, Icon:new{ name = "check", size = 24 }) end
        row:add(0, H - 1, rule(w, 1, theme.color("faint")))
        canvas:add(x, y, row)
    end
    canvas:add(x, PAGER, pager{ page = self.page, pages = pages, on_page = function(n) self:turn(n) end })
    self:tick()
end

--- Builds again and refreshes the bands { y, h } alone.
function Zones:redraw(bands)
    local ok, err = self:compose()
    if not ok then return router.fail(self, err) end
    for _i, band in ipairs(bands) do
        UIManager:setDirty(self, "ui", Geom:new{
            x = self.dimen.x, y = self.dimen.y + units.u(band[1]), w = self.dimen.w, h = units.u(band[2]) })
    end
end

function Zones:turn(page)
    if page < 1 or page > self.pages or page == self.page then return end
    self.page = page
    self:redraw{ { TOP, PAGER + 48 - TOP } }
end

function Zones:onPage(step) self:turn(self.page + step) end

--- Applies it, and updates the time and the two marks.
function Zones:pick(id)
    local old = clock.chosen()
    log.try("time zone", clock.choose, id)
    local bands = { { NOW, 30 } }
    for _i, which in pairs({ old, id }) do
        local y = which and self.rows[which]
        if y then bands[#bands + 1] = { y, H } end
    end
    self:redraw(bands)
end

function Zones:stopClock()
    if self.ticking then UIManager:unschedule(self.ticking) end
    self.ticking = nil
end

--- Keeps the time line right while the screen is up.
function Zones:tick()
    self:stopClock()
    self.ticking = function()
        self.ticking = nil
        if router.current() == self then self:redraw{ { NOW, 30 } } else self:tick() end
    end
    UIManager:scheduleIn(61 - os.time() % 60, self.ticking)
end

function Zones:onSuspend() self:stopClock() end

function Zones:onResume()
    self:redraw{ { NOW, 30 } }
end

Zones.onLeave = Zones.stopClock

router.register("time_zone", function(params) return Zones:new{ params = params or {} } end)
