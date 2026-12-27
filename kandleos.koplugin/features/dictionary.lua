--- Define: the dictionary's entry on a sheet at the end of the screen away from the word, turning pages
--- when it is long. No dictionary, or no entry, is one short line.
local UIManager = require("ui/uimanager")
local Device = require("device")
local Sheet = require("kandle/ui/sheet")
local Text = require("kandle/ui/text")
local key = require("kandle/ui/key")
local pager = require("kandle/ui/pager")
local page_lines = require("kandle/ui/page_lines")
local textutil = require("kandle/textutil")
local hooks = require("kandle/hooks")
local router = require("kandle/router")
local log = require("kandle/log")
local units = require("kandle/units")
local _ = require("kandle/gettext")

local LINE, GAP, BODY = 28, 10, 184 -- units: a line, between paragraphs, a page of them
local CHARS = 8000 -- of one entry; the longest in a 1913 Webster run to tens of pages
local NUMBER = 28

local PARTS = {
    ["noun"] = true, ["verb"] = true, ["adjective"] = true, ["adverb"] = true, ["pronoun"] = true,
    ["preposition"] = true, ["conjunction"] = true, ["interjection"] = true,
    ["n."] = true, ["v."] = true, ["a."] = true, ["adj."] = true, ["adv."] = true, ["prep."] = true,
    ["conj."] = true, ["interj."] = true, ["pron."] = true, ["v. t."] = true, ["v. i."] = true,
}

local function safe(fn)
    return function(...) log.try("define", fn, ...) end
end

local function plain(result)
    local text = result.definition or ""
    if result.is_html then
        text = text:gsub("<style.-</style>", ""):gsub("[\r\n]+", " ")
            :gsub("<[bB][rR]%s*/?>", "\n"):gsub("</[pP]>", "\n"):gsub("</[dD][iI][vV]>", "\n")
            :gsub("<[lL][iI][^>]*>", "\n"):gsub("</[hH]%d>", "\n"):gsub("<[^>]*>", "")
        text = require("util").htmlEntitiesToUtf8(text):gsub("\194\160", " ")
    end
    if #text > CHARS then
        text = text:sub(1, CHARS):gsub("[\128-\191]*$", ""):gsub("[\194-\244]$", "")
        text = text:gsub("%s+%S*$", "") .. "\226\128\166"
    end
    return text
end

local function measure(s)
    local probe = Text:new{ text = s, family = "serif", size = 19 }
    local w = probe.natural / units.scale()
    probe:free()
    return w
end

