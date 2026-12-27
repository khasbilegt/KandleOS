--- Settings > AI (designs AiSettings, AiOff), route "ai": on or off, the service, the key, the two languages,
--- web search, and what is sent. Off, only a saved key keeps its row, so that it can be removed.
local Screen = require("kandle/ui/screen")
local Text = require("kandle/ui/text")
local Box = require("kandle/ui/box")
local Canvas = require("kandle/ui/canvas")
local rule = require("kandle/ui/rule")
local choice_bar = require("kandle/ui/choice_bar")
local leader_row = require("kandle/ui/leader_row")
local screen_head = require("kandle/ui/screen_head")
local router = require("kandle/router")
local log = require("kandle/log")
local theme = require("kandle/theme")
local units = require("kandle/units")
local _ = require("kandle/gettext")

local ROW = 50

--- A row that says something and opens nothing, so no chevron.
local function fact_row(title, value)
    local w = theme.size.content
    local row = Canvas:new{ w = w, h = ROW }
    local name = Text:new{ text = title, family = "serif", size = 21, lh = 28 }
    local fact = Text:new{ text = value, size = 17, lh = 22 }
    local name_w, fact_w = name.natural / units.scale(), fact.natural / units.scale()
    row:add(0, (ROW - 28) / 2, name)
    row:add(name_w + 10, ROW / 2 + 4, Box:new{ w = w - fact_w - name_w - 20, h = 2, dots = theme.color("mid") })
    row:add(w - fact_w, (ROW - 22) / 2, fact)
    return row
end

--- What kandle/ai says, or nil: a row without its value still opens.
local function ask(what, fn)
    local ok, value = log.try("ai " .. what, fn)
    return ok and value or nil
end

local AI = Screen:extend{}

function AI:build(canvas)
    local m, w = theme.size.margin, theme.size.content
    screen_head(canvas, _("AI"), { back = _("Settings") })
    local on = ask("on", function() return require("kandle/ai/store").enabled() end)
    canvas:add(m, 88, choice_bar{
        id = "ai_power", w = w, on = on and 1 or 2,
        cells = { { label = _("On"), id = "ai_on" }, { label = _("Off"), id = "ai_off" } },
        on_pick = function(i) self:switch(i == 1) end,
    })
    local y = 156
    local function add(widget)
        canvas:add(m, y, widget)
        y = y + ROW
    end
    local function opens(id, title, value, name, params)
        add(leader_row{ id = id, title = title, value = value, h = ROW,
                        on_tap = function() router.open(name, params) end })
    end
    local function language(which, title)
        opens("ai_" .. which, title, ask(which, function()
            local store = require("kandle/ai/store")
            if which == "translate" then return store.translateInto() end
            return store.answerIn()
        end), "ai_language", { which = which, back = _("AI") })
    end

    local ready = ask("key", function() return require("kandle/ai").ready() end)
    local function key_row() opens("ai_key", _("Key"), ready and _("Saved") or _("None"), "ai_key", { back = _("AI") }) end
    if not on then
        if ready then
            key_row()
            canvas:add(m, y + 10, rule(w))
            y = y + 20
        end
        canvas:add(m, y + 8, Text:new{
            text = _("AI is off. Selected text shows only Highlight and Note, and nothing is sent."),
            family = "serif", size = 19, lh = 28, width = w, lines = 4,
        })
        return
    end
    add(fact_row(_("Service"), ask("name", function() return require("kandle/ai").name() end) or "Claude"))
    key_row()
    language("translate", _("Translate into"))
    language("answer", _("Answer in"))
    opens("ai_web", _("Web search"), ask("web", function()
        return require("kandle/ai/store").webSearch() and _("On") or _("Off")
    end), "ai_web", { back = _("AI") })
    canvas:add(m, y + 10, rule(w))
    canvas:add(m, y + 28, Text:new{ text = _("What is sent"), size = 17, weight = 600, lh = 22 })
    canvas:add(m, y + 58, Text:new{
        text = _("The text you selected, a few sentences around it, the book\226\128\153s title and author, and what you ask. To answer from the book, also short passages from pages you have read. Nothing is sent before you tap Explain, Translate or Ask."),
        family = "serif", size = 19, lh = 28, width = w, lines = 6,
    })
end

function AI:switch(on)
    log.try("ai switch", function() require("kandle/ai/store").setEnabled(on) end)
    self:rebuild()
end

--- Back from the key or a language: what the rows say may have changed.
function AI:onUncover() self:rebuild() end
function AI:onResume() self:rebuild() end

router.register("ai", function() return AI:new{} end)
