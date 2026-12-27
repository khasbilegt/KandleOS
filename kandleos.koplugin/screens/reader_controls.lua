--- The controls over a book (design/png/Reader.png, its top since made lower): back to Home, the title and the page's bookmark on top;
--- where you are, the scrubber and four keys below. Opened by features/reader_controls.lua.
--- params.on_error(): a key failed; the sheet is already closed.
local UIManager = require("ui/uimanager")
local Event = require("ui/event")
local Sheet = require("kandle/ui/sheet")
local Text = require("kandle/ui/text")
local key = require("kandle/ui/key")
local segmented = require("kandle/ui/segmented")
local scrubber = require("kandle/ui/scrubber")
local overlay = require("kandle/ui/reader_overlay")
local units = require("kandle/units")
local format = require("kandle/format")
local log = require("kandle/log")
local router = require("kandle/router")
local theme = require("kandle/theme")
local _ = require("kandle/gettext")

local MIN_PAGES_READ = 5 -- as in kandle/snapshot
local TOP, PANEL = 70, 212 -- the least top ground, and the height of the design's bottom one
local KEY, PAD = theme.size.key, 8 -- a key of the top bar, square, and the space around it that takes the tap too
local BACK = 56 -- what the key back from a jump adds to the bottom ground

local function book()
    return require("apps/reader/readerui").instance
end

--- Seconds per page, only when reading statistics have seen enough of this book.
local function pace(reader)
    local stats = reader.statistics
    if not stats or not stats.settings or not stats.settings.is_enabled then return end
    local avg = stats.avg_time
    if not avg or avg ~= avg or avg <= 0 or (stats.book_read_pages or 0) < MIN_PAGES_READ then return end
    return avg
end

--- The page "back" would go to, after a link, the contents, a search or the scrubber, and where its
--- place is in KOReader's location stack.
local function came_from(reader)
    local stack = reader.link and reader.link.location_stack
    local page = reader:getCurrentPage()
    for i = #(stack or {}), 1, -1 do
        local at = stack[i]
        local from
        if reader.rolling then
            from = at.xpointer and reader.document:getPageFromXPointer(at.xpointer)
        else
            from = at[1] and at[1].page
        end
        if from and from ~= page then return from, i end
    end
end

local function panel_height(reader)
    return came_from(reader) and PANEL + BACK or PANEL
end

local function phrase(template, value)
    return (template:gsub("%%1", function() return value end))
end

local function chapter_time(seconds)
    if not seconds or seconds < 60 then return end
    local minutes = math.floor(seconds / 60 + 0.5)
    if minutes < 55 then return phrase(_("%1 min left in chapter"), tostring(minutes)) end
    return phrase(_("%1 left in chapter"), (format.time_left(seconds, _):gsub("^%l", string.upper)))
end

local function book_time(seconds)
    local left = format.time_left(seconds, _)
    if left then return phrase(_("%1 left in book"), (left:gsub("^%l", string.upper))) end
end