--- One result as its part of speech and pages of lines: { { text, number, gap }, ... }.
local function layout(result)
    local part
    local pages, page, height = {}, {}, 0
    for raw in (plain(result) .. "\n"):gmatch("(.-)\n") do
        local paragraph = raw:gsub("%s+", " "):match("^%s*(.-)%s*$")
        if not part and #page == 0 and #pages == 0 and PARTS[paragraph:lower()] then
            part = paragraph
        elseif paragraph ~= "" then
            local number, rest = paragraph:match("^(%d%d?)[%.%)]?%s+(.*)$")
            local lines = textutil.wrap(rest or paragraph, measure, number and 504 - NUMBER or 504)
            for i, line in ipairs(lines) do
                local gap = i == 1 and #page > 0 and GAP or 0
                if height + gap + LINE > BODY and #page > 0 then
                    pages[#pages + 1], page, height, gap = page, {}, 0, 0
                end
                page[#page + 1] = { text = line, number = i == 1 and number or nil, indent = number and NUMBER or 0,
                                    gap = gap }
                height = height + gap + LINE
            end
        end
    end
    if #page > 0 then pages[#pages + 1] = page end
    return part, pages
end

local function installed(dictionary)
    local util = require("util")
    local lfs = require("libs/libkoreader-lfs")
    for _i, dir in ipairs({ dictionary.data_dir, dictionary.data_dir .. "_ext" }) do
        if lfs.attributes(dir, "mode") == "directory" and not util.isEmptyDir(dir) then return true end
    end
    return false
end

--- What the sheet shows, page by page.
local function content(dictionary, word, results)
    if not installed(dictionary) then
        return { { word = word, line = _("No dictionary installed.") } }
    end
    local pages = {}
    for _i, result in ipairs(results) do
        if not result.no_result then
            local part, list = layout(result)
            for _j, lines in ipairs(list) do
                pages[#pages + 1] = { word = result.word or word, part = part, lines = lines, source = result.dict }
            end
        end
    end
    if #pages == 0 then return { { word = word, line = _("No definition found.") } } end
    return pages
end

local function height_of(page)
    if page.line then return LINE end
    local h = 0
    for _i, line in ipairs(page.lines) do h = h + line.gap + LINE end
    return h
end

local Define = Sheet:extend{}

function Define:build(canvas)
    local pages = self.params.pages
    local page = pages[self.page]
    local x = (canvas.w - 504) / 2
    local top = self.dock == "top" and 0 or self.edge + 6
    local close_y = (self.dock == "top" and self.edge or canvas.h) - Sheet.KEY_GAP - 56
    local word = Text:new{ text = page.word, family = "serif", italic = true, weight = 500, size = 30, lh = 48 }
    local word_w = word.natural / units.scale()
    if word_w > 504 then
        word = Text:new{ text = page.word, family = "serif", italic = true, weight = 500, size = 30, lh = 48, width = 504 }
        word_w = 504
    end
    canvas:add(x, top + 16, word)
    if page.part and word_w < 360 then
        local part = Text:new{ text = page.part, family = "serif", italic = true, size = 19, lh = 48,
            color = require("kandle/theme").color("soft") }
        canvas:add(x + word_w + 16, top + 16 + (word.baseline - part.baseline) / units.scale(), part)
    end
    local y = top + 76
    if page.line then
        canvas:add(x, y, Text:new{ text = page.line, family = "serif", size = 19, lh = LINE, width = 504 })
    else
        for _i, line in ipairs(page.lines) do
            y = y + line.gap
            if line.number then
                canvas:add(x, y, Text:new{ text = line.number, family = "serif", size = 19, lh = LINE })
            end
            canvas:add(x + line.indent, y, Text:new{ text = line.text, family = "serif", size = 19, lh = LINE,
                width = 504 - line.indent })
            y = y + LINE
        end
    end
    if page.source then
        canvas:add(x, close_y - (#pages > 1 and 50 or 40), Text:new{ text = page.source, size = 15, lh = 20,
            width = #pages > 1 and 264 or 504, color = require("kandle/theme").color("soft") })
    end
    if #pages > 1 then
        canvas:add(x + 284, close_y - 64, pager{ page = self.page, pages = #pages, w = 220,
            on_page = safe(function(n)
                self.page = n
                self:rebuild()
            end) })
    end
    canvas:add(x, close_y, key{ id = "define_close", label = _("Close"), w = 504, h = 56, size = 19, primary = true,
        on_tap = safe(function() self:close() end) })
end

--- As DictQuickLookup:onClose: the word stays marked a moment, then the caller is told.
function Define:onCloseWidget()
    Sheet.onCloseWidget(self)
    local highlight = self.params.highlight
    if highlight then
        log.try("define unmark", function()
            local clear_id = highlight:getClearId()
            UIManager:scheduleIn(G_defaults:readSetting("DELAY_CLEAR_HIGHLIGHT_S"), safe(function()
                highlight:clear(clear_id)
            end))
        end)
    end
    if self.params.closed then log.try("define closed", self.params.closed) end
end

function Define:onSetDimensions() self:close() end
Define.onScreenResize = Define.onSetDimensions

router.register("reader_define", function(params)
    local screen = Device.screen
    units.init(screen:getWidth(), screen:getHeight())
    local scale, h = units.scale(), screen:getHeight()

    local tallest, paged = 0, #params.pages > 1
    for _i, page in ipairs(params.pages) do
        tallest = math.max(tallest, height_of(page))
    end
    local sheet_h = 76 + tallest + (params.pages[1].line and 24 + 72 or (paged and 148 or 136))
        + Sheet.KEY_GAP - 16

    -- The word in the lower half: the sheet goes to the top, and the other way round.
    local top, bottom
    for _i, box in ipairs(params.boxes or {}) do
        top = math.min(top or box.y, box.y)
        bottom = math.max(bottom or box.y + box.h, box.y + box.h)
    end
    local dock = top and (top + bottom) / 2 < h / 2 and "bottom" or "top"

    local lines = page_lines.get(params.reader)
    local edge
    if dock == "top" then
        edge = math.min(h, page_lines.clear_of(lines, units.u(sheet_h), 1)) / scale
    else
        edge = math.max(0, page_lines.clear_of(lines, h - units.u(sheet_h + 6), -1)) / scale
    end
    local sheet = Define:extend{ page = 1 }
    return sheet:new{ dock = dock, edge = edge, params = params }
end)

hooks.set("define", function(dictionary, word, results, boxes, _link, close_callback)
    if dictionary.is_wiki or not results or not results[1] or not dictionary.ui.document then return end
    dictionary:dismissLookupInfo()
    if results.lookup_cancelled and results[1].no_result then
        if dictionary.highlight then dictionary.highlight:clear() end
        if close_callback then close_callback() end
        return true
    end
    local shown = router.open("reader_define", {
        reader = dictionary.ui, pages = content(dictionary, word, results), boxes = boxes,
        highlight = dictionary.highlight, closed = close_callback,
    })
    return shown ~= nil
end)
