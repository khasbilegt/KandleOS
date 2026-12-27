--- A language for the AI (design AiTranslateInto), route "ai_language":
--- router.open("ai_language", { which = "translate"|"answer", back = label, done = function(changed) })
--- A tap on a language picks it and goes back. `done` is called once, after the screen has gone.
local Screen = require("kandle/ui/screen")
local Tap = require("kandle/ui/tap")
local Box = require("kandle/ui/box")
local Text = require("kandle/ui/text")
local Icon = require("kandle/ui/icon")
local screen_head = require("kandle/ui/screen_head")
local overlay = require("kandle/ui/reader_overlay")
local router = require("kandle/router")
local log = require("kandle/log")
local theme = require("kandle/theme")
local _ = require("kandle/gettext")

local TOP, H, STEP = 96, 60, 72

local WHICH = {
    translate = { title = "Translate into", get = "translateInto", set = "setTranslateInto" },
    answer = { title = "Answer in", get = "answerIn", set = "setAnswerIn" },
}

local Language = Screen:extend{}

function Language:leave(changed)
    if self.gone then return end
    self.gone = true
    router.back(self)
    if self.done then log.try("language done", self.done, changed) end
end

function Language:pick(name, current)
    if name == current then return self:leave(false) end
    local ok = log.try("language", require("kandle/ai/store")[self.which.set], name)
    self:leave(ok)
end

function Language:build(canvas)
    screen_head(canvas, _(self.which.title), { back = self.back, on_back = function() self:leave(false) end })
    local store = require("kandle/ai/store")
    local x, w, current = theme.size.margin, theme.size.content, store[self.which.get]()
    for i, name in ipairs(store.LANGUAGES) do
        local on = name == current
        local choice = Tap:new{ id = "language_" .. i, label = name, w = w, h = H,
                                on_tap = function() self:pick(name, current) end }
        choice:add(0, 0, Box:new{ w = w, h = H, radius = theme.size.radius, border = on and 4 or theme.size.border,
                                  border_color = theme.color("ink"), fill = theme.color("paper") })
        choice:add(17, (H - 28) / 2, Text:new{ text = name, family = "serif", size = 21, weight = on and 700 or 400,
                                               lh = 28, width = w - 70 })
        if on then choice:add(w - 17 - 24, (H - 24) / 2, Icon:new{ name = "check", size = 24 }) end
        canvas:add(x, TOP + (i - 1) * STEP, choice)
    end
end

router.register("ai_language", function(params)
    local which = assert(WHICH[params.which], "no such language")
    overlay.upright()
    return Language:new{ which = which, back = params.back, done = params.done }
end)
