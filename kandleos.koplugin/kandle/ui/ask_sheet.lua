--- A question as a sheet at the bottom (design/png/Remove.png): a 3 rule, a short heading, a few
--- lines and 56 high keys, Sheet.KEY_GAP under them. These are plain widgets, to sit inside KOReader's own dialogs.
local BottomContainer = require("ui/widget/container/bottomcontainer")
local Geom = require("ui/geometry")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local Widget = require("ui/widget/widget")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local Key = require("kandle/ui/key")
local Text = require("kandle/ui/text")
local theme = require("kandle/theme")
local units = require("kandle/units")

local ask = {}

ask.KEY_GAP = require("kandle/ui/sheet").KEY_GAP

local function screen() return require("device").screen end

--- Content width in units and px.
function ask.content()
    local Screen = screen()
    units.init(Screen:getWidth(), Screen:getHeight())
    local w = Screen:getWidth() / units.scale() - 2 * theme.size.margin
    return w, units.u(w)
end

--- The sheet's 3 rule, across the whole screen wherever it is placed. w: the width it takes in a group.
local Rule = Widget:extend{ w = 0, gap = 0, color = nil }

function Rule:getSize() return Geom:new{ w = self.w, h = units.u(theme.size.sheet_edge) + units.u(self.gap) } end

function Rule:paintTo(bb, _, y)
    bb:paintRect(0, y, screen():getWidth(), units.u(theme.size.sheet_edge), self.color or theme.color("ink"))
end

function ask.rule(w, gap, color) return Rule:new{ w = w, gap = gap or 0, color = color } end

--- White ground, the rule, 24 above the child and KEY_GAP below it (it ends in the keys), centred.
local Frame = WidgetContainer:extend{}

function Frame:getSize()
    return Geom:new{ w = screen():getWidth(), 
        h = units.u(theme.size.sheet_edge) + units.u(24) + self[1]:getSize().h + units.u(ask.KEY_GAP) }
end

function Frame:paintTo(bb, x, y)
    local size = self:getSize()
    self.dimen = Geom:new{ x = x, y = y, w = size.w, h = size.h }
    bb:paintRect(x, y, size.w, size.h, theme.color("paper"))
    bb:paintRect(x, y, size.w, units.u(theme.size.sheet_edge), theme.color("ink"))
    local child = self[1]:getSize()
    self[1]:paintTo(bb, x + math.floor((size.w - child.w) / 2), y + units.u(theme.size.sheet_edge) + units.u(24))
end

function ask.frame(child) return Frame:new{ child } end

--- Puts a widget at the bottom of the screen.
function ask.dock(widget)
    local Screen = screen()
    return BottomContainer:new{ dimen = Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() }, widget }
end

local function paragraphs(text)
    local out = {}
    for line in tostring(text or ""):gmatch("[^\n]+") do
        if line:find("%S") then out[#out + 1] = (line:gsub("^%s+", ""):gsub("%s+$", "")) end
    end
    return out
end

local function heading_widget(text, w)
    return Text:new{ text = text, family = "serif", italic = true, weight = 500, size = 30, lh = 48, width = w, lines = 3 }
end

--- The words of a question: the first sentence as the heading if it is short, the rest below it.
function ask.words(group, text, w)
    local rest = paragraphs(text)
    local head, widget = rest[1], nil
    if head then
        widget = heading_widget(head, w)
        if widget:lineCount() <= 2 then
            table.remove(rest, 1)
        else
            widget:free()
            widget = nil
            local first, after = head:match("^(.-[%.%?!])%s+(.+)$")
            if first then
                widget = heading_widget(first, w)
                if widget:lineCount() <= 2 then rest[1] = after else widget:free() widget = nil end
            end
        end
    end
    if widget then table.insert(group, widget) end
    local room = 6
    for _, part in ipairs(rest) do
        if room < 1 then break end
        if #group > 0 then
            table.insert(group, VerticalSpan:new{ width = units.u(widget and #group == 1 and 20 or 16) })
        end
        local body = Text:new{ text = part, family = "serif", size = 19, lh = 28, width = w, lines = room }
        room = room - body:lineCount()
        table.insert(group, body)
    end
end

--- rows: { { { id, label, primary, disabled, on_tap }, ... }, ... }. A row whose labels do not fit
--- side by side is stacked.
function ask.keys(rows, w)
    local group = VerticalGroup:new{ align = "left" }
    local function key(spec, width)
        return Key{ id = spec.id, label = spec.label, w = width, h = theme.size.key_big, size = 19,
                    primary = spec.primary, disabled = spec.disabled, on_tap = spec.on_tap }
    end
    local function add(widget)
        if #group > 0 then table.insert(group, VerticalSpan:new{ width = units.u(16) }) end
        table.insert(group, widget)
    end
    for _, row in ipairs(rows) do
        local each = (w - 16 * (#row - 1)) / #row
        local fits = true
        for _, spec in ipairs(row) do
            local probe = Text:new{ text = spec.label, size = 19, weight = 600 }
            if probe.natural / units.scale() > each - 16 then fits = false end
            probe:free()
        end
        if fits then
            local line = HorizontalGroup:new{}
            for i, spec in ipairs(row) do
                if i > 1 then table.insert(line, HorizontalSpan:new{ width = units.u(16) }) end
                table.insert(line, key(spec, each))
            end
            add(line)
        else
            for _, spec in ipairs(row) do add(key(spec, w)) end
        end
    end
    return group
end

return ask
