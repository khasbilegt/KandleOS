--- The open book's bookmarks, highlights and notes, four a page. A tap goes there; holding one offers
--- to remove it.
local UIManager = require("ui/uimanager")
local Screen = require("kandle/ui/screen")
local Sheet = require("kandle/ui/sheet")
local Text = require("kandle/ui/text")
local key = require("kandle/ui/key")
local pager = require("kandle/ui/pager")
local rule = require("kandle/ui/rule")
local screen_head = require("kandle/ui/screen_head")
local passage_row = require("kandle/ui/passage_row")
local format = require("kandle/format")
local router = require("kandle/router")
local log = require("kandle/log")
local _ = require("kandle/gettext")

local PER_PAGE = 4

local function book()
    return require("apps/reader/readerui").instance
end

local function safe(fn)
    return function(...) log.try("bookmarks", fn, ...) end
end

--- The first words of a bookmarked page. KOReader only keeps "in <chapter>" for one.
local function page_passage(reader, item, page)
    local ok, text = log.try("bookmark passage", function()
        local document = reader.document
        if reader.rolling then
            if page < document:getPageCount() then
                return document:getTextFromXPointers(item.page, document:getPageXPointer(page + 1))
            end
            return document:getTextFromXPointer(item.page)
        end
        local words = {}
        for _i, line in ipairs(document:getPageText(page) or {}) do
            for _j, word in ipairs(line) do words[#words + 1] = word.word end
        end
        return table.concat(words, " ")
    end)
    local passage = ok and format.passage(text)
    if passage then return passage .. "\226\128\166" end
end

local Confirm = Sheet:extend{}

-- The heading's ground, the keys and the gap under them.
local CONFIRM_H = 76 + 56 + Sheet.KEY_GAP

function Confirm:build(canvas)
    -- At the screen's end, however high the ground begins; in the middle of a turned screen.
    local top, x = canvas.h - CONFIRM_H, (canvas.w - 504) / 2
    canvas:add(x, top + 18, Text:new{ text = self.params.question, family = "serif", italic = true, weight = 500,
        size = 22, lh = 48, width = 504, align = "center" })
    canvas:add(x, top + 76, key{ id = "remove_yes", label = _("Remove"), w = 244, h = 56, size = 19,
        on_tap = safe(function()
            self:close()
            self.params.remove()
        end) })
    canvas:add(x + 260, top + 76, key{ id = "remove_cancel", label = _("Cancel"), w = 244, h = 56, size = 19, primary = true,
        on_tap = safe(function() self:close() end) })
end

--- params: question, remove(), edge (units, optional: the ground starts no lower than this, to cover a
--- sheet that is under it), lines (optional: the lines of the page under it, of which it cuts none).
router.register("reader_bookmark_remove", function(params)
    local Device = require("device")
    local units = require("kandle/units")
    units.init(Device.screen:getWidth(), Device.screen:getHeight())
    local edge = Device.screen:getHeight() / units.scale() - CONFIRM_H
    if params.lines then
        edge = require("kandle/ui/page_lines").clear_of(params.lines, units.u(edge), -1) / units.scale()
    end
    return Confirm:new{ dock = "bottom", edge = math.min(edge, params.edge or edge), params = params }
end)

local Bookmarks = Screen:extend{}

function Bookmarks:init()
    assert(book(), "no book open")
    self.page = 1
    Screen.init(self)
end

function Bookmarks:list()
    local reader = book()
    return reader and reader.annotation.annotations or {}
end

function Bookmarks:go(item)
    router.clear()
    UIManager:nextTick(safe(function()
        local reader = book()
        if not reader then return end
        reader.link:addCurrentLocationToStack() -- so "back" returns
        reader.bookmark:gotoBookmark(item.page, item.pos0)
    end))
end

--- Removes the entry itself, wherever it now is in the list.
function Bookmarks:remove(item)
    local reader = book()
    if not reader then return end
    for index, other in ipairs(reader.annotation.annotations) do
        if other == item then
            if item.drawer then
                reader.highlight:deleteHighlight(index)
            else
                reader.bookmark:removeItemByIndex(index)
                reader:handleEvent(require("ui/event"):new("AnnotationsModified", { item, index_modified = -index }))
            end
            break
        end
    end
    reader.bookmark:setDogearVisibility(reader.bookmark:getCurrentPageNumber())
    self:rebuild()
end

function Bookmarks:ask(item)
    local question = item.note and _("Remove this note and its highlight?")
        or item.drawer and _("Remove this highlight?") or _("Remove this bookmark?")
    router.open("reader_bookmark_remove", { question = question, remove = function() self:remove(item) end })
end

--- Adds the entry's row at y and returns its height.
function Bookmarks:row(reader, canvas, y, index, item)
    local page = reader.rolling and reader.document:getPageFromXPointer(item.page) or item.page
    local text, italic
    if item.note then
        text, italic = item.note:gsub("%*%*", ""), true -- an answer's marks for bold
    elseif item.drawer and (item.text or "") ~= "" then
        text = "\226\128\156" .. item.text .. "\226\128\157"
    else
        -- No text on the page: KOReader's own "in <chapter>" would only say the chapter twice.
        text = page_passage(reader, item, page)
    end
    local row = passage_row{
        id = "bookmark_" .. index,
        chapter = format.chapter(item.chapter, _),
        page = reader.annotation:getPageRef(item.page, page) or page,
        text = text, italic = italic,
        on_tap = safe(function() self:go(item) end),
        on_hold = safe(function() self:ask(item) end),
    }
    canvas:add(48, y, row)
    return row.h
end

function Bookmarks:build(canvas)
    screen_head(canvas, _("Bookmarks"), { on_back = safe(function() router.back(self) end) })
    local reader, list = book(), self:list()
    if not reader then return end
    if #list == 0 then
        canvas:add(48, 96, Text:new{ text = _("No bookmarks in this book yet."), family = "serif", size = 19, lh = 28,
            width = 504, lines = 2 })
        return
    end
    local pages = math.ceil(#list / PER_PAGE)
    self.page = math.max(1, math.min(self.page, pages))
    local y = 84
    for slot = 1, PER_PAGE do
        local index = (self.page - 1) * PER_PAGE + slot
        if not list[index] then break end
        y = y + self:row(reader, canvas, y, index, list[index])
    end
    canvas:add(48, 690, Text:new{ text = _("Hold an entry to remove it."), family = "serif", italic = true, size = 15,
        lh = 20, width = 504, align = "center" })
    canvas:add(48, 720, rule(504))
    canvas:add(48, 732, pager{ page = self.page, pages = pages, on_page = safe(function(n)
        self.page = n
        self:rebuild()
    end) })
end

function Bookmarks:onPage(step)
    local page = math.max(1, math.min(math.ceil(#self:list() / PER_PAGE), self.page + step))
    if page == self.page then return end
    self.page = page
    self:rebuild()
end

router.register("reader_bookmarks", function(params) return Bookmarks:new{ params = params } end)
