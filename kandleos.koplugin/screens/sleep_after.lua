--- Sleep after: KOReader's autosuspend timeout, as a choice of bordered keys. No "Never": with its
--- timeout off, the autosuspend plugin no longer holds off the Kindle's own sleep timer.
--- Also a small module for Settings: require("screens/sleep_after").current() and .label(seconds).
local UIManager = require("ui/uimanager")
local Geom = require("ui/geometry")
local Screen = require("kandle/ui/screen")
local Tap = require("kandle/ui/tap")
local Box = require("kandle/ui/box")
local Text = require("kandle/ui/text")
local Icon = require("kandle/ui/icon")
local screen_head = require("kandle/ui/screen_head")
local router = require("kandle/router")
local log = require("kandle/log")
local theme = require("kandle/theme")
local units = require("kandle/units")
local _ = require("kandle/gettext")

local CHOICES = { 5 * 60, 10 * 60, 30 * 60, 60 * 60 }
local TOP, H, STEP = 96, 60, 72

local M = {}
package.loaded["screens/sleep_after"] = M

--- The running plugin, looked up each time. Nil where the device cannot suspend or the plugin is off.
local function plugin()
    local reader = package.loaded["apps/reader/readerui"]
    local files = package.loaded["apps/filemanager/filemanager"]
    local ui = reader and reader.instance or files and files.instance
    local found = ui and ui.autosuspend
    if found and type(found.auto_suspend_timeout_seconds) == "number" then return found end
end

--- Seconds, zero or less when KOReader's timer is off; nil when there is nothing to set.
function M.current()
    local found = plugin()
    return found and found.auto_suspend_timeout_seconds
end

function M.label(seconds)
    if seconds <= 0 then return _("Kindle default") end
    if seconds == 5 * 60 then return _("5 minutes") end
    if seconds == 10 * 60 then return _("10 minutes") end
    if seconds == 15 * 60 then return _("15 minutes") end
    if seconds == 30 * 60 then return _("30 minutes") end
    if seconds == 60 * 60 then return _("1 hour") end
    return (_("%1 minutes"):gsub("%%1", math.floor(seconds / 60 + 0.5)))
end

--- Saves it and restarts the plugin's timers, as its own menu does.
local function set(seconds)
    local found = plugin()
    if not found then return end
    found.auto_suspend_timeout_seconds = seconds
    G_reader_settings:saveSetting("auto_suspend_timeout_seconds", seconds)
    found:_unschedule()
    found:_start()
    found:_unschedule_kindle()
    found:_start_kindle()
end

local SleepAfter = Screen:extend{}

function SleepAfter:build(canvas)
    self.status_rects = {}
    screen_head(canvas, _("Sleep after"), { back = _("Settings") })
    local current = M.current()
    -- A value set elsewhere (KOReader starts at 15 minutes) is listed, so the one in use is always marked.
    if not self.choices then
        self.choices = { unpack(CHOICES) }
        local listed = false
        for _i, seconds in ipairs(self.choices) do listed = listed or seconds == current end
        if not listed and current and current > 0 then
            self.choices[#self.choices + 1] = current
            table.sort(self.choices)
        end
    end
    local x, w = theme.size.margin, theme.size.content
    self.rows = {}
    for i, seconds in ipairs(self.choices) do
        local y, on = TOP + (i - 1) * STEP, seconds == current
        self.rows[seconds] = y
        local choice = Tap:new{ id = "sleep_" .. seconds, label = M.label(seconds), w = w, h = H,
                             on_tap = not on and function() self:pick(seconds) end or nil }
        choice:add(0, 0, Box:new{ w = w, h = H, radius = theme.size.radius, border = on and 4 or theme.size.border,
                               border_color = theme.color("ink"), fill = theme.color("paper") })
        choice:add(17, (H - 28) / 2, Text:new{ text = M.label(seconds), family = "serif", size = 21,
                                           weight = on and 700 or 400, lh = 28, width = w - 70 })
        if on then choice:add(w - 17 - 24, (H - 24) / 2, Icon:new{ name = "check", size = 24 }) end
        canvas:add(x, y, choice)
    end
end

--- Moves the mark, and updates only the two keys.
function SleepAfter:pick(seconds)
    local old = M.current()
    log.try("sleep after", set, seconds)
    local ok, err = self:compose()
    if not ok then return router.fail(self, err) end
    for _i, which in pairs({ old, seconds }) do
        local y = which and self.rows[which]
        if y then
            UIManager:setDirty(self, "ui", Geom:new{
                x = self.dimen.x, y = self.dimen.y + units.u(y), w = self.dimen.w, h = units.u(H) })
        end
    end
end

router.register("sleep_after", function() return SleepAfter:new{} end)
return M
