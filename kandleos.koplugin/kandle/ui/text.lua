--- Text set like CSS: size and line height in units, baseline placed by the font's metrics,
--- greedy wrapping, ellipsis at the last allowed line.
local Widget = require("ui/widget/widget")
local TextWidget = require("ui/widget/textwidget")
local Geom = require("ui/geometry")
local fonts = require("kandle/fonts")
local textutil = require("kandle/textutil")
local theme = require("kandle/theme")
local units = require("kandle/units")

local Text = Widget:extend{
    text = "",
    family = "sans", -- "sans" (Commissioner) or "serif" (Piazzolla)
    size = 17,
    weight = 400,
    italic = false,
    lh = nil,      -- line height, default size * 1.3
    width = nil,   -- nil: as wide as the text
    lines = 1,     -- clamp
    align = "left",
    color = nil,   -- Blitbuffer colour, default ink
    indent = 0,    -- first line; negative hangs
    marks = nil,   -- { { from, to }, ... } byte ranges shown bold on a grey ground, as string.find returns
}

function Text:init()
    self.lh = self.lh or math.floor(self.size * 1.3 + 0.5)
    local face, px = fonts.face(self.family, self.size, theme.weight(self.weight), self.italic)
    local metrics = fonts.metrics[self.family]
    local line_px = units.u(self.lh)
    local baseline = math.floor((line_px - (metrics.ascent + metrics.descent) * px) / 2 + metrics.ascent * px + 0.5)
    self.baseline = baseline -- px from the top of a line
    local max_px = self.width and units.u(self.width)
    local indent_px = units.u(self.indent)
    local function measure(s)
        local probe = TextWidget:new{ text = s, face = face, padding = 0 }
        local w = probe:getWidth()
        probe:free()
        return w
    end

    if self.marks then return self:initMarked(face, line_px, baseline, max_px) end

    local content = tostring(self.text):gsub("[\r\n]+", " ")
    local parts = { content }
    if max_px and self.lines > 1 then
        parts = textutil.wrap(content, measure, max_px, self.lines, indent_px)
    end

    self.widgets = {}
    self.natural = 0
    for i, part in ipairs(parts) do
        local shift = i == 1 and indent_px or 0
        local widget = TextWidget:new{
            text = part,
            face = face,
            padding = 0,
            fgcolor = self.color or theme.color("ink"),
            max_width = max_px and max_px - shift,
            forced_height = line_px,
            forced_baseline = baseline,
        }
        self.widgets[i] = { widget = widget, shift = shift, w = widget:getWidth() }
        self.natural = math.max(self.natural, self.widgets[i].w + shift)
    end
    self.line_px = line_px
    self.dimen = Geom:new{ w = max_px or self.natural, h = line_px * #parts }
end

--- Lines made of plain and marked runs, placed side by side.
function Text:initMarked(face, line_px, baseline, max_px)
    local bold = fonts.face(self.family, self.size, 700, self.italic)
    -- One byte for one byte, so the marks still point at the same places.
    local content = tostring(self.text):gsub("[\r\n\t]", " ")
    local function widget(piece, room)
        return TextWidget:new{
            text = content:sub(piece[1], piece[2]), face = piece[3] and bold or face, padding = 0,
            fgcolor = self.color or theme.color("ink"), max_width = room,
            forced_height = line_px, forced_baseline = baseline,
        }
    end
    local function measure(from, to)
        local w = 0
        for _, piece in ipairs(textutil.pieces(self.marks, from, to)) do
            local probe = widget(piece)
            w = w + probe:getWidth()
            probe:free()
        end
        return w
    end
    local ranges = max_px and textutil.wrapRanges(content, measure, max_px, self.lines) or { { 1, #content } }
    self.widgets, self.natural = {}, 0
    local ground_h = units.u(1.42 * self.size)
    for i, range in ipairs(ranges) do
        local x, runs = 0, {}
        for _, piece in ipairs(textutil.pieces(self.marks, range[1], range[2])) do
            local room = max_px and max_px - x
            if room and room <= 0 then break end
            local run = widget(piece, room)
            runs[#runs + 1] = { widget = run, x = x, w = run:getWidth(), marked = piece[3] }
            x = x + runs[#runs].w
            if room and run:isTruncated() then break end
        end
        self.widgets[i] = { runs = runs, shift = 0, w = x }
        self.natural = math.max(self.natural, x)
    end
    self.line_px = line_px
    self.ground_y, self.ground_h = math.floor((line_px - ground_h) / 2), ground_h
    self.dimen = Geom:new{ w = max_px or self.natural, h = line_px * #ranges }
end

function Text:getSize() return self.dimen end

--- Width and height in units.
function Text:units()
    return self.dimen.w / units.scale(), #self.widgets * self.lh
end

function Text:lineCount() return #self.widgets end

function Text:paintTo(bb, x, y)
    for i, line in ipairs(self.widgets) do
        local dx = line.shift
        if self.align == "center" then dx = math.floor((self.dimen.w - line.w) / 2)
        elseif self.align == "right" then dx = self.dimen.w - line.w end
        local top = y + (i - 1) * self.line_px
        for _, run in ipairs(line.runs or {}) do
            if run.marked then bb:paintRect(x + dx + run.x, top + self.ground_y, run.w, self.ground_h, theme.color("sel")) end
            run.widget:paintTo(bb, x + dx + run.x, top)
        end
        if line.widget then line.widget:paintTo(bb, x + dx, top) end
    end
end

function Text:free()
    for _, line in ipairs(self.widgets or {}) do
        if line.widget then line.widget:free() end
        for _, run in ipairs(line.runs or {}) do run.widget:free() end
    end
end

return Text
