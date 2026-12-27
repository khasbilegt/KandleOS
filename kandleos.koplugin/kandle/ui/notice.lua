--- The quiet strip at the bottom of the screen: a hairline and one short line (two at most).
--- notice.strip(text, lines) is the widget, notice.tidy(text) the short plain wording,
--- notice.show(text) a strip of our own that goes after 3 s or by a tap, which still reaches the page.
local Widget = require("ui/widget/widget")
local Geom = require("ui/geometry")
local log = require("kandle/log")
local Text = require("kandle/ui/text")
local theme = require("kandle/theme")
local units = require("kandle/units")

local notice = { seconds = 3 }

--- Full screen width. Sets its own dimen when painted: that is what gets refreshed.
local Strip = Widget:extend{ label = nil, under = false, kandle_strip = true }

function Strip:init()
    local Screen = require("device").screen
    units.init(Screen:getWidth(), Screen:getHeight())
    self.margin = units.u(theme.size.margin)
    self.line = Text:new{
        text = self.label, size = 17, lh = 24, lines = self.lines or 2,
        width = (Screen:getWidth() - 2 * self.margin) / units.scale(),
    }
    self.height = units.u(1) + 2 * units.u(16) + self.line:getSize().h
    self.width = Screen:getWidth()
    -- Over a page the white ground reaches up to a gap between two lines, so that none is cut in half.
    self.extra = 0
    log.try("strip over a page", function()
        local reader = package.loaded["apps/reader/readerui"]
        reader = reader and reader.instance
        if not reader then return end
        local stack = require("ui/uimanager")._window_stack
        for i = #stack, 1, -1 do
            local top = stack[i].widget
            if not top.toast then
                if top ~= reader then return end
                local y = Screen:getHeight() - self.height
                local lines = require("kandle/ui/page_lines").get(reader)
                local last = lines[#lines]
                if last and y > last.bottom then
                    -- Footnotes at the foot of a page are not among its lines: cover what is under the last.
                    if y - last.bottom <= units.u(120) then self.extra = y - last.bottom end
                else
                    local _top, edge = require("kandle/ui/reader_overlay").edges(reader, nil, self.height / units.scale())
                    self.extra = math.max(0, y - units.u(edge))
                end
                self.height = self.height + self.extra
                return
            end
        end
    end)
end

function Strip:getSize() return Geom:new{ w = self.width, h = self.height } end

function Strip:paintTo(bb, x, y)
    self.dimen = Geom:new{ x = x, y = y, w = self.width, h = self.height }
    bb:paintRect(x, y, self.width, self.height, theme.color("paper"))
    -- The hairline faces the page: above at the bottom of the screen, below at the top.
    local hair = math.max(1, units.u(1))
    bb:paintRect(x, self.under and y + self.height - hair or y, self.width, hair, theme.color("ink"))
    -- The words keep their place at the foot.
    self.line:paintTo(bb, x + self.margin, y + (self.under and 0 or self.extra) + units.u(17))
end

function Strip:free() if self.line then self.line:free() end end

function notice.strip(text, lines)
    return Strip:new{ label = text, lines = lines }
end

-- Strips that may be taken away at any time: nothing waits for them.
local passive = setmetatable({}, { __mode = "k" })

function notice.track(widget) passive[widget] = true end

--- Before a sheet or another strip: a toast stays on top and would cover its keys.
function notice.dismissPassive(except)
    local UIManager = require("ui/uimanager")
    local shown = {}
    for widget in pairs(passive) do
        if widget ~= except and UIManager:isWidgetShown(widget) then shown[#shown + 1] = widget end
    end
    for _, widget in ipairs(shown) do
        passive[widget] = nil
        -- A callback added since it was shown means somebody does wait for it.
        if not widget.dismiss_callback and not widget.kandle_sticky then UIManager:close(widget) end
    end
end

-- KOReader's long messages, by their English msgid, and what we say instead. false: say nothing.
local REWRITES = {
    { "Opening file '%1'.", false },
    { "File '%1' is not supported.", "This book cannot be opened here" },
    { "No reader engine for this file or invalid file.", "This book cannot be opened here" },
    { "Failed recognizing or parsing this file: unsupported or invalid document.\nKOReader will exit now.",
      "This book cannot be opened here" },
    { "File '%1' does not exist.", "This book is missing" },
    { "File not found:\n%1", "This book is missing" },
    { "File does not exist", "This book is missing" },
    { "Cannot open previous document", "This book is missing" },
    { "Error connecting to the network", "No network" },
    { "Scanning for networks…", "Looking for networks…" },
    { "You can now retry the action that required network access", "Connected. Try again." },
    { "A previous connection attempt is still ongoing, this one will be ignored!", "Still connecting" },
    { "Low battery level: %1 %\n\nDismiss battery level alert?", "Battery low\n\n%1% left. Stop this reminder?" },
    { "High battery level: %1 %\n\nDismiss battery level alert?", "Battery charged\n\n%1% now. Stop this reminder?" },
    { "Insufficient disk space.\n\ncalibre %1 will report all books as in device. This might lead to errors. Please reconnect to get updated info",
      "Storage is almost full" },
    { "Searching… (tap to cancel)", "Searching… tap to stop" },
    { "Searching dictionary for:\n%1", "Looking up…" },
    { "No results in table of contents", "Nothing found in Contents" },
    { "No results in the document", "Nothing found" },
    { "No results for: %1", "Nothing found" },
    { "No results for '%1'.", "Nothing found" },
    { "No results on preceding pages", "Nothing found before this page" },
    { "No results on following pages", "Nothing found after this page" },
    { "Too many hits", "Too many results" },
}

local compiled
local function rules()
    if compiled then return compiled end
    compiled = {}
    local gettext = require("gettext")
    for _, rule in ipairs(REWRITES) do
        -- Both the translation KOReader will show and the English one.
        local seen = {}
        for _, template in ipairs({ gettext(rule[1]), rule[1] }) do
            if not seen[template] then
                seen[template] = true
                local pattern = template:gsub("[%^%$%(%)%.%[%]%*%+%-%?]", "%%%0"):gsub("%%[^%%%^%$%(%)%.%[%]%*%+%-%?1]", "%%%0")
                pattern = pattern:gsub("%%1", "(.-)")
                compiled[#compiled + 1] = { "^%s*" .. pattern .. "%s*$", rule[2] }
            end
        end
    end
    return compiled
end

local EXTENSIONS = { epub = true, pdf = true, mobi = true, azw = true, azw3 = true, fb2 = true, djvu = true,
    cbz = true, txt = true, html = true, zip = true, lua = true, log = true, json = true, dat = true, sqlite3 = true }

--- Bare paths. Names may have spaces: a path runs to the last file ending on its line, else to the next space.
local function without_paths(s)
    while true do
        -- The line break in front lets a path at the very start match too.
        local from = ("\n" .. s):find("%f[^%s:%(]%.?/[%w_%.%-]+/")
        if not from then return s end
        from = from - 1
        local line_end = (s:find("\n", from, true) or #s + 1) - 1
        local to
        for ext, after in s:sub(1, line_end):gmatch("%.(%w+)()", from) do
            if EXTENSIONS[ext:lower()] then to = after - 1 end
        end
        to = to or (s:find("%s", from) or #s + 1) - 1
        s = s:sub(1, from - 1) .. s:sub(to + 1)
    end
end

local function strip_technical(s)
    s = s:gsub("\226\129[\166-\169]", ""):gsub("\226\128[\142\143]", "") -- bidi marks around file names
    if s:find("stack traceback", 1, true) or s:find("%.lua:%d") or s:find("attempt to ", 1, true) then return "" end
    s = s:gsub("%a[%w%+%.%-]*://%S+", "")
    s = s:gsub("(['\"])%.?/[^\n]-%1", "") -- a quoted path, spaces and all
    s = without_paths(s)
    return (s:gsub("KOReader", "KandleOS"))
end

--- The words to show, or nil to show nothing. What is left out goes to the log.
function notice.tidy(text)
    local original = tostring(text or "")
    if not original:find("%S") then return end
    local ok, out = log.try("notice text", function()
        for _, rule in ipairs(rules()) do
            local capture = original:match(rule[1])
            if capture then
                if rule[2] == false then return false end
                local words = require("kandle/gettext")(rule[2])
                return (words:gsub("%%1", function() return type(capture) == "string" and capture or "" end))
            end
        end
        local s = strip_technical(original)
        s = s:gsub("[ \t]+", " "):gsub(" ?\n[ \n]*", "\n"):gsub("^%s+", ""):gsub("[%s:]+$", "")
        if s == "" then s = require("kandle/gettext")("Something went wrong") end
        return s
    end)
    if not ok then return original end
    if out ~= original then log.info("message:", original) end
    return out or nil
end

--- A strip without KOReader's InfoMessage, for when nothing is patched (safe mode).
function notice.show(text, seconds)
    local InputContainer = require("ui/widget/container/inputcontainer")
    local BottomContainer = require("ui/widget/container/bottomcontainer")
    local GestureRange = require("ui/gesturerange")
    local UIManager = require("ui/uimanager")
    local Screen = require("device").screen
    local strip = notice.strip(text)
    local screen = Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() }
    local toast = InputContainer:new{ toast = true, modal = true }
    toast[1] = BottomContainer:new{ dimen = screen, strip }
    toast.ges_events = { KandleNoticeTap = { GestureRange:new{ ges = "tap", range = screen } } }
    local function close() UIManager:close(toast) end
    toast.onKandleNoticeTap = close
    toast.onShow = function()
        UIManager:setDirty(toast, function() return "ui", strip.dimen end)
        UIManager:scheduleIn(seconds or notice.seconds, close)
        return true
    end
    toast.onCloseWidget = function()
        UIManager:unschedule(close)
        UIManager:setDirty(nil, function() return "ui", strip.dimen end)
    end
    UIManager:show(toast)
    return toast
end

return notice
