--- Home (design TabHome.png): the current book, where you stopped, the next two.
--- The start screen, and what shows after a book closes.
local Screen = require("kandle/ui/screen")
local Text = require("kandle/ui/text")
local Box = require("kandle/ui/box")
local Tap = require("kandle/ui/tap")
local Icon = require("kandle/ui/icon")
local Cover = require("kandle/ui/cover")
local key = require("kandle/ui/key")
local Book = require("kandle/ui/book")
local tabs = require("kandle/ui/tabs")
local status_bar = require("kandle/ui/status_bar")
local library = require("kandle/library")
local format = require("kandle/format")
local router = require("kandle/router")
local theme = require("kandle/theme")
local units = require("kandle/units")
local _ = require("kandle/gettext")

local Home = Screen:extend{}

local M, CW = 48, 504
-- The current book, under the status bar's tap area, and the height of the words and key beside it.
local TOP, COVER_W, BESIDE_H = 48, 196, 294
local KEY_H, NEXT = 56, 2

local function height_of(widget) return widget:lineCount() * widget.lh end

--- The title as large as it goes: two lines at the design's size, else three smaller ones. Returns it and
--- the space between the lines under it.
local function big_title(text, w)
    for _i, o in ipairs({ { 40, 44, 2, 6 }, { 30, 34, 3, 3 } }) do
        local words = { text = text, family = "serif", italic = true, weight = 500, size = o[1], lh = o[2], width = w }
        words.lines = o[3] + 1
        local title = Text:new(words)
        local fits = title:lineCount() <= o[3]
        for word in text:gmatch("%S+") do -- no word broken in two
            local probe = Text:new{ text = word, family = "serif", italic = true, weight = 500, size = o[1] }
            fits = fits and probe.natural <= units.u(w)
            probe:free()
        end
        if fits then return title, o[4] end
        title:free()
        if o[3] == 3 then
            words.lines = 3
            return Text:new(words), o[4]
        end
    end
end

