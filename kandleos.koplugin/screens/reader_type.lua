--- Type for the open book (design/png/Type.png): a panel under the page with size, font, line spacing and
--- margins. They go through KOReader's own settings, which keeps them for the book. A book with fixed
--- pages (PDF, comics) gets one line saying so.
---
--- What is chosen here is saved with the book and noted as the reader's own in the page's record
--- (kandle/page_foot), so that the theme's defaults (kandle/patches/page.lua) leave it alone.
local Event = require("ui/event")
local UIManager = require("ui/uimanager")
local Sheet = require("kandle/ui/sheet")
local Canvas = require("kandle/ui/canvas")
local Box = require("kandle/ui/box")
local Tap = require("kandle/ui/tap")
local Text = require("kandle/ui/text")
local key = require("kandle/ui/key")
local overlay = require("kandle/ui/reader_overlay")
local router = require("kandle/router")
local log = require("kandle/log")
local theme = require("kandle/theme")
local units = require("kandle/units")
local _ = require("kandle/gettext")

-- The third size is the theme's and the "Normal" values are what a new book has (kandle/page_foot).
local SIZE_STEPS = { -4, -2, 0, 3, 6 }
local GLYPHS = { 15, 19, 23, 27, 32 }
local SPACING = { 90, 100, 120 }
local MARGINS = { { 24, 24 }, { 48, 48 }, { 70, 70 } }
local FACES = { "Piazzolla", "Commissioner" } -- the third cell is the book's own

local ROWS, FIXED = 380, 184 -- the least height of the ground: the four rows, or one line

local function book()
    return require("apps/reader/readerui").instance
end

--- Which value is nearest to the one in force.
local function nearest(values, current)
    local function number(v) return type(v) == "table" and (v[1] + v[2]) / 2 or v end
    local best, distance = 1, math.huge
    for i, v in ipairs(values) do
        local d = math.abs(number(v) - number(current))
        if d < distance then best, distance = i, d end
    end
    return best
end

local function same(a, b)
    if type(a) == "table" then return a[1] == b[1] and a[2] == b[2] end
    return a == b
end

local function own_fonts(reader)
    local ok, list = log.try("embedded fonts", reader.document.getEmbeddedFontList, reader.document)
    return ok and list ~= nil and next(list) ~= nil
end

local function font_chosen(reader)
    local embedded = reader.document.configurable.embedded_fonts == 1 and own_fonts(reader)
    if not embedded then
        for i, face in ipairs(FACES) do
            if reader.font.font_face == face then return i end
        end
    end
    if own_fonts(reader) then return 3 end
end

--- Saved with the book at once. name: the page record's key; setting: the DocSettings one.
local function keep(reader, name, setting, value)
    local settings = reader.doc_settings
    settings:saveSetting(setting, value)
    log.try("page record", function()
        local key_ = require("kandle/page_foot").RECORD
        local record = settings:readSetting(key_) or {}
        record.applied, record.chosen = record.applied or {}, record.chosen or {}
        record.chosen[name] = true
        settings:saveSetting(key_, record)
    end)
end

local Type = Sheet:extend{ pull_down = true }
Type.paintTo = overlay.paint

--- Runs a change on the open book, then draws the panel for the page it made.
function Type:change(what, fn)
    local reader = book()
    if not reader then return end
    local ok = log.try("type " .. what, fn, reader)
    -- Never router.fail over a book: supervised, that restarts.
    if not ok then return self:close() end
    if not UIManager:isWidgetShown(self) then return end
    self.remeasure = function() return overlay.edges(reader, nil, ROWS) end
    self:rebuild()
end

--- As KOReader's bottom panel does it: store the value, then tell the reader to use it.
function Type:apply(name, value, event)
    self:change(name, function(reader)
        reader:handleEvent(Event:new("ConfigChange", name, value))
        reader:handleEvent(Event:new(event, value))
        keep(reader, name, "copt_" .. name, value)
    end)
end

function Type:setFont(index)
    self:change("font", function(reader)
        -- "Book's own": the publisher's fonts where the book names them, ours elsewhere.
        local face = FACES[index] or FACES[1]
        local embedded = FACES[index] and 0 or 1
        -- The engine directly: KOReader's own setters only take faces from its font folders, and say
        -- what they did in a notice over the page.
        reader.document.configurable.embedded_fonts = embedded
        reader.document:setEmbeddedFonts(embedded)
        reader.font.font_face = face
        reader.document:setFontFace(face)
        reader:handleEvent(Event:new("UpdatePos"))
        keep(reader, "font_face", "font_face", face)
        keep(reader, "embedded_fonts", "copt_embedded_fonts", embedded)
    end)
end