--- Where the dots go, as fractions of the bar: every chapter, or every 20th past 30, and the end.
local function chapter_ticks(starts, pages)
    local ticks, step = {}, #starts > 30 and 20 or 1
    for i = step, #starts, step do
        if starts[i] > 1 then ticks[#ticks + 1] = (starts[i] - 1) / (pages - 1) end
    end
    if #starts > 0 then
        -- A chapter that starts next to the end would double the end's mark.
        if ticks[#ticks] and ticks[#ticks] > 0.97 then ticks[#ticks] = nil end
        ticks[#ticks + 1] = 1
    end
    return ticks
end

--- Everything the sheet shows. Fields that are not known are left nil.
local function state(reader)
    local document, toc = reader.document, reader.toc
    local page, pages = reader:getCurrentPage(), document:getPageCount()
    local starts = toc:getTocTicksFlattened()
    local s = {
        title = reader.doc_props.display_title,
        marked = reader.bookmark:isPageBookmarked(),
        from = came_from(reader),
        page = page,
        pages = pages,
        fraction = pages > 1 and (page - 1) / (pages - 1) or 0,
        ticks = pages > 1 and chapter_ticks(starts, pages) or {},
    }
    if #starts > 0 then
        s.chapter = format.chapter(toc:getTocTitleByPage(reader.rolling and document:getXPointer() or page), _)
    end
    local seconds = pace(reader)
    if seconds then
        local left = document:getTotalPagesLeft(page)
        s.book_time = book_time(seconds * left)
        -- The last chapter has no next one: it ends with the book.
        if s.chapter then s.chapter_time = chapter_time(seconds * (toc:getChapterPagesLeft(page, true) or left)) end
    end
    return s
end

local Controls = Sheet:extend{ top_rule = 2 * PAD + KEY, pull_down = true }
Controls.paintTo = overlay.paint

local function sans(text, width)
    return Text:new{ text = text, size = 17, lh = 22, width = width }
end

function Controls:broken(err)
    log.err("reader controls:", err)
    self:close()
    if self.params.on_error then self.params.on_error() end
end

--- A key's action. An error must not reach router.fail: supervised, that restarts the device's reader.
function Controls:guard(fn)
    return function(...)
        local ok, err = log.try("reader key", fn, ...)
        if not ok then self:broken(err) end
    end
end

--- Closes the sheet, then runs fn(reader) outside the tap that asked for it.
function Controls:after(fn)
    return self:guard(function()
        self:close()
        UIManager:nextTick(function()
            local reader = book()
            if not reader then return end
            local ok, err = log.try("reader key", fn, reader)
            if not ok then self:broken(err) end
        end)
    end)
end

function Controls:goTo(fraction)
    local reader = book()
    if not reader then return end
    local pages = reader.document:getPageCount()
    local page = math.floor(fraction * (pages - 1) + 0.5) + 1
    if page ~= reader:getCurrentPage() then
        reader.link:addCurrentLocationToStack() -- as KOReader's own "go to", so "back" returns
        reader:handleEvent(Event:new("GotoPage", page))
    end
    -- Another page has its lines elsewhere. The page repaints under us.
    self.remeasure = function() return overlay.edges(reader, TOP, panel_height(reader)) end
    self:rebuild()
end

function Controls:toggleBookmark()
    local reader = book()
    if not reader then return end
    -- KOReader may then ask for a note, in a dialog that would open under this sheet.
    if G_reader_settings:isTrue("bookmark_prompt") then self:close() end
    reader.bookmark:onToggleBookmark()
    if UIManager:isWidgetShown(self) then self:rebuild(nil, 1) end
end

function Controls:buildTop(canvas, s)
    canvas:add(48 - PAD, 0, key{ id = "reader_leave", label = _("Home"), w = KEY, h = KEY, pad = PAD, lead = "back",
        icon_only = true,
        on_tap = self:after(function(reader) reader:onHome() end) })
    -- One line; a longer title is set smaller on two, in the same height.
    local x, width = 48 + KEY + 12, 504 - 2 * (KEY + 12)
    local function title(size, lines, w, text)
        return Text:new{ text = text or s.title, family = "serif", italic = true, size = size, weight = 500,
            lh = size == 21 and KEY or KEY / 2, lines = lines, width = w, align = "center" }
    end
    if title(21, 1):units() <= width then
        canvas:add(x, PAD, title(21, 1, width))
    else
        -- Two lines of about one length, where that leaves nothing for a third.
        local half = title(17, 1):units() / 2 + 32
        -- No narrower than its longest word, which would be cut in two.
        for word in tostring(s.title):gmatch("%S+") do
            half = math.max(half, (title(17, 1, nil, word):units()) + 1)
        end
        if half < width and title(17, 3, half):lineCount() <= 2 then x, width = x + (width - half) / 2, half end
        canvas:add(x, PAD, title(17, 2, width))
    end
    canvas:add(552 - KEY - PAD, 0, key{ id = "reader_bookmark", w = KEY, h = KEY, pad = PAD, lead = s.marked and "marked" or "mark", icon_only = true,
        label = s.marked and _("Remove bookmark") or _("Bookmark this page"),
        on_tap = self:guard(function() self:toggleBookmark() end) })
end

--- Placed from the bottom of the screen, so the keys stay put whatever line the ground starts on.
function Controls:buildPanel(canvas, s)
    local bottom = self:height()
    local page = sans(phrase(_("Page %1 of %2"):gsub("%%2", tostring(s.pages)), tostring(s.page)))
    local page_w = page:units()
    local page_y = bottom - 197
    if s.from then
        canvas:add(48, page_y - BACK, key{ id = "reader_return", w = 240, lead = "back",
            label = phrase(_("Back to page %1"), tostring(s.from)),
            on_tap = self:after(function(reader)
                -- A jump to the page already open also left a place. KOReader passes over only one.
                local _page, index = came_from(reader)
                local stack = reader.link.location_stack
                while index and #stack > index do table.remove(stack) end
                reader.link:onGoBackLink()
            end) })
    end
    if s.chapter then
        local chapter = Text:new{ text = s.chapter, family = "serif", italic = true, size = 19, lh = 24,
            width = 504 - page_w - 16 }
        canvas:add(48, page_y, chapter)
        canvas:add(552 - page_w, page_y + (chapter.baseline - page.baseline) / units.scale(), page)
    else
        canvas:add(552 - page_w, page_y, page)
    end
    canvas:add(36, bottom - 170, scrubber{ id = "reader_scrubber", w = 528, fraction = s.fraction, ticks = s.ticks,
        window = self, on_change = self:guard(function(f) self:goTo(f) end) })

    local left = s.chapter_time and sans(s.chapter_time)
    local right = s.book_time and sans(s.book_time)
    if left and right and left:units() + right:units() > 488 then
        left, right = sans(s.chapter_time, 244), sans(s.book_time, 244)
    end
    if left then canvas:add(48, bottom - 120, left) end
    if right then canvas:add(552 - right:units(), bottom - 120, right) end

    -- A screen of that name wins; without one, KOReader's own.
    local function screen_or(name, fallback)
        return self:after(function(reader)
            if not (router.registered(name) and router.open(name)) and fallback then fallback(reader) end
        end)
    end
    canvas:add(48, bottom - 85, segmented{ h = 68, size = 17, cells = {
        { id = "reader_contents", icon = "contents", label = _("Contents"),
          on_tap = screen_or("reader_contents", function(reader) reader.toc:onShowToc() end) },
        { id = "reader_search", icon = "search", label = _("Search"),
          on_tap = screen_or("reader_search", function(reader) reader.search:onShowFulltextSearchInput() end) },
        { id = "reader_bookmarks", icon = "marks", label = _("Bookmarks"),
          on_tap = screen_or("reader_bookmarks", function(reader) reader.bookmark:onShowBookmark() end) },
        { id = "reader_type", icon = "type", label = _("Type"), on_tap = screen_or("reader_type") },
    } })
end

function Controls:height()
    return self.screen_dimen.h / units.scale()
end

function Controls:build(canvas)
    local reader = assert(book(), "no book open")
    local s = state(reader)
    self:buildTop(canvas, s)
    self:buildPanel(canvas, s)
end

-- The regions are measured for one screen size, so a turned screen closes the sheet.
function Controls:onSetDimensions()
    self:close()
end
Controls.onScreenResize = Controls.onSetDimensions

router.register("reader_controls", function(params)
    local reader = assert(book(), "no book open")
    units.init(require("device").screen:getWidth(), require("device").screen:getHeight())
    local top, bottom = overlay.edges(reader, TOP, panel_height(reader))
    local night = theme.current().id == "night" -- large black: flash it away on closing
    return Controls:new{ params = params, regions = { { dock = "top", edge = top, flash = night },
                                                      { dock = "bottom", edge = bottom, flash = night } } }
end)
