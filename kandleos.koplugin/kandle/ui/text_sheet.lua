--- What the sheets of text over a book share (an answer, a note, sources): docked away from the words they
--- are about, their ground ending between two lines of the page, at most 80% of the screen high, text
--- longer than that in pages.
---   local S = TextSheet:extend{}
---   S:place(reader, boxes)            before anything else: self.dock, self.text_lines
---   S:lines_that_fit(height_of)       lines a page has; height_of(lines) -> units the sheet then needs
---   S:pages_of(paragraphs, per_page)  { { text, weight, indent } } -> pages of lines { text, weight, indent }
---   S:ground(need)                    self.edge for a sheet of so many units
---   S:resize(need)                    a sheet that is shown gets a new size and is drawn again
---   S:draw_lines(canvas, x, y, lines)   S:draw_keys(canvas, x, y, keys)   S:keys_y(canvas)
local UIManager = require("ui/uimanager")
local Device = require("device")
local Sheet = require("kandle/ui/sheet")
local overlay = require("kandle/ui/reader_overlay")
local Text = require("kandle/ui/text")
local key = require("kandle/ui/key")
local page_lines = require("kandle/ui/page_lines")
local textutil = require("kandle/textutil")
local router = require("kandle/router")
local log = require("kandle/log")
local units = require("kandle/units")

local TALLEST = 0.8 -- of the screen's height

local TextSheet = Sheet:extend{}

TextSheet.CW, TextSheet.LINE = 504, 28
TextSheet.INDENT = 27 -- of a paragraph after the first
TextSheet.KEYS = 24 + 56 + Sheet.KEY_GAP -- the gap over the row of keys, the keys, and the gap under them

--- fn(self, ...), and the sheet given up should it fail.
function TextSheet:guarded(what, fn, ...)
    local ok = log.try(what, fn, self, ...)
    if not ok then router.fail(self, what) end
end

--- The words in the upper half: the sheet goes to the bottom, and the other way round.
function TextSheet:place(reader, boxes)
    local screen = Device.screen
    units.init(screen:getWidth(), screen:getHeight())
    local top, bottom
    for _i, box in ipairs(boxes or {}) do
        top = math.min(top or box.y, box.y)
        bottom = math.max(bottom or box.y + box.h, box.y + box.h)
    end
    self.dock = top and (top + bottom) / 2 < screen:getHeight() / 2 and "bottom" or "top"
    self.text_lines = page_lines.get(reader)
end

--- Where the white ground of a sheet of `need` units ends, between two lines of the page.
function TextSheet:ground(need)
    local h = Device.screen:getHeight()
    if self.dock == "top" then
        return math.min(h, page_lines.clear_of(self.text_lines, units.u(need), 1)) / units.scale()
    end
    return math.max(0, page_lines.clear_of(self.text_lines, h - units.u(need + 6), -1)) / units.scale()
end

--- What the tallest sheet holds, its ground moved to between two lines of the page.
function TextSheet:lines_that_fit(height_of)
    local height = Device.screen:getHeight() / units.scale()
    local lines = math.max(3, math.floor((TALLEST * height - height_of(0)) / self.LINE))
    while lines > 3 do
        local edge = self:ground(height_of(lines))
        if (self.dock == "top" and edge or height - edge) <= TALLEST * height then break end
        lines = lines - 1
    end
    return lines
end

function TextSheet.measure(weight)
    return function(s)
        local probe = Text:new{ text = s, family = "serif", size = 19, weight = weight }
        local w = probe.natural / units.scale()
        probe:free()
        return w
    end
end

--- The paragraphs of a text, without white space around them.
function TextSheet.paragraphs(text)
    local out = {}
    for raw in (text .. "\n"):gmatch("(.-)\n") do
        local paragraph = raw:gsub("^[ \t\r]+", ""):gsub("[ \t\r]+$", "")
        if paragraph ~= "" then out[#out + 1] = paragraph end
    end
    return out
end

--- A paragraph once wrapped is kept: a text arriving in pieces only adds to its last one, and of that only
--- the last line is broken again.
function TextSheet:pages_of(paragraphs, per_page)
    local pages, page = {}, {}
    self.wrapped = self.wrapped or {}
    for n, paragraph in ipairs(paragraphs) do
        local text, weight, indent = paragraph.text, paragraph.weight or 400, paragraph.indent or 0
        local was, lines = self.wrapped[n], nil
        if not (was and was.weight == weight and was.indent == indent and text:sub(1, #was.text) == was.text) then
            lines = textutil.wrap(text, self.measure(weight), self.CW, nil, indent)
        elseif was.text == text then
            lines = was.lines
        else
            lines = textutil.extend(was.lines, text, self.measure(weight), self.CW, indent)
        end
        self.wrapped[n] = { text = text, weight = weight, indent = indent, lines = lines }
        for i, line in ipairs(lines) do
            if #page == per_page then pages[#pages + 1], page = page, {} end
            page[#page + 1] = { text = line, indent = i == 1 and indent or 0, weight = weight }
        end
    end
    if #page > 0 then pages[#pages + 1] = page end
    return pages
end

--- Draws what has changed, at its size. The page is repainted where the sheet was larger.
function TextSheet:resize(need)
    local before = self.dimen:copy()
    self.edge = self:ground(need)
    overlay.move(self, self.dock == "top" and self.edge, self.dock == "bottom" and self.edge)
    if not self:compose() then return router.fail(self, "text sheet") end
    UIManager:setDirty(self.reader.dialog, "ui", before:combine(self.dimen))
end

--- Where the sheet's content starts.
function TextSheet:first_y() return self.dock == "top" and 0 or self.edge + 6 end

function TextSheet:keys_y(canvas)
    return (self.dock == "top" and self.edge or canvas.h) - Sheet.KEY_GAP - 56
end

function TextSheet:draw_lines(canvas, x, y, lines)
    for i, line in ipairs(lines) do
        canvas:add(x + line.indent, y + (i - 1) * self.LINE, Text:new{ text = line.text, family = "serif", size = 19,
            weight = line.weight, lh = self.LINE, width = self.CW - line.indent })
    end
end

--- The keys in one row of equal widths, the last one black: { id, label, lead, disabled, run(self) }.
function TextSheet:draw_keys(canvas, x, y, keys)
    local w = (self.CW - 16 * (#keys - 1)) / #keys
    for i, spec in ipairs(keys) do
        canvas:add(x + (i - 1) * (w + 16), y, key{
            id = spec.id, label = spec.label, lead = spec.lead, w = w, h = 56, size = #keys < 3 and 19 or 17,
            primary = i == #keys, disabled = spec.disabled,
            on_tap = function() self:guarded(spec.id, spec.run) end,
        })
    end
end

return TextSheet
