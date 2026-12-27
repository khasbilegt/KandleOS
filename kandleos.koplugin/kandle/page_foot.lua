--- The reading page of the design (design/lib/kandle.py: page_text, page_foot): its settings per theme,
--- which of them the reader has changed for a book, and what we draw over the page: the foot and the
--- bookmark mark. No KOReader module is required at the top, so that the specs can load it.
local foot = {}

--- DocSettings key: { applied = { key = value }, chosen = { key = true } }.
foot.RECORD = "kandleos_page"
--- Seconds of waiting before "Preparing the book" shows.
foot.PREPARING_AFTER = 2
--- Font files we give to crengine.
foot.FONT_FILES = {
    "Piazzolla-Regular", "Piazzolla-Italic", "Piazzolla-Medium", "Piazzolla-MediumItalic", "Piazzolla-Bold",
    "Commissioner-Regular", "Commissioner-Medium", "Commissioner-SemiBold", "Commissioner-Bold",
}

local FAMILY = { serif = "Piazzolla", sans = "Commissioner" }
local MARGIN, TOP, BOTTOM = 48, 44, 50 -- units; BOTTOM leaves 22 lines of 32 and stays above the foot
local SOFT, INK = 0x33, 0x00

--- KOReader's settings for a theme (theme.list entry). font_size and margins are its unscaled units,
--- which on a 600 wide canvas are the design's.
function foot.settings(theme)
    return {
        font_face = FAMILY[theme.family] or FAMILY.serif,
        font_size = theme.size,
        font_base_weight = (theme.weight - 400) / 100,
        h_page_margins = { MARGIN, MARGIN },
        t_page_margin = TOP,
        b_page_margin = BOTTOM,
        -- Publisher fonts off: the page is set in ours.
        embedded_fonts = 0,
    }
end

local function same(a, b)
    if type(a) == "table" and type(b) == "table" then return a[1] == b[1] and a[2] == b[2] end
    return a == b
end

--- What to set, leaving what the reader chose for this book alone.
--- current: the values the book has now; stock: what KOReader would give a new book; record: what we set
--- before (or nil); ours: the theme's values. Keys of `ours` that are in `current` are decided.
--- A value is the reader's when it is neither what we set last nor, never having set it, the stock one.
--- Returns the values to set and the new record.
function foot.decide(current, stock, record, ours)
    local set = {}
    local out = { applied = {}, chosen = {} }
    for key, value in pairs(record and record.applied or {}) do out.applied[key] = value end
    for key, value in pairs(record and record.chosen or {}) do out.chosen[key] = value end
    for key, value in pairs(ours) do
        local now = current[key]
        if not out.chosen[key] then
            local before = out.applied[key]
            if before == nil then before = stock[key] end
            if now == nil or same(now, before) or same(now, value) then
                set[key], out.applied[key] = value, value
            else
                out.chosen[key] = true
            end
        end
    end
    return set, out
end

--- Our rules over KOReader's stylesheet and, with !important, over the publisher's. Kept: italics, bold,
--- headings and their sizes, lists, quotes, pictures, indents, centred and spaced paragraphs.
function foot.css(theme, ratio)
    -- crengine counts whole pixels: the caller gives line pixels over font pixels.
    local lh = ("%.3f"):format(ratio or theme.lh / theme.size)
    return table.concat({
        -- The margins are the page's own: publishers' body margins (often 10%) would add to them.
        "body { margin: 0 !important; padding: 0 !important; text-align: justify !important; }",
        -- The design's line grid.
        "body, div, p, li, blockquote, dd, dt { line-height: " .. lh .. " !important; }",
        -- A book's paragraphs are not spaced. The indent is only offered: a publisher's own, which may hang
        -- a list or keep verse flush, wins.
        "p { margin-top: 0 !important; margin-bottom: 0 !important; text-indent: 1.4em; }",
        "body > p:first-child, h1 + p, h2 + p, h3 + p, h4 + p, hr + p { text-indent: 0 !important; }",
        -- What says something with its place or its space stays.
        'p[class*="center"], p[align="center"], p[style*="center"] { text-indent: 0 !important; }',
        'p[class*="break"], p[class*="space"] { margin-top: 1em !important; }',
        -- A link is underlined ink, never blue: blue is grey on this screen and all but gone on Night.
        "a { color: black !important; }",
    }, "\n") .. "\n"
end

-- Drawing ---------------------------------------------------------------------------------------------

local Foot = {}
Foot.__index = Foot

--- A view module of ReaderView, painted after the page.
function foot.new()
    return setmetatable({}, Foot)
end

local function grey(v) return require("ffi/blitbuffer").Color8(v) end

--- Night is white on black. KOReader's night mode inverts the screen by itself. Only for books whose
--- text we set: PDFs and comics stay as printed.
function foot.inverted()
    return require("kandle/theme").current().id == "night" and not G_reader_settings:isTrue("night_mode")
