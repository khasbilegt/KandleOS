--- The two sheets of leaving. router.open("leave") is the choice (design AiPower), a key for each way that
--- works; router.open("power", { action = "stock"|"reboot"|"off" }) asks first, and is what a choice opens.
--- There, as in the Remove drawing: the action is the bordered key, Cancel the black one.
local Sheet = require("kandle/ui/sheet")
local Text = require("kandle/ui/text")
local key = require("kandle/ui/key")
local router = require("kandle/router")
local log = require("kandle/log")
local startup = require("kandle/startup")
local theme = require("kandle/theme")
local units = require("kandle/units")
local _ = require("kandle/gettext")

local HEIGHT = 316 -- its edge falls between two rows of Settings
local CHOICE_HEIGHTS = { 316, 366, 418 } -- by the number of keys; each edge between two rows of Settings
local CHOICES = {
    { id = "reboot", name = "Restart" },
    { id = "off", name = "Turn off" },
    { id = "stock", name = "Restart into Amazon\226\128\153s system" },
}
local APP_CHOICES = { { id = "stock", name = "Close KandleOS" }, CHOICES[1], CHOICES[2] }

local function words(action)
    if action == "stock" and startup.app() then
        return _("Close KandleOS?"), _("Your place is saved. Amazon\226\128\153s library opens."), _("Close")
    elseif action == "stock" then
        return _("Restart into Amazon\226\128\153s system?"),
            _("Your place is saved. Amazon\226\128\153s system can take a couple of minutes to appear."), _("Restart")
    elseif action == "reboot" then
        return _("Restart now?"), _("Your place is saved."), _("Restart")
    elseif action == "off" then
        return _("Turn off now?"), _("Your place is saved. The power button turns it on."), _("Turn off")
    end
end

local Power = Sheet:extend{ dock = "bottom", flash = true }

function Power:build(canvas)
    local heading, sentence, verb = words(self.action)
    local x, w, top = theme.size.margin, theme.size.content, self.edge
    local head = Text:new{ text = heading, family = "serif", size = 30, weight = 500, italic = true, lh = 48,
                           width = w, lines = 2 }
    canvas:add(x, top + 24, head)
    canvas:add(x, top + 24 + head:lineCount() * 48 + 16,
               Text:new{ text = sentence, family = "serif", size = 19, lh = 28, width = w, lines = 2 })
    local y = canvas.h - Sheet.KEY_GAP - 56
    canvas:add(x, y, key{ id = "yes", label = verb, w = 244, h = 56, size = 19, on_tap = function() self:act() end })
    canvas:add(x + 260, y, key{ id = "cancel", label = _("Cancel"), w = 244, h = 56, size = 19, primary = true,
                                on_tap = function() self:close() end })
end

function Power:act()
    self:close()
    log.try("system " .. self.action, function() require("kandle/system").request(self.action) end)
end

local Choice = Sheet:extend{ dock = "bottom", flash = true }

function Choice:build(canvas)
    local x, w, top = theme.size.margin, theme.size.content, self.edge
    canvas:add(x, top + 27, Text:new{ text = startup.app() and _("Close or turn off") or _("Restart or turn off"), family = "serif", size = 30, weight = 500,
                                      italic = true, lh = 48, width = w })
    for i, choice in ipairs(self.choices) do
        canvas:add(x, top + 95 + (i - 1) * 72, key{ id = choice.id, label = _(choice.name), w = w, h = 56,
                                                     size = 19, on_tap = function() self:pick(choice.id) end })
    end
    canvas:add(x, canvas.h - Sheet.KEY_GAP - 56, key{ id = "cancel", label = _("Cancel"), w = w, h = 56, size = 19,
                                                      primary = true, on_tap = function() self:close() end })
end

function Choice:pick(action)
    -- The question follows at once: no flash in between.
    self.areas[1].flash = false
    self:close()
    router.leave(action)
end

local function screen_height()
    local Screen = require("device").screen
    units.init(Screen:getWidth(), Screen:getHeight())
    return Screen:getHeight() / units.scale()
end

router.register("leave", function()
    local os_, choices = require("kandle/system"), {}
    for _i, choice in ipairs(startup.app() and APP_CHOICES or CHOICES) do
        if os_.can(choice.id) then choices[#choices + 1] = choice end
    end
    assert(#choices > 0, "no way to leave")
    return Choice:new{ choices = choices, edge = screen_height() - CHOICE_HEIGHTS[#choices] }
end)

router.register("power", function(params)
    assert(words(params.action), "no such action")
    return Power:new{ action = params.action, edge = screen_height() - HEIGHT }
end)
