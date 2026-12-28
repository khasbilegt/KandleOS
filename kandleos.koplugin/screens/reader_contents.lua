--- A book's contents (design/png/Contents.png): chapters with their pages, nested ones set in, the
--- current one marked. A tap goes there. Opened by the Contents key of the reader controls.
local Event = require("ui/event")
local Screen = require("kandle/ui/screen")
local Text = require("kandle/ui/text")
local key = require("kandle/ui/key")
local rule = require("kandle/ui/rule")
local pager = require("kandle/ui/pager")
local contents_row = require("kandle/ui/contents_row")
local format = require("kandle/format")
local router = require("kandle/router")
local log = require("kandle/log")
local units = require("kandle/units")
local _ = require("kandle/gettext")

local ROWS_Y = 84
local INDENT, MAX_INDENT = 24, 4 -- deeper levels stay at the fourth

local function book()
    return require("apps/reader/readerui").instance
end

local Contents = Screen:extend{}

function Contents:go(item)
    router.back(self)
    local reader = book()
    if not reader then return end
    -- Never router.fail over a book: supervised, that restarts.
    log.try("contents", function()
        reader.link:addCurrentLocationToStack() -- as KOReader's own contents, so "back" returns
        if item.xpointer then
            reader:handleEvent(Event:new("GotoXPointer", item.xpointer))
        else
            reader:handleEvent(Event:new("GotoPage", item.page))
        end
    end)
end

--- The chapter's number, if its title has one, and what to call it beside that number.
local function split(title)
    local whole = format.chapter(title) -- untranslated: "Chapter 58, Shade"
    if not whole then return nil, "\u{2013}" end
    local number, name = whole:match("^Chapter (%d+), (.+)$")
    if number then return number, name end
    return nil, format.chapter(title, _)
end

function Contents:rowOptions(index)
    local item = self.toc[index]
    local number, title = split(item.title)
    return {
        id = "contents_" .. index, number = number, title = title, page = item.page,
        current = index == self.current, number_w = self.number_w,
        indent = INDENT * (math.max(1, math.min(item.depth or 1, MAX_INDENT)) - 1),
        on_tap = function() self:go(item) end,
    }
end

--- The first entry of each page: rows are one to three lines high.
function Contents:paginate()
    local Device = require("device")
    units.init(Device.screen:getWidth(), Device.screen:getHeight())
    local room = Device.screen:getHeight() / units.scale() - 80 - ROWS_Y -- the rule and the pager below
    local starts, used = { 1 }, 0
    for i = 1, #self.toc do
        local o = self:rowOptions(i)
        o.measure = true
        local h = contents_row(o).h
        if used > 0 and used + h > room then
            starts[#starts + 1], used = i, 0
        end
        used = used + h
    end
    return starts
end

function Contents:build(canvas)
    canvas:add(48, 11, key{ id = "contents_back", label = _("Back"), w = 132, lead = "back",
        on_tap = function() router.back(self) end })
    canvas:add(192, 11, Text:new{ text = _("Contents"), family = "serif", italic = true, size = 22, weight = 500,
        lh = 48, width = 216, align = "center" })
    canvas:add(48, 71, rule(504))

    if #self.toc == 0 then
        canvas:add(48, 296, Text:new{ text = _("This book has no contents."), family = "serif", italic = true,
            size = 19, lh = 28, width = 504, lines = 3, align = "center" })
        return
    end
    local y = ROWS_Y
    for index = self.starts[self.page], (self.starts[self.page + 1] or #self.toc + 1) - 1 do
        local row = contents_row(self:rowOptions(index))
        canvas:add(48, y, row)
        y = y + row.h
    end
    if self.pages > 1 then
        canvas:add(48, self:height() - 80, rule(504))
        canvas:add(48, self:height() - 68, pager{ page = self.page, pages = self.pages,
            on_page = function(n) self:turnTo(n) end })
    end
end

function Contents:turnTo(page)
    page = math.max(1, math.min(self.pages, page))
    if page == self.page then return end
    self.page = page
    self:rebuild()
end

function Contents:onPage(step) self:turnTo(self.page + step) end

function Contents:init()
    local reader = assert(book(), "no book open")
    local toc = reader.toc
    toc:fillToc()
    self.toc = toc.toc
    self.current = toc:getTocIndexByPage(reader.rolling and reader.document:getXPointer() or reader:getCurrentPage())
    -- A column for numbers only in a book that numbers its chapters.
    self.number_w = 0
    for _i, item in ipairs(self.toc) do
        if split(item.title) then
            self.number_w = 40
            break
        end
    end
    -- Opens on the page with the current chapter.
    self.starts = #self.toc > 0 and self:paginate() or {}
    self.pages, self.page = math.max(1, #self.starts), 1
    for i, first in ipairs(self.starts) do
        if first <= (self.current or 1) then self.page = i end
    end
    Screen.init(self)
end

router.register("reader_contents", function() return Contents:new{} end)