local function hero(home, canvas, book)
    local open = function() router.read(home, book.path) end
    local cover = Tap:new{ id = "home_cover", label = book.title, w = COVER_W, h = Book.height(COVER_W), on_tap = open }
    cover:add(0, 0, Book:new{ book = book, w = COVER_W, titled = false, read = library.read(book) })
    canvas:add(M, TOP, cover)

    -- Read to its last page is finished, marked so or not: the same words as in its progress.
    local status = library.read(book) == 1 and "finished" or book.status
    local lines = {}
    local snap = book.snapshot
    local chapter = snap and format.chapter(snap.chapter, _)
    if chapter then lines[#lines + 1] = chapter end
    lines[#lines + 1] = home.opening_from == book.path and _("Opening") or library.progress(book)
    local progress_line = #lines
    local time_left = status == "reading" and snap and format.time_left(snap.seconds_left, _)
    if time_left then lines[#lines + 1] = (time_left:gsub("^%l", string.upper)) end

    local x, y, w = M + COVER_W + 24, TOP, CW - COVER_W - 24
    local title, gap = big_title(book.title, w)
    -- Closer together when there is much to say, so that the last line keeps clear of the key.
    local words_h = height_of(title) + (book.author and 24 or 0) + 3 + #lines * 24
    local gaps = 3 + (book.author and 1 or 0) + #lines
    gap = math.max(2, math.min(gap, math.floor((BESIDE_H - KEY_H - 12 - words_h) / gaps)))
    canvas:add(x, y, title)
    y = y + height_of(title) + gap
    if book.author then
        canvas:add(x, y, Text:new{ text = book.author, family = "serif", size = 19, lh = 24, width = w })
        y = y + 24 + gap
    end
    canvas:add(x, y + gap + 2, Box:new{ w = 40, h = 1, fill = theme.color("ink") })
    y = y + 2 * gap + 3 + gap
    home.status_rects[book.path] = { x, y + (progress_line - 1) * (24 + gap), w, 24 }
    for _i, line in ipairs(lines) do
        canvas:add(x, y, Text:new{ text = line, size = 17, lh = 24, width = w })
        y = y + 24 + gap
    end

    local label = status == "reading" and _("Continue reading")
        or status == "finished" and _("Read again") or _("Start reading")
    canvas:add(x, TOP + BESIDE_H - KEY_H, key{ id = "continue", label = label, w = w, h = KEY_H, size = 19, primary = true,
                                              on_tap = open })
end

local QUOTE_Y, QUOTE_H, QUOTE_W = 370, 126, 460

local function stopped(home, canvas, book, passage)
    local tap = Tap:new{ id = "where_you_stopped", label = _("Where you stopped"), w = CW, h = QUOTE_H,
                         on_tap = function() router.read(home, book.path) end }
    -- A passage that opens with its own quotation mark does not get a second one.
    local opens = passage:find("^\226\128\156") or passage:find('^"') or passage:find("^\194\171")
    local quote = Text:new{
        text = (opens and "" or "\226\128\156") .. passage, family = "serif", italic = true, size = 20, lh = 30,
        width = QUOTE_W, lines = 3, indent = -9,
    }
    local top = (QUOTE_H - (22 + 6 + height_of(quote))) / 2
    tap:add(0, top, Text:new{ text = _("Where you stopped"), size = 17, weight = 600, lh = 22 })
    tap:add(0, top + 28, quote)
    tap:add(CW - 24, (QUOTE_H - 24) / 2, Icon:new{ name = "open", size = 24 })
    canvas:add(M, QUOTE_Y, tap)
end

local COLUMN, SMALL_W, COLUMN_H = 240, 108, 170

--- One of the next books: at the right of it its name, its author and what it is about, as far as known.
local function next_book(home, i, book)
    local tap = Tap:new{ id = "next_" .. i, label = book.title, w = COLUMN, h = math.max(COLUMN_H, Book.height(SMALL_W)),
                         on_tap = function() router.read(home, book.path) end }
    tap:add(0, 0, Book:new{ book = book, w = SMALL_W, titled = false, read = library.read(book) })
    local x, w = SMALL_W + 12, COLUMN - SMALL_W - 12
    local title = Text:new{ text = book.title, family = "serif", size = 17, lh = 22, width = w, lines = 2 }
    tap:add(x, 0, title)
    local y = height_of(title)
    local opening = home.opening_from == book.path
    local under = opening and _("Opening") or book.author
    if under then
        tap:add(x, y, Text:new{ text = under, family = opening and "sans" or "serif", italic = not opening, size = 15,
                                lh = 20, width = w, color = theme.color("soft") })
        y = y + 20
    end
    if book.synopsis then
        y = y + 6
        tap:add(x, y, Text:new{ text = book.synopsis, size = 15, lh = 20, width = w,
                                lines = math.floor((COLUMN_H - y) / 20) })
    end
    return tap
end

local function following(home, canvas, books, y)
    canvas:add(M, y, Box:new{ w = CW, h = 1, fill = theme.color("ink") })
    canvas:add(M, y + 12, Text:new{ text = _("Next"), size = 17, weight = 600, lh = 22 })
    for i = 1, math.min(#books - 1, NEXT) do
        local book = books[i + 1]
        local x = M + (i - 1) * (CW - COLUMN)
        home.status_rects[book.path] = { x + SMALL_W + 12, y + 44, COLUMN - SMALL_W - 12, COLUMN_H }
        canvas:add(x, y + 44, next_book(home, i, book))
    end
end

function Home:build(canvas)
    status_bar(canvas, self)
    tabs(canvas, "home")
    self.visible, self.status_rects = {}, {}
    -- Home only offers what opens: the Library shows the rest.
    local all, books = library.books(), {}
    for _i, book in ipairs(all) do
        if router.readable(book) then books[#books + 1] = book end
        if #books == 1 + NEXT then break end
    end
    local current = books[1]
    if not current then
        return Cover.emptyShelf(canvas, #all > 0 and _("No books to open yet") or nil)
    end
    hero(self, canvas, current)
    local passage = current.status == "reading" and current.snapshot
        and format.unheaded(current.snapshot.passage, current.snapshot.chapter)
    if passage then stopped(self, canvas, current, passage) end
    -- With no passage the next books move up.
    if #books > 1 then following(self, canvas, books, passage and 502 or 376) end
    -- The current book and those listed get their covers and titles first.
    for _i, book in ipairs(books) do self.visible[book.path] = true end
    library.ensureMetadata(books, true)
    library.ensureSynopsis({ books[2], books[3] })
end

function Home:init()
    library.refresh()
    Screen.init(self)
    self.unsubscribe = library.subscribe(function(done)
        for _i, book in ipairs(done) do
            if self.visible and self.visible[book.path] then return self:rebuild() end
        end
    end)
end

function Home:onLeave()
    if self.unsubscribe then self.unsubscribe() end
end

function Home:onUncover()
    self:rebuild()
end

function Home:onResume()
    library.refresh()
    self:rebuild()
end

router.register("home", function() return Home:new{} end)
