--- The lockscreen, in the chosen style (kandle/lock_style, designs Lock*): Candle (as tall as what is
--- left), Cover, Quote, Photo or Plain, with title, author, progress and "if found" as switched on.
--- It must never fail: a style that cannot be drawn gives way to the candle, the candle to plain. No clock,
--- no battery. Everything that reads or renders happens here, so that painting only blits.
local Blitbuffer = require("ffi/blitbuffer")
local DataStorage = require("datastorage")
local Geom = require("ui/geometry")
local RenderImage = require("ui/renderimage")
local Widget = require("ui/widget/widget")
local ffiutil = require("ffi/util")
local lfs = require("libs/libkoreader-lfs")
local time = require("ui/time")
local Box = require("kandle/ui/box")
local Canvas = require("kandle/ui/canvas")
local Cover = require("kandle/ui/cover")
local Text = require("kandle/ui/text")
local format = require("kandle/format")
local hooks = require("kandle/hooks")
local icons = require("kandle/icons")
local lock_style = require("kandle/lock_style")
local log = require("kandle/log")
local shelf = require("kandle/shelf")
local textutil = require("kandle/textutil")
local theme = require("kandle/theme")
local units = require("kandle/units")
local _ = require("kandle/gettext")

local QUOTE_TURN = "kandleos_quote_turn"
local QUOTE_CHARS = 700 -- more than any size can show

local candle_svg = dofile(require("kandle/env").root .. "/art/candle.lua")
local art -- { key, bb }: the last candle drawn

--- The candle's print as a grey bitmap, w x h pixels, on the ground that shows round its uneven edge.
local function candle(left, w, h, ground)
    local key = ("%.3f:%d:%d:%d"):format(left, w, h, ground)
    if art and art.key == key then return art.bb end
    local path = DataStorage:getDataDir() .. "/cache/kandleos-candle.svg" -- NanoSVG only reads files
    local file = assert(io.open(path, "w"))
    file:write(candle_svg(left))
    file:close()
    local image = assert(RenderImage:renderSVGImageFile(path, w, h), "candle not rendered")
    os.remove(path)
    local bb = Blitbuffer.new(w, h, Blitbuffer.TYPE_BB8)
    bb:fill(Blitbuffer.Color8(ground))
    bb:alphablitFrom(image, 0, 0, 0, 0, w, h)
    image:free()
    if art then art.bb:free() end
    art = { key = key, bb = bb }
    return bb
end

--- The pictures of the last sleep, by what they were made from. Their memory is outside what the garbage
--- collector counts, so each is kept and used again, or freed before the next one is made.
local kept = {} -- slot -> { key, bb }

local function picture(slot, path, extra, make)
    local at = lfs.attributes(path) or {}
    local key = ("%s:%s:%s:%s"):format(path, tostring(at.modification), tostring(at.size), extra)
    local one = kept[slot]
    if one and one.key == key then return one.bb end
    if one then
        kept[slot] = nil
        one.bb:free()
    end
    local bb = make()
    if bb then kept[slot] = { key = key, bb = bb } end
    return bb
end

--- A bitmap. A print stays as it is under Night (its ground black, its whites white); `themed` marks one
--- already in the theme's colours.
local Print = Widget:extend{ bb = nil, edge = false, themed = false }

function Print:getSize() return Geom:new{ w = self.bb:getWidth(), h = self.bb:getHeight() } end

function Print:paintTo(bb, x, y)
    local w, h = self.bb:getWidth(), self.bb:getHeight()
    bb:blitFrom(self.bb, x, y, 0, 0, w, h)
    if theme.compensate() and not self.themed then bb:invertRect(x, y, w, h) end
    if self.edge then bb:paintBorder(x, y, w, h, units.u(theme.size.border), theme.color("ink")) end
end

local function same(a, b)
    return a == b or (a and b and ffiutil.realpath(a) == ffiutil.realpath(b))
end

local function library_books() return require("kandle/library").books() end

