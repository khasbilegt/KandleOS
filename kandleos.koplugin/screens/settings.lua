--- Settings (design Settings): a row for each thing that opens, and one for the ways to leave. Opened from the
--- quick panel; Back goes to where that was pulled down.
--- A row is shown only for what works; leaving is chosen and then asked on sheets (screens/power.lua).
local Screen = require("kandle/ui/screen")
local Text = require("kandle/ui/text")
local Box = require("kandle/ui/box")
local Canvas = require("kandle/ui/canvas")
local screen_head = require("kandle/ui/screen_head")
local rule = require("kandle/ui/rule")
local leader_row = require("kandle/ui/leader_row")
local router = require("kandle/router")
local theme = require("kandle/theme")
local units = require("kandle/units")
local util = require("util")
local root = require("kandle/env").root
local _ = require("kandle/gettext")

local ROW = 50
local VALUE_W = 260 -- units
local LEAVE = { "stock", "reboot", "off" } -- the first that works is the way out should the choice fail

--- The version of the running release with its build, nil for a development copy (as Software update says);
--- without the update module, the plugin's own.
local function version()
    local found, update = pcall(require, "kandle/update")
    if found then
        local ok, release = pcall(update.installed)
        if ok and release then
            if release.build ~= 0 then return ("%s (%d)"):format(release.version, release.build) end
            return nil, true
        end
    end
    local ok, meta = pcall(dofile, root .. "/_meta.lua")
    return ok and meta.version
end

--- That the last update did not start. update.last() tells it only once, so it is kept for this start.
local news
local function update_news()
    if news ~= nil then return news or nil end
    news = false
    local ok, err = pcall(function()
        local update = require("kandle/update")
        local told = update.last()
        -- One that worked needs no words: Software update has the version.
        if told ~= "returned" then return end
        local words = _("The update did not start. You have version %1.")
        local number = update.installed().version
        news = words:gsub("%%1", function() return number end)
    end)
    if not ok then require("kandle/log").warn("update news", err) end
    return news or nil
end

--- A leader row with nothing to open: no chevron, no tap.
local function fact_row(title, value)
    local w = theme.size.content
    local row = Canvas:new{ w = w, h = ROW }
    local fact = value and Text:new{ text = value, size = 17, lh = 22 }
    local fact_w = fact and fact.natural / units.scale() or 0
    local room = w - fact_w - 44
    local name = Text:new{ text = title, family = "serif", size = 21, lh = 28, width = room }
    local name_w = math.min(room, name.natural / units.scale())
    row:add(0, (ROW - 28) / 2, name)
    row:add(name_w + 10, ROW / 2 + 4, Box:new{ w = w - fact_w - name_w - 20, h = 2, dots = theme.color("mid") })
    if fact then row:add(w - fact_w, (ROW - 22) / 2, fact) end
    return row
end

--- A value another module says (a network's name can be long), cut to leave the row's title its room.
local function short(value)
    local chars, cut = util.splitToChars(value), false
    while #chars > 1 do
        local words = table.concat(chars) .. (cut and "\226\128\166" or "")
        local probe = Text:new{ text = words, size = 17 }
        local fits = probe.natural <= units.u(VALUE_W)
        probe:free()
        if fits then return words end
        table.remove(chars)
        cut = true
    end
    return value
end

local Settings = Screen:extend{}

function Settings:build(canvas)
    local m, w = theme.size.margin, theme.size.content
    self.status_rects = {}
    screen_head(canvas, _("Settings"), { back = self.from, on_back = function() router.back(self) end })

    local y = 84
    local function add(widget)
        canvas:add(m, y, widget)
        y = y + ROW
    end
    local function opens(id, title, value, name, params)
        add(leader_row{ id = id, title = title, value = value, h = ROW,
                        on_tap = function() router.open(name, params) end })
    end

    --- A row whose value another module says. Without the value, the row still opens.
    local function row_of(name, title, module)
        if not router.registered(name) then return end
        local ok, value = require("kandle/log").try(name .. " label", function() return require(module).label() end)
        opens(name, title, ok and value and short(value) or nil, name)
    end
    if router.registered("theme") then opens("theme", _("Theme"), _(theme.current().name), "theme") end
    row_of("wifi", _("Wi-Fi"), "kandle/wifi")
    if router.registered("add_books") then
        opens("add_books", _("Add books"), _("From your phone"), "add_books")
    end
    row_of("lock_style", _("Lockscreen"), "kandle/lock_style")
    if router.registered("ai") then
        local ok, value = require("kandle/log").try("ai label", function()
            if not require("kandle/ai/store").enabled() then return _("Off") end
            local ai = require("kandle/ai")
            return ai.ready() and ai.name() or _("No key")
        end)
        opens("ai", _("AI"), ok and value or nil, "ai")
    end
    local sleep = require("screens/sleep_after")
    local seconds = sleep.current()
    if seconds then opens("sleep_after", _("Sleep after"), sleep.label(seconds), "sleep_after") end
    row_of("time_zone", _("Time zone"), "kandle/clock")
    if require("kandle/system").supervised() then row_of("start_up", _("Start-up"), "kandle/startup") end
    local number, development = version()
    local installed = number and (_("Version %1"):gsub("%%1", function() return number end))
        or development and _("Development") or nil
    local found, newer = pcall(function() return require("kandle/releases").newer() end)
    if found and newer then installed = _("%1 is ready"):gsub("%%1", function() return newer.version end) end
    if router.registered("software_update") then
        opens("software_update", _("Software update"), installed, "software_update")
    elseif installed then
        add(fact_row(_("Software update"), installed))
    end
    local told = update_news()
    if told then
        local line = Text:new{ text = told, family = "serif", italic = true, size = 15, lh = 20, lines = 2,
                               width = w, color = theme.color("soft") }
        canvas:add(m, y - 4, line)
        y = y - 4 + line:lineCount() * line.lh
    end

    local os_ = require("kandle/system")
    local way_out
    for _i, action in ipairs(LEAVE) do
        way_out = way_out or os_.can(action) and action
    end
    if way_out then
        canvas:add(m, y + 8, rule(w))
        y = y + 16
        local app = require("kandle/startup").app()
        add(leader_row{ id = "leave", title = app and _("Close or turn off") or _("Restart or turn off"), h = ROW, on_tap = function()
            if not router.open("leave") then router.leave(way_out) end
        end })
    end
end

--- Back from a screen over this one: a value there may have changed.
function Settings:onUncover()
    self:rebuild()
end

function Settings:onResume()
    self:rebuild()
end

router.register("settings", function()
    local under = router.current()
    local names = { home = _("Home"), library = _("Library") }
    return Settings:new{ from = under and names[under.kandle_screen] or _("Back") }
end)
