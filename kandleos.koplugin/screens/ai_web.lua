--- Settings > AI > Web search (design AiWebSearch), route "ai_web": on or off, and what that means.
local Screen = require("kandle/ui/screen")
local Text = require("kandle/ui/text")
local choice_bar = require("kandle/ui/choice_bar")
local screen_head = require("kandle/ui/screen_head")
local router = require("kandle/router")
local log = require("kandle/log")
local theme = require("kandle/theme")
local units = require("kandle/units")
local _ = require("kandle/gettext")

local LINE, INDENT = 28, 27 -- as the paragraphs on the sheets

local Web = Screen:extend{}

function Web:build(canvas)
    local m, w = theme.size.margin, theme.size.content
    screen_head(canvas, _("Web search"), { back = self.params and self.params.back or _("AI") })
    local ok, on = log.try("ai web", function() return require("kandle/ai/store").webSearch() end)
    canvas:add(m, 88, choice_bar{
        id = "web_power", w = w, on = ok and on and 1 or 2,
        cells = { { label = _("On"), id = "web_on" }, { label = _("Off"), id = "web_off" } },
        on_pick = function(i) self:switch(i == 1) end,
    })
    local y = 164
    for n, words in ipairs({
        _("Explain and Ask may look something up when Claude needs it. Translate never does."),
        _("Claude writes the search words from what you selected and asked. A search takes a few seconds longer and adds a few cents to the cost of the answer."),
    }) do
        local paragraph = Text:new{ text = words, family = "serif", size = 19, lh = LINE, width = w, lines = 8,
                                    indent = n > 1 and INDENT or 0 }
        canvas:add(m, y, paragraph)
        y = y + paragraph:lineCount() * LINE
    end
end

--- Stored at once.
function Web:switch(on)
    log.try("ai web switch", function() require("kandle/ai/store").setWebSearch(on) end)
    self:rebuild()
end

router.register("ai_web", function(params) return Web:new{ params = params } end)