--- A label and one bar of choices; the current one has a box set in it. cells = { { text, family,
--- size, dead } }; on may be nil. A dead cell is grey and does nothing.
local function choices(canvas, y, id, label, cells, on, pick)
    canvas:add(48, y, Text:new{ text = label, size = 17, weight = 600, lh = 28, width = 108, lines = 2 })
    local w, h = 392, 56
    local bar = Canvas:new{ w = w, h = h }
    bar:add(0, 0, Box:new{ w = w, h = h, radius = theme.size.radius, border = theme.size.border,
        border_color = theme.color("ink") })
    local cw = (w - 3) / #cells
    for i, cell in ipairs(cells) do
        local x, selected, size = 1.5 + (i - 1) * cw, i == on, cell.size or 17
        local tap = Tap:new{ id = id .. "_" .. i, label = cell.label or cell.text, w = cw, h = h - 3,
            disabled = cell.dead, on_tap = function() pick(i) end }
        if selected then
            tap:add(4, 4, Box:new{ w = cw - 8, h = h - 11, radius = 4, border = 3, border_color = theme.color("ink") })
        end
        local lh = math.floor(size * 1.3 + 0.5)
        tap:add(4, (h - 3 - lh) / 2, Text:new{ text = cell.text, family = cell.family, size = size, lh = lh,
            weight = selected and 700 or 400, width = cw - 8, align = "center",
            color = cell.dead and theme.color("faint") or nil })
        bar:add(x, 1.5, tap)
        if i > 1 then bar:add(x, 1.5, Box:new{ w = 1, h = h - 3, fill = theme.color("ink") }) end
    end
    -- The label sits in the middle of the bar, on one line or two.
    local at = canvas.at[#canvas]
    local text = canvas[#canvas]
    at[2] = units.u(y) + math.floor((units.u(h) - text:getSize().h) / 2)
    canvas:add(160, y, bar)
end

function Type:build(canvas)
    local reader = assert(book(), "no book open")
    local bottom = self.screen_dimen.h / units.scale()
    canvas:add(48, bottom - 84, key{ id = "type_done", label = _("Done"), w = 504, h = 56, size = 19, primary = true,
        on_tap = function() self:close() end })

    if not reader.rolling then
        canvas:add(48, bottom - 156, Text:new{
            text = _("This book\226\128\153s pages are fixed, so its text cannot be changed."),
            family = "serif", italic = true, size = 19, lh = 28, width = 504, lines = 2, align = "center" })
        return
    end

    local set = reader.document.configurable
    local function pick_from(values, name, event)
        return function(i)
            if not same(set[name], values[i]) then self:apply(name, values[i], event) end
        end
    end
    local function words(a, b, c) return { { text = a }, { text = b }, { text = c } } end

    local sizes, steps = {}, {}
    for i, step in ipairs(SIZE_STEPS) do steps[i] = theme.current().size + step end
    for i, glyph in ipairs(GLYPHS) do
        sizes[i] = { text = "A", family = "serif", size = glyph, label = (_("Text size %1 of 5"):gsub("%%1", i)) }
    end
    choices(canvas, bottom - 362, "type_size", _("Size"), sizes, nearest(steps, set.font_size),
        pick_from(steps, "font_size", "SetFontSize"))

    local on = font_chosen(reader)
    choices(canvas, bottom - 294, "type_font", _("Font"), {
        { text = "Piazzolla", family = "serif", size = 18 },
        { text = "Commissioner" },
        { text = _("Book\226\128\153s own"), dead = not own_fonts(reader) },
    }, on, function(i) if i ~= on then self:setFont(i) end end)

    choices(canvas, bottom - 226, "type_spacing", _("Line spacing"), words(_("Tight"), _("Normal"), _("Open")),
        nearest(SPACING, set.line_spacing), pick_from(SPACING, "line_spacing", "SetLineSpace"))
    choices(canvas, bottom - 158, "type_margins", _("Margins"), words(_("Narrow"), _("Normal"), _("Wide")),
        nearest(MARGINS, set.h_page_margins), pick_from(MARGINS, "h_page_margins", "SetPageHorizMargins"))
end

-- The region is measured for one screen size, so a turned screen closes the sheet.
function Type:onSetDimensions()
    self:close()
end
Type.onScreenResize = Type.onSetDimensions

router.register("reader_type", function()
    local reader = assert(book(), "no book open")
    units.init(require("device").screen:getWidth(), require("device").screen:getHeight())
    local _top, bottom = overlay.edges(reader, nil, reader.rolling and ROWS or FIXED)
    -- The black Done key is large: flash it away on closing.
    return Type:new{ regions = { { dock = "bottom", edge = bottom, flash = true } } }
end)
