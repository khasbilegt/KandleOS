--- Library (design TabLibrary.png, TabSearch.png, Empty.png, FilterSheet.dc.html): six books a page, which ones
--- and in what order (screens/library_filter.lua), and search by title or author in its own top row.
local UIManager = require("ui/uimanager")
local Geom = require("ui/geometry")
local Utf8Proc = require("ffi/utf8proc")
local Screen = require("kandle/ui/screen")
local Text = require("kandle/ui/text")
local Box = require("kandle/ui/box")
local Cover = require("kandle/ui/cover")
local TextField = require("kandle/ui/text_field")
local key = require("kandle/ui/key")
local tabs = require("kandle/ui/tabs")
local Tap = require("kandle/ui/tap")
local Icon = require("kandle/ui/icon")
local status_bar = require("kandle/ui/status_bar")
local book_cell = require("kandle/ui/book_cell")
local pager = require("kandle/ui/pager")
local library = require("kandle/library")
local shelf = require("kandle/shelf")
local router = require("kandle/router")
local log = require("kandle/log")
local theme = require("kandle/theme")
local units = require("kandle/units")
local _ = require("kandle/gettext")

local M, CW, PER_PAGE = 48, 504, 6
local ROW_Y, GRID_Y = 48, 106               -- the top row; the covers
local FOUND_Y = 146                          -- the covers of a search, under their count
local CELL_W, COLUMNS, STEP_X, GAP_Y = 144, 3, 180, 12
local CELL_H = book_cell.height(CELL_W)

--- Any case, in any alphabet.
local function lower(s)
    local ok, result = pcall(Utf8Proc.lowercase, s or "")
    return ok and result or (s or ""):lower()
end

-- Mongolian ө follows о and ү follows у; by their codes both would come after я.
local function sortable(s)
    return (lower(s):gsub("\211\169", "\208\190\255"):gsub("\210\175", "\209\131\255"))
end

local function shows(book, show)
    if show == "all" then return true end
    local finished = book.status == "finished" or (book.percent or 0) >= 1
    if show == "finished" then return finished end
    if finished or not router.readable(book) then return false end
    return (book.status == "new") == (show == "new")
end

--- "Herman Melville" and "Melville, Herman" both sort under Melville.
local function surname(author)
    if not author then return end
    local first, last = author:match("^(.-)%s+([^%s]+)%s*$")
    if author:find(",", 1, true) or not last then return sortable(author) end
    return sortable(last .. " " .. first)
end