end

function foot.height() return require("kandle/units").u(800 - 764) end

--- The title's face in the foot: italic serif, upright in a theme set in sans (Modern).
function foot.titleStyle(theme)
    if theme.family == "sans" then return "sans", false end
    return "serif", true
end

local function text(s, family, italic, width)
    local Text = require("kandle/ui/text")
    return Text:new{ text = s, family = family, italic = italic, size = 15, lh = 20, width = width, color = grey(SOFT) }
end

--- Title (or a line in its place) at the left, page at the right, in a w x h screen. Returns the widgets,
--- kept in `cache` until the words change.
function foot.paintFoot(cache, bb, x, y, w, h, left, right)
    local units = require("kandle/units")
    local key = table.concat({ left or "", right or "", w, require("kandle/theme").current().id }, "\0")
    if cache.key ~= key then
        foot.freeFoot(cache)
        cache.right = right and text(right, "sans") or nil
        local taken = cache.right and cache.right:getSize().w / units.scale() + 16 or 0
        local family, italic = foot.titleStyle(require("kandle/theme").current())
        cache.left = left and left ~= "" and text(left, family, italic, w / units.scale() - 96 - taken) or nil
        cache.key = key
    end
    local margin, top = units.u(MARGIN), y + h - foot.height()
    if cache.left then cache.left:paintTo(bb, x + margin, top) end
    if cache.right then cache.right:paintTo(bb, x + w - margin - cache.right:getSize().w, top) end
end

function foot.freeFoot(cache)
    if cache.left then cache.left:free() end
    if cache.right then cache.right:free() end
    cache.left, cache.right, cache.key = nil, nil, nil
end

--- The design's filled bookmark, in the corner above the text. Its rectangle on screen.
function foot.markRect()
    local units = require("kandle/units")
    local size = units.u(24)
    local Geom = require("ui/geometry")
    return Geom:new{ x = require("device").screen:getWidth() - units.u(MARGIN) - size, y = units.u(10), w = size, h = size }
end

function foot.paintMark(bb, x, y)
    local mask = require("kandle/icons").mask("marked", 24)
    if not mask then return end
    local rect = foot.markRect()
    bb:colorblitFrom(mask, x + rect.x, y + rect.y, 0, 0, rect.w, rect.h, grey(INK))
end

--- The band of the foot painted straight onto the screen, for while a book is being prepared and
--- UIManager does not run.
function foot.paintWaiting(line)
    local units = require("kandle/units")
    local Screen = require("device").screen
    local w, h = Screen:getWidth(), Screen:getHeight()
    local band = units.u(44)
    Screen.bb:paintRect(0, h - band, w, band, grey(0xff))
    local cache = {}
    foot.paintFoot(cache, Screen.bb, 0, 0, w, h, line)
    foot.freeFoot(cache)
    if foot.inverted() then Screen.bb:invertRect(0, h - band, w, band) end
    Screen:refreshUI(0, h - band, w, band)
end

local function page_number(ui)
    local page = ui:getCurrentPage()
    if ui.pagemap and ui.pagemap:wantsPageLabels() then return tostring(ui.pagemap:getCurrentPageLabel(true)) end
    if ui.document:hasHiddenFlows() then return tostring(ui.document:getPageNumberInFlow(page)) end
    return tostring(page)
end

--- Is the bottom of the screen free? An EPUB's margin is ours; a fixed page must not be covered.
local function room(view, ui)
    if ui.rolling then return view.view_mode == "page" end
    if view.page_scroll then return false end
    local offset, area = view.state.offset, view.visible_area
    return offset.y + area.h <= view.dimen.h - foot.height()
end

function Foot:paintFoot(bb, x, y)
    local view, ui = self.view, self.ui
    if not ui.doc_props or not room(view, ui) then return end
    local title = ui.doc_props.display_title
    if self.end_page then
        if self.end_page == ui:getCurrentPage() then
            title = require("kandle/gettext")("End of the book")
        else
            self.end_page = nil
        end
    end
    -- While KOReader renders a long book in parts, its page numbers are those of the old rendering.
    local number = not (ui.rolling and ui.rolling.rendering_state) and page_number(ui) or nil
    foot.paintFoot(self, bb, x, y, view.dimen.w, view.dimen.h, title, number)
end

function Foot:paintTo(bb, x, y)
    local ok, err = pcall(self.paintFoot, self, bb, x, y)
    if not ok then require("kandle/log").err("page foot failed:", err) end
    -- Over the page, the highlights and the foot: all of it turns.
    if self.ui.rolling and foot.inverted() then bb:invertRect(x, y, self.view.dimen.w, self.view.dimen.h) end
end

return foot