--- The open book, else the one read last:
--- { path, title, author, percent, finished, passage, chapter, cover, reader }, or nil.
local function current_book(ui)
    local snapshot = require("kandle/snapshot")
    if ui.document then
        local props, path = ui.doc_props or {}, ui.document.file
        local saved = snapshot.read(path) or {}
        local summary = ui.doc_settings:readSetting("summary")
        local title = props.display_title or props.title
        if not title or title == "" then title = shelf.titleFromFile(path:match("[^/]*$")) end
        return { path = path, title = title, author = shelf.firstAuthor(props.authors),
                 percent = not saved.empty and (saved.percent or ui.doc_settings:readSetting("percent_finished")) or nil,
                 finished = summary and summary.status == "complete",
                 passage = saved.passage, chapter = saved.chapter, reader = ui }
    end
    local _data, latest = snapshot.latest()
    local book
    for _i, entry in ipairs(library_books()) do
        if latest and same(entry.path, latest) then
            book = entry
            break
        end
        if not book and entry.opened then book = entry end
    end
    if not book or lfs.attributes(book.path, "mode") ~= "file" then return end
    local saved = snapshot.read(book.path) or {}
    return { path = book.path, title = book.title, author = book.author, percent = saved.percent or book.percent,
             finished = book.status == "finished", passage = saved.passage, chapter = saved.chapter,
             cover = book.cover }
end

local function words(o)
    o.width, o.align = o.width or 504, "center"
    return Text:new(o)
end

