--- Start-up (design OneStart): what the Kindle starts with, KandleOS or Amazon's system with KandleOS as an app.
local Screen = require("kandle/ui/screen")
local Tap = require("kandle/ui/tap")
local Box = require("kandle/ui/box")
local Text = require("kandle/ui/text")
local Icon = require("kandle/ui/icon")
local rule = require("kandle/ui/rule")
local screen_head = require("kandle/ui/screen_head")
local router = require("kandle/router")
local log = require("kandle/log")
local startup = require("kandle/startup")
local theme = require("kandle/theme")
local _ = require("kandle/gettext")

local TOP, H, STEP = 96, 118, 130
local CHOICES = {
    { id = "kandleos", name = "KandleOS",
      words = _("The Kindle starts straight into KandleOS. Amazon’s system stays hidden, for recovery.") },
    { id = "amazon", name = _("Amazon’s system"),
      words = _("KandleOS is an app: open it from Amazon’s library, and close it to go back.") },
}

local StartUp = Screen:extend{}

function StartUp:build(canvas)
    self.status_rects = {}
    screen_head(canvas, _("Start-up"), { back = _("Settings") })
    local x, w, current = theme.size.margin, theme.size.content, startup.current()
    for i, choice in ipairs(CHOICES) do
        local on, can = choice.id == current, startup.can(choice.id)
        local row = Tap:new{ id = "start_" .. choice.id, label = choice.name, w = w, h = H,
                             on_tap = not on and can and function() self:pick(choice.id) end or nil }
        row:add(0, 0, Box:new{ w = w, h = H, radius = theme.size.radius, border = on and 4 or theme.size.border,
                               border_color = theme.color(can and "ink" or "mid"), fill = theme.color("paper") })
        local ink = theme.color(can and "ink" or "soft")
        row:add(17, 15, Text:new{ text = choice.name, family = "serif", size = 21, weight = on and 700 or 400, lh = 28,
                                  width = w - 70, color = ink })
        row:add(17, 49, Text:new{ text = choice.words, family = "serif", size = 17, lh = 26, lines = 2, width = w - 34,
                                  color = theme.color("soft") })
        if on then row:add(w - 17 - 24, 17, Icon:new{ name = "check", size = 24 }) end
        canvas:add(x, TOP + (i - 1) * STEP, row)
    end
    local y = TOP + #CHOICES * STEP + 8
    canvas:add(x, y, rule(w))
    local words = _("Both use the same books, notes and settings. The change counts from the next start.")
    if not startup.can("kandleos") then
        words = _("To start with KandleOS, it has to be added to the Kindle’s start-up once: copy “KandleOS boot 3” from "
            .. "the folder kandleos/taps into documents, and tap it in Amazon’s library.")
    end
    if self.failed_to then words = _("This could not be saved. Nothing changed.") end
    canvas:add(x, y + 16, Text:new{ text = words, family = "serif", italic = true, size = 15, lh = 20, lines = 4,
                                    width = w, color = theme.color("soft") })
end

function StartUp:pick(id)
    local ok, saved = log.try("start-up", startup.set, id)
    self.failed_to = not (ok and saved)
    self:rebuild()
end

router.register("start_up", function() return StartUp:new{} end)