--- The books to show, in the chosen order.
local function select_books(all)
    local show, sort, kind = library.chosen("show").id, library.chosen("sort").id, library.chosenType()
    local list, recent, title, author = {}, {}, {}, {}
    for i, book in ipairs(all) do
        if (kind == "all" or shelf.kind(book.file) == kind) and shows(book, show) then
            list[#list + 1] = book
            recent[book] = i
            if sort ~= "recent" then
                title[book] = sortable(book.title)
                author[book] = surname(book.author)
            end
        end
    end
    if sort == "recent" then return list end
    table.sort(list, function(a, b)
        if sort == "author" then
            local x, y = author[a], author[b]
            -- Books with no author go last.
            if x ~= y then
                if not x or not y then return x ~= nil end
                return x < y
            end
        end
        if title[a] ~= title[b] then return title[a] < title[b] end
        return recent[a] < recent[b]
    end)
    return list
end

local function quiet_line(canvas, y, words)
    canvas:add(M, y, Text:new{ text = words, family = "serif", italic = true, size = 19, lh = 28, width = CW,
                               align = "center" })
end

local function matches(query)
    local needle, out = lower(query), {}
    if needle == "" then return out end
    for _i, book in ipairs(library.books()) do
        if lower(book.title):find(needle, 1, true) or lower(book.author):find(needle, 1, true) then
            out[#out + 1] = book
        end
    end
    return out
end

-- The Library ---------------------------------------------------------------------------------------

--- searching: the search bar is in use. query: what is typed there; found_page: the page of its results.
local Library = Screen:extend{ page = 1, searching = false, query = "", found_page = 1 }

--- Everything the filter sheet can change.
local function choice()
    return library.chosen("show").id .. "/" .. library.chosen("sort").id .. "/" .. library.chosenType()
end

local function cell_origin(i, top)
    return M + ((i - 1) % COLUMNS) * STEP_X, top + math.floor((i - 1) / COLUMNS) * (CELL_H + GAP_Y)
end

function Library:typing() return self.field ~= nil and self.field:keyboardVisible() end

--- Where the room for books ends: the tabs, or the keyboard.
function Library:bottom()
    if self:typing() then return self:height() - self.field:keyboardHeight() / units.scale() end
    return self:height() - theme.size.tabs
end

--- The search bar before it is used. The real field makes a whole keyboard, so it waits for the first tap.
local FIELD_W, FIELD_PAD, FIELD_ICON, FIELD_GAP, HINT = CW - 2 * (48 + 12), 13.5, 22, 10, "Title or author"
local function quiet_field(on_tap)
    local tap = Tap:new{ id = "search", label = _("Search the library"), w = FIELD_W, h = 48, on_tap = on_tap }
    tap:add(0, 0, Box:new{ w = FIELD_W, h = 48, radius = theme.size.radius, border = theme.size.border,
                           border_color = theme.color("ink") })
    tap:add(FIELD_PAD, 13, Icon:new{ name = "search", size = FIELD_ICON })
    local x = FIELD_PAD + FIELD_ICON + FIELD_GAP
    tap:add(x, 10, Text:new{ text = _(HINT), family = "serif", italic = true, size = 19, lh = 28,
                             width = FIELD_W - x - FIELD_PAD, color = theme.color("soft") })
    return tap
end

--- Add books, the search bar, and Filter, which is the key that ends the search during one.
function Library:buildRow(canvas)
    canvas:add(M, ROW_Y, key{ id = "add_books", label = _("Add books"), lead = "add", icon_only = true, w = 48,
                              on_tap = function() router.open("add_books") end })
    if self.searching then
        canvas:add(M + 60, ROW_Y, self.field)
        canvas:add(M + CW - 48, ROW_Y, key{ id = "clear", label = _("Clear search"), lead = "close", icon_only = true,
                                            w = 48, on_tap = function() self:endSearch() end })
        return
    end
    canvas:add(M + 60, ROW_Y, quiet_field(function() self:startSearch() end))
    local filter = key{
        id = "filter", label = _("Filter"), lead = "filter", icon_only = true, w = 48,
        on_tap = function() router.open("library_filter", { on_close = function() self:filtered() end }) end,
    }
    -- A filter that leaves books out: the same key with a heavier border.
    self.filtering = library.chosen("show").id ~= "all" or library.chosenType() ~= "all"
    if self.filtering then
        filter:add(0, 0, Box:new{ w = 48, h = 48, radius = theme.size.radius, border = 4,
                                  border_color = theme.color("ink") })
    end
    canvas:add(M + CW - 48, ROW_Y, filter)
end

--- One page of the list from `top` down, `per` books of it. Returns the books on it.
function Library:buildGrid(canvas, books, page, per, top, id)
    local shown, paths = {}, {}
    local name_y, name_h = book_cell.name(CELL_W)
    for i = 1, per do
        local book = books[(page - 1) * per + i]
        if not book then break end
        shown[i], paths[i], self.visible[book.path] = book, book.path, i
        local x, y = cell_origin(i, top)
        local opens = router.readable(book)
        self.status_rects[book.path] = { x, y + name_y, CELL_W, name_h }
        canvas:add(x, y, book_cell{
            id = id .. i, book = book, w = CELL_W, read = opens and library.read(book) or nil,
            note = self.opening_from == book.path and _("Opening") or not opens and router.status(book) or nil,
            on_tap = opens and function() router.read(self, book.path) end or nil,
        })
    end
    self.shown, self.top = table.concat(paths, "\n"), top
    return shown
end

function Library:build(canvas)
    self.visible, self.status_rects, self.shown, self.top = {}, {}, "", GRID_Y
    status_bar(canvas, self)
    local all = library.books()
    if #all == 0 then
        self.pages = 1
        Cover.emptyShelf(canvas)
        return tabs(canvas, "library")
    end
    self:buildRow(canvas)
    local found = self.searching and self.query ~= ""
    if found then self:buildFound(canvas) else self:buildShelf(canvas, all) end
    -- During a search the tab one is on leads back to all the books.
    tabs(canvas, "library", self.searching and function() self:endSearch() end or nil)
end

function Library:buildShelf(canvas, all)
    local books = select_books(all)
    self.pages = math.max(1, math.ceil(#books / PER_PAGE))
    self.page = math.max(1, math.min(self.page, self.pages))
    if #books == 0 then
        quiet_line(canvas, 356, _("No books match the filter."))
        canvas:add(188, 400, key{ id = "filter_clear", label = _("Show all books"), w = 224,
                                  on_tap = function() self:showAll() end })
    end
    local shown = self:buildGrid(canvas, books, self.page, PER_PAGE, GRID_Y, "book_")
    self:buildPager(canvas, self.page, self.pages, self:height() - theme.size.tabs - 60)
    library.ensureMetadata(shown, true)
    -- Order by title or author needs every book's own.
    if library.chosen("sort").id ~= "recent" then library.ensureMetadata(all) end
end

function Library:buildPager(canvas, page, pages, y)
    if pages < 2 then return end
    canvas:add(M, y, pager{ page = page, pages = pages, on_page = function(n) self:onPage(n - page) end })
end

--- The results: a row over the keyboard, or as many as the Library shows when it is away.
function Library:buildFound(canvas)
    local found, typing = matches(self.query), self:typing()
    local per = typing and COLUMNS or PER_PAGE
    if self.found_per and self.found_per ~= per then -- the keyboard came or went: stay with the same books
        self.found_page = math.floor((self.found_page - 1) * self.found_per / per) + 1
    end
    self.found_per, self.count = per, #found
    self.pages = math.max(1, math.ceil(#found / per))
    self.found_page = math.max(1, math.min(self.found_page, self.pages))
    local top = FOUND_Y
    if not typing and self.pages > 1 then
        top = GRID_Y -- the page keys take the count's room, and "1 of 2" says enough
    else
        local count = #found == 0 and _("No books") or #found == 1 and _("1 book")
            or (_("%1 books"):gsub("%%1", tostring(#found)))
        canvas:add(M, GRID_Y, Text:new{ text = count, size = 17, weight = 600, lh = 24 })
    end
    library.ensureMetadata(self:buildGrid(canvas, found, self.found_page, per, top, "found_"), true)
    local y = self:height() - theme.size.tabs - 60
    if typing then y = (top + CELL_H + self:bottom() - 48) / 2 end
    self:buildPager(canvas, self.found_page, self.pages, y)
end

function Library:dirty(x, y, w, h)
    UIManager:setDirty(self, "ui", Geom:new{
        x = self.dimen.x + units.u(x), y = self.dimen.y + units.u(y), w = units.u(w), h = units.u(h),
    })
end

--- What is under the top row, down to the keyboard or the tabs.
function Library:dirtyBooks()
    self:dirty(0, GRID_Y - 12, 600, self:bottom() - GRID_Y + 12)
end

function Library:onPage(step)
    local name = self.searching and self.query ~= "" and "found_page" or "page"
    local page = math.max(1, math.min(self.pages, self[name] + step))
    if page == self[name] then return end
    self[name] = page
    local ok, err = self:compose()
    if not ok then return router.fail(self, err) end
    self:dirtyBooks()
end

--- The search bar was tapped: the field with its keyboard in its place. The books stay until something is typed.
function Library:startSearch()
    self.searching, self.query, self.found_page, self.found_per = true, "", 1, nil
    self.field = self.field or TextField:new{
        window = self, id = "query", w = FIELD_W, h = 48, hint = _(HINT), quiet_hint = true, lead = "search",
        pad = FIELD_PAD, lead_size = FIELD_ICON, gap = FIELD_GAP,
        on_change = function(text) self:search(text) end,
        on_keyboard = function() self:keyboardChanged() end,
    }
    local ok, err = self:compose()
    if not ok then return router.fail(self, err) end
    self:dirty(M, ROW_Y, CW, 48)
    self.field:showKeyboard()
    -- Only what has its title and author can be found by them.
    library.ensureMetadata(library.books())
end

function Library:search(text)
    if not self.searching or text == self.query then return end
    self.query, self.found_page = text, 1
    local ok, err = self:compose()
    if not ok then return router.fail(self, err) end
    self:dirtyBooks()
end

--- Back to all the books, on the page they were on.
function Library:endSearch()
    self.searching, self.query = false, ""
    self.field:hideKeyboard()
    self.field:setText("")
    self:rebuild()
end

--- More room, or less. With nothing typed there is no search to keep.
function Library:keyboardChanged()
    UIManager:nextTick(function()
        -- A book being opened keeps the page it was tapped on.
        if not self.searching or self.opening or not UIManager:isWidgetShown(self) then return end
        if not self:typing() and self.query == "" then self.searching = false end
        self:rebuild()
    end)
end

--- The paths of the books on a page of `per`, and the number of pages.
local function page_of(books, page, per)
    local pages = math.max(1, math.ceil(#books / per))
    page = math.max(1, math.min(page, pages))
    local paths = {}
    for i = 1, per do
        local book = books[(page - 1) * per + i]
        if not book then break end
        paths[i] = book.path
    end
    return table.concat(paths, "\n"), pages
end

--- Metadata arrived: redraw, but update only the cells of the books it is for, unless it moved them.
--- When the page stays as it is, nothing is composed: new widgets that are never painted take no taps.
function Library:arrived(done)
    local found = self.searching and self.query ~= ""
    local any = false
    for _i, book in ipairs(done) do any = any or self.visible[book.path] ~= nil end
    if not any then
        if not found and library.chosen("sort").id == "recent" then return end
        -- A title that has come may match what is typed, or no longer.
        local books = found and matches(self.query) or select_books(library.books())
        local shown, pages = page_of(books, found and self.found_page or self.page, found and self.found_per or PER_PAGE)
        if shown == self.shown and pages == self.pages and (not found or #books == self.count) then return end
    end
    local before, pages, count = self.shown, self.pages, self.count
    local ok, err = self:compose()
    if not ok then return router.fail(self, err) end
    if self.shown ~= before or self.pages ~= pages or self.count ~= count then return self:dirtyBooks() end
    for _i, book in ipairs(done) do
        local i = self.visible[book.path]
        if i then
            local x, y = cell_origin(i, self.top)
            self:dirty(x, y, CELL_W, CELL_H)
        end
    end
end

function Library:init()
    library.refresh()
    Screen.init(self)
    self.unsubscribe = library.subscribe(function(done)
        local ok, err = log.try("library metadata", self.arrived, self, done)
        if not ok then router.fail(self, err) end
    end)
end

function Library:onLeave()
    if self.unsubscribe then self.unsubscribe() end
end

--- The books and the Filter key again, from the first page, when the choice is no longer the one shown.
function Library:filtered()
    local now = choice()
    if now == self.choice or not UIManager:isWidgetShown(self) then return end
    self.choice, self.page = now, 1
    local ok, err = self:compose()
    if not ok then return router.fail(self, err) end
    self:dirty(0, ROW_Y, 600, self:height() - ROW_Y)
end

function Library:showAll()
    G_reader_settings:delSetting(library.CHOICES.show.setting)
    G_reader_settings:delSetting(library.TYPE_SETTING)
    self:filtered()
end

--- Back from a screen over this one: new books, or a type that is gone with them.
function Library:onUncover()
    local now = choice()
    if self.choice and now ~= self.choice then self.page = 1 end
    self.choice = now
    self:rebuild()
end

function Library:onResume()
    library.refresh()
    self:rebuild()
end

router.register("library", function()
    return Library:new{ choice = choice() }
end)