--- The title in italic, two lines at most, the two of about one length.
local function title_words(title)
    local size = #textutil.chars(title) <= 24 and 40 or 32
    local function set(width)
        return words{ text = title, family = "serif", italic = true, size = size, weight = 500, lh = size + 6,
                      width = width, lines = 2 }
    end
    local function whole(text)
        local last = text.widgets[#text.widgets].widget
        return not last:isTruncated()
    end
    local best, width = set(504), 504
    if best:lineCount() < 2 or not whole(best) then return best, width end
    for narrower = 480, 264, -24 do
        local text = set(narrower)
        if text:lineCount() ~= 2 or not whole(text) then
            text:free()
            break
        end
        best:free()
        best, width = text, narrower
    end
    return best, width
end

--- Title, author and progress, those that are switched on, centred together in the 154 units from y 608
--- (design lock_words), and no lower than `floor`. `middle` (plain) sets them in y 200..520 with a short rule
--- before the progress.
local function add_words(canvas, book, middle, floor)
    local named = lock_style.shows("title")
    local title, width, author, progress
    if named then
        title, width = title_words(book and book.title or "KandleOS")
        author = book and book.author and book.author ~= ""
            and words{ text = book.author, family = "serif", size = 20, lh = 26 }
    end
    if book and lock_style.shows("progress") then
        progress = words{ text = format.progress(book.percent, book.finished and "finished", _),
                          size = 20, weight = 600, lh = 28 }
    end
    local title_h = title and title:lineCount() * title.lh or 0
    local ruled = middle and title and progress
    local gap = ruled and 41 or (title and progress and 6 or 0)
    local height = title_h + (author and 26 or 0) + gap + (progress and 28 or 0)
    local top, room = 608, 154
    if middle then top, room = 200, 320 end
    local y = math.min(top + (room - height) / 2, (floor or 800) - height)
    if title then
        canvas:add(48 + (504 - width) / 2, y, title)
        y = y + title_h
    end
    if author then
        canvas:add(48, y, author)
        y = y + 26
    end
    if ruled then canvas:add(280, y + 20, Box:new{ w = 40, h = 1, fill = theme.color("ink") }) end
    if progress then canvas:add(48, y + gap, progress) end
end

local function found_line()
    return lock_style.shows("found") and lock_style.found() or nil
end

--- The words and, under them, the "if found" line. A second line of it goes above, and the words keep clear.
local function add_foot(canvas, book, middle)
    local found = found_line()
    local line = found and words{ text = found, size = 14, lh = 20, lines = 2, color = theme.color("soft") }
    local top = line and 788 - line:lineCount() * 20
    add_words(canvas, book, middle, top)
    if line then canvas:add(48, top, line) end
end

local function share_left(book)
    if book and book.finished then return 0 end
    if book and book.percent then return 1 - math.max(0, math.min(1, book.percent)) end
    return 1
end

-- Each style returns its canvas, or nothing when it has nothing to show.
local styles = {}

function styles.candle(book)
    local canvas = Canvas:new{}
    -- a print stays a print: under Night the ground is black, the cuts stay white
    canvas:add(24, 24, Print:new{ bb = candle(share_left(book), units.u(552), units.u(576),
                                              theme.current().greys.paper) })
    add_foot(canvas, book)
    return canvas
end

--- The open book's own picture, whole, as large as it goes in w x h pixels, or nil: the Library's cached one is
--- small.
local function full_cover(reader, w, h)
    local image = reader.document:getCoverPageImage()
    if not image then return end
    local sw, sh = Cover.fit(image:getWidth(), image:getHeight(), w, h)
    local scaled = RenderImage:scaleBlitBuffer(image, sw, sh)
    local out = Blitbuffer.new(sw, sh, Blitbuffer.TYPE_BB8)
    out:fill(Blitbuffer.COLOR_WHITE)
    out:blitFrom(scaled, 0, 0, 0, 0, sw, sh)
    scaled:free()
    return out
end

local COVER_W, COVER_H = 384, 576 -- the room for the cover, from (108, 24)

--- The cover in the middle of its room.
local function in_field(canvas, cover)
    local size, scale = cover:getSize(), units.scale()
    canvas:add(108 + (COVER_W - size.w / scale) / 2, 24 + (COVER_H - size.h / scale) / 2, cover)
end

function styles.cover(book)
    if not book then return end
    local canvas = Canvas:new{}
    local full
    if book.reader then
        -- A comic or PDF's "cover" is its first page rendered; a fault there leaves the cached one.
        local w, h = units.u(COVER_W), units.u(COVER_H)
        local ok, bb = log.try("lockscreen cover", picture, "cover", book.path, w .. "x" .. h,
                               function() return full_cover(book.reader, w, h) end)
        full = ok and bb
    end
    if full then
        in_field(canvas, Print:new{ bb = full, edge = true })
    else
        if not book.cover then
            for _i, entry in ipairs(library_books()) do
                if same(entry.path, book.path) then book.cover = entry.cover break end
            end
        end
        in_field(canvas, Cover:new{ book = book, w = COVER_W, h = COVER_H, titled = not lock_style.shows("title") })
    end
    add_foot(canvas, book)
    return canvas
end

--- The book's highlights, in its order: { { text, chapter } }.
local function highlights(book)
    local annotations
    if book.reader then
        annotations = book.reader.annotation and book.reader.annotation.annotations
    else
        local DocSettings = require("docsettings")
        if DocSettings:hasSidecarFile(book.path) then
            annotations = DocSettings:open(book.path):readSetting("annotations")
        end
    end
    local out = {}
    for _i, item in ipairs(type(annotations) == "table" and annotations or {}) do
        if type(item) == "table" and item.drawer and type(item.text) == "string" and item.text:find("%S") then
            out[#out + 1] = { text = item.text, chapter = type(item.chapter) == "string" and item.chapter or nil }
        end
    end
    return out
end

--- The next highlight each time, else where you stopped; nil when the book has neither.
local function pick_quote(book)
    local ok, list = log.try("lockscreen highlights", highlights, book)
    if ok and #list > 0 then
        local turn = (tonumber(G_reader_settings:readSetting(QUOTE_TURN)) or 0) % #list + 1
        G_reader_settings:saveSetting(QUOTE_TURN, turn)
        return list[turn]
    end
    if book.passage and book.passage:find("%S") then return { text = book.passage, chapter = book.chapter } end
end

local OPEN, CLOSE, MORE = "\226\128\156", "\226\128\157", "\226\128\166"

--- The quoted words at the largest size that shows them whole, else cut between words.
local function quote_words(text)
    local all = textutil.chars((text:gsub("\194\173", ""):gsub("%s+", " "):match("^%s*(.-)%s*$")))
    local content = table.concat(all, "", 1, math.min(#all, QUOTE_CHARS))
    local long = #all > QUOTE_CHARS
    local function set(value, size, lh, lines)
        local widget = words{ text = OPEN .. value .. CLOSE, family = "serif", italic = true, size = size,
                              lh = lh, lines = lines }
        if not widget.widgets[#widget.widgets].widget:isTruncated() then return widget end
        widget:free()
    end
    if not long then
        for _i, fit in ipairs({ { 34, 50, 7 }, { 28, 42, 8 }, { 24, 36, 9 } }) do
            local widget = set(content, fit[1], fit[2], fit[3])
            if widget then return widget end
        end
    end
    local list = {}
    for word in content:gmatch("%S+") do list[#list + 1] = word end
    local low, high = 1, #list
    local function first(n) return (table.concat(list, " ", 1, n):gsub("[%s,;:%-]+$", "")) .. MORE end
    while low < high do
        local middle = math.ceil((low + high) / 2)
        local widget = set(first(middle), 24, 36, 9)
        if widget then
            widget:free()
            low = middle
        else
            high = middle - 1
        end
    end
    -- One word longer than the whole screen is cut by the widget itself.
    return set(first(low), 24, 36, 9)
        or words{ text = OPEN .. first(low), family = "serif", italic = true, size = 24, lh = 36, lines = 9 }
end

function styles.quote(book)
    if not book then return end
    local quote = pick_quote(book)
    if not quote then return end
    local canvas = Canvas:new{}
    local text = quote_words(quote.text)
    local chapter = format.chapter(quote.chapter, _)
    local under = chapter and words{ text = chapter, size = 17, lh = 22, color = theme.color("soft") }
    local mark = icons.art("quote_mark", 100, 106)
    local text_h = text:lineCount() * text.lh
    local height = (mark and 126 or 0) + text_h + (under and 42 or 0)
    local y = 24 + math.max(0, (560 - height) / 2)
    if mark then
        -- Ink on the theme's paper, unlike a print.
        local bb = Blitbuffer.new(mark:getWidth(), mark:getHeight(), Blitbuffer.TYPE_BB8)
        bb:blitFrom(mark, 0, 0, 0, 0, mark:getWidth(), mark:getHeight())
        if theme.color("paper").a < 128 then bb:invertRect(0, 0, bb:getWidth(), bb:getHeight()) end
        canvas:add(250, y, Print:new{ bb = bb, themed = true })
        y = y + 126
    end
    canvas:add(48, y, text)
    if under then canvas:add(48, y + text_h + 20, under) end
    if lock_style.shows("title") or lock_style.shows("progress") then
        canvas:add(276, 596, Box:new{ w = 48, h = 1, fill = theme.color("ink") })
    end
    add_foot(canvas, book)
    return canvas
end

--- With nothing to write under it, the photo takes the whole screen.
function styles.photo(book)
    if not lock_style.hasPhoto() then return end
    local bare = not lock_style.shows("title") and not (book and lock_style.shows("progress")) and not found_line()
    local path = lock_style.photoFile(bare and "screen" or "field")
    local bb = assert(picture("photo", path, "", function() return RenderImage:renderImageFile(path) end),
                      "the photo cannot be read")
    local canvas = Canvas:new{}
    if bare then
        canvas:add(0, 0, Print:new{ bb = bb })
    else
        canvas:add(24, 24, Print:new{ bb = bb })
        add_foot(canvas, book)
    end
    return canvas
end

function styles.plain(book)
    local canvas = Canvas:new{}
    add_foot(canvas, book, true)
    return canvas
end

--- Should even plain fail: a word on paper, from nothing that can be missing or damaged.
local function bare()
    local canvas = Canvas:new{}
    canvas:add(48, 370, Text:new{ text = "KandleOS", family = "serif", italic = true, size = 32, lh = 40,
                                  width = 504, align = "center" })
    return canvas
end

local function build(screensaver)
    local started = time.now()
    local ok, book = log.try("lockscreen book", current_book, screensaver.ui)
    if not ok then book = nil end
    if book and (book.percent or 0) >= 1 then book.finished = true end
    local ok_style, chosen = log.try("lockscreen style", lock_style.current)
    chosen = ok_style and chosen or "candle"
    local order = { chosen }
    if chosen ~= "candle" then order[#order + 1] = "candle" end
    if chosen ~= "plain" then order[#order + 1] = "plain" end
    for _i, name in ipairs(order) do
        local built, canvas = log.try("lockscreen " .. name, styles[name], book)
        if built and canvas then
            -- One line each sleep: what was asked, what was drawn, and how long it took.
            log.info("lockscreen", chosen, "drawn", name, time.to_ms(time.since(started)), "ms")
            return canvas
        end
    end
    log.warn("lockscreen: nothing could be drawn")
    return bare()
end

hooks.set("screensaver", function(screensaver) return true, build(screensaver) end)
