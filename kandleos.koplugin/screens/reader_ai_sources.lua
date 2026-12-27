--- What an answer looked up (screens/reader_ai.lua): the pages of this book, the sources on the web, and
--- one source to open on a phone, since there is no browser here. Sheets like the answer's, away from the
--- selection; a list too long for one is in pages.
---   reader_ai_places  { session, places, back }
---   reader_ai_sources { session, places, sources, back, page }   book places first
---   reader_ai_source  { session, source, back }
--- back() -> bool opens the sheet before again; closing any of them lets the selection go.
--- places: { chapter, page, label, ... } as kandle/book_search gives them; sources: { title, url, host }.
local UIManager = require("ui/uimanager")
local Device = require("device")
local Sheet = require("kandle/ui/sheet")
local TextSheet = require("kandle/ui/text_sheet")
local Text = require("kandle/ui/text")
local Tap = require("kandle/ui/tap")
local Box = require("kandle/ui/box")
local Icon = require("kandle/ui/icon")
local passage_row = require("kandle/ui/passage_row")
local pager = require("kandle/ui/pager")
local qr = require("kandle/ui/qr")
local textutil = require("kandle/textutil")
local format = require("kandle/format")
local router = require("kandle/router")
local log = require("kandle/log")
local theme = require("kandle/theme")
local units = require("kandle/units")
local _ = require("kandle/gettext")

local CW, LINE = TextSheet.CW, TextSheet.LINE
local TALLEST = 0.8        -- of the screen's height, as the answer's sheet
local PLACE_H, SOURCE_H = 132, 76
local PAGER = 8 + 48       -- under the rows of a list in pages
local CODE, SMALLEST = 203, 140 -- units: the code's side, and the least a low screen makes it
local MODULE = 5           -- pixels: a code with finer squares is not for a phone to read
local ADDRESS_LH = 22

-- Looked up when used: a file that is broken must not stop the start.
local function book_search() return require("kandle/book_search") end

local function screen_height() return Device.screen:getHeight() / units.scale() end

--- What the three sheets share.
local Looked = TextSheet:extend{}

function Looked:open_on_book()
    local session = self.params.session
    self.reader = session.reader
    self:place(session.reader, session.boxes)
    session.mark() -- measuring the page took the drawn selection
end

--- Whether a sheet of `need` units, its ground moved between two lines, keeps to its share of the screen.
function Looked:fits(need)
    local edge = self:ground(need)
    return (self.dock == "top" and edge or screen_height() - edge) <= TALLEST * screen_height()
end

--- Closes this sheet with the selection left as it is, for what comes next.
function Looked:leave()
    self.handover = true
    self:close()
end

function Looked:go_back()
    local back, session = self.params.back, self.params.session
    self:leave()
    local ok, there = log.try("ai back", back)
    if not (ok and there) then session.closed() end
end

function Looked:heading(canvas, x, words)
    canvas:add(x, self:first_y() + 16, Text:new{ text = words, family = "serif", italic = true, weight = 500, size = 30,
        lh = 48, width = CW })
end

function Looked:foot(canvas, x, back_label)
    self:draw_keys(canvas, x, self:keys_y(canvas), {
        { id = "ai_back", label = back_label, lead = "back", run = Looked.go_back },
        { id = "ai_close", label = _("Close"), run = Looked.close },
    })
end

function Looked:onCloseWidget()
    Sheet.onCloseWidget(self)
    if not self.handover then log.try("ai closed", self.params.session.closed) end
end

function Looked:onSuspend() self:close() end
function Looked:onSetDimensions() self:close() end
Looked.onScreenResize = Looked.onSetDimensions

----------------------------------------------------------------- the lists

local ROW_W = 473 -- units: the text of a passage_row

--- The text as a row shows it, ending at a word: the widget would cut the second line inside one.
local function two_lines(text)
    local measure = TextSheet.measure(400)
    local lines = textutil.wrap(text, measure, ROW_W)
    if #lines <= 2 then return text end
    local second = lines[2]
    while second do
        local cut = second:gsub("[%.,;:]+$", "") .. "\226\128\166"
        if measure(cut) <= ROW_W then return lines[1] .. " " .. cut end
        second = second:match("^(.*%S)%s+%S+$")
    end
    return text
end

local List = Looked:extend{ page = 1 }

--- The rows from the first, so many units of them to a page: pages, and the height of the tallest.
local function split(items, room)
    local pages, tallest, used = {}, 0, 0
    for _i, item in ipairs(items) do
        local page = pages[#pages]
        if not page or used + item.h > room then
            page, used = {}, 0
            pages[#pages + 1] = page
        end
        page[#page + 1] = item
        used = used + item.h
        tallest = math.max(tallest, used)
    end
    return pages, tallest
end

--- Sets the pages and the sheet's edge: one size for all of them.
function List:lay_out(items)
    local room = TALLEST * screen_height() - 76 - self.KEYS
    while true do
        local pages, tallest = split(items, room)
        local bar = 0
        if #pages > 1 then
            bar = PAGER
            pages, tallest = split(items, room - PAGER)
        end
        local need = 76 + tallest + bar + self.KEYS
        local single = #pages == #items -- nothing left to take from a page
        if single or self:fits(need) then
            self.pages, self.rows_h, self.edge = pages, tallest, self:ground(need)
            return
        end
        room = room - LINE
    end
end

function List:items()
    local items = {}
    for i, place in ipairs(self.params.places or {}) do
        items[#items + 1] = { h = PLACE_H, row = function() return self:place_row(i, place) end }
    end
    for i, source in ipairs(self.params.sources or {}) do
        items[#items + 1] = { h = SOURCE_H, row = function() return self:source_row(i, source) end }
    end
    return items
end

function List:init()
    self:open_on_book()
    self:lay_out(self:items())
    self.page = math.max(1, math.min(self.params.page or 1, #self.pages))
    Sheet.init(self)
end

--- A place in the book as in the search: chapter and page over its words, what was looked for marked.
function List:place_row(i, place)
    local ok, text, marks = log.try("ai place row", function() return book_search().row_text(place) end)
    if not ok then text, marks = place.match, nil end
    if text and not marks then text = two_lines(text) end
    local page = place.label
    if page == nil or page == "" then page = place.page end
    return passage_row{
        id = "ai_place_" .. i, chapter = format.chapter(place.chapter, _), page = page, text = text, marks = marks,
        on_tap = function() self:guarded("ai place", self.go, place) end,
    }
end

function List:source_row(i, source)
    local title, host = tostring(source.title or ""), tostring(source.host or "")
    if title == "" then title = host end
    local tap = Tap:new{ id = "ai_source_" .. i, label = title, w = CW, h = SOURCE_H,
        on_tap = function() self:guarded("ai source", self.open_source, source) end }
    tap:add(0, 12, Text:new{ text = title, family = "serif", size = 21, lh = 28, width = 473 })
    tap:add(0, 44, Text:new{ text = host, size = 15, lh = 20, width = 473, color = theme.color("soft") })
    tap:add(CW - 15, (SOURCE_H - 20) / 2, Icon:new{ name = "open", size = 20 })
    tap:add(0, SOURCE_H - 1, Box:new{ w = CW, h = 1, fill = theme.color("ink") })
    return tap
end

--- To the page: everything closes, and the selection is let go.
function List:go(place)
    -- Not guarded: a search that cannot be loaded leaves the list up, not the reader down.
    log.try("ai place", function()
        local search = book_search()
        self:close()
        search.go(place)
    end)
end

function List:open_source(source)
    local session = self.params.session
    local params = {}
    for k, v in pairs(self.params) do params[k] = v end
    params.page = self.page
    local function here() return router.open("reader_ai_sources", params) ~= nil end
    self:leave()
    if not router.open("reader_ai_source", { session = session, source = source, back = here }) then
        if not here() then session.closed() end
    end
end

function List:turn(n)
    self.page = n
    if self:compose() then UIManager:setDirty(self, "ui", self.areas[1].dimen) end
end

function List:build(canvas)
    local x = (canvas.w - CW) / 2
    self:heading(canvas, x, self.title)
    local y = self:first_y() + 76
    for _i, item in ipairs(self.pages[self.page] or {}) do
        canvas:add(x, y, item.row())
        y = y + item.h
    end
    if #self.pages > 1 then
        local w = #self.pages > 9 and 230 or 200
        canvas:add(x + CW - w, self:first_y() + 76 + self.rows_h + 8, pager{ page = self.page, pages = #self.pages, w = w,
            on_page = function(n) self:guarded("ai list page", self.turn, n) end })
    end
    self:foot(canvas, x, _("Answer"))
end

----------------------------------------------------------------- one source, for the phone

local Source = Looked:extend{}

--- Pixels a square of the address's code has at `side` units; 0 for an address no code holds.
local function module_px(url, side)
    local ok, _ok, _matrix, size = pcall(require("ffi/qrencode").qrcode, url)
    return ok and size and math.floor(units.u(side) / size) or 0
end

local function address_text(address, lines)
    return Text:new{ text = address, size = 17, weight = 600, lh = ADDRESS_LH, width = CW, lines = lines, align = "center" }
end

local function wrapped(words)
    return textutil.wrap(words, TextSheet.measure(400), CW)
end

--- The code, what is said over it, and one line of address under it. False if no readable code is had.
function Source:with_code(url)
    if module_px(url, CODE) < MODULE then return false end
    self.words = wrapped(_("To read this page, point your phone\226\128\153s camera at the code."))
    -- As drawn there is room for two lines of words; a low screen does without, then makes the code smaller.
    local reserve, side = math.max(2, #self.words), CODE
    local function need() return 76 + reserve * LINE + 16 + side + 16 + ADDRESS_LH + self.KEYS end
    if not self:fits(need()) then reserve = #self.words end
    while not self:fits(need()) and side - 14 >= SMALLEST and module_px(url, side - 14) >= MODULE do
        side = side - 14
    end
    local code = qr(url, side)
    if not code.qr.image then
        code:free()
        return false
    end
    self.code, self.side, self.address_lines = code, side, 1
    self.edge = self:ground(need())
    return true
end

--- An address too long for a code: the whole of it, over several lines.
function Source:without_code(address)
    self.words = wrapped(_("The address of this page is too long for a code. You can type it on your phone."))
    local taken = 76 + #self.words * LINE + 16 + self.KEYS
    local most = math.max(1, math.floor((TALLEST * screen_height() - taken) / ADDRESS_LH))
    local probe = address_text(address, most)
    local lines = probe:lineCount()
    probe:free()
    while lines > 1 and not self:fits(taken + lines * ADDRESS_LH) do lines = lines - 1 end
    self.address_lines = lines
    self.edge = self:ground(taken + lines * ADDRESS_LH)
end

function Source:init()
    self:open_on_book()
    local url = tostring(self.params.source.url or "")
    self.address = url:gsub("^%a[%w%+%.%-]*://", "", 1)
    if url == "" or not self:with_code(url) then self:without_code(self.address) end
    Sheet.init(self)
end

function Source:build(canvas)
    local x = (canvas.w - CW) / 2
    local source = self.params.source
    local title = tostring(source.title or "")
    self:heading(canvas, x, title ~= "" and title or tostring(source.host or ""))
    local y = self:first_y() + 76
    for i, line in ipairs(self.words) do
        canvas:add(x, y + (i - 1) * LINE, Text:new{ text = line, family = "serif", size = 19, lh = LINE, width = CW })
    end
    y = y + #self.words * LINE + 16
    if self.code then
        -- As drawn the code follows the words, and what was kept for a second line of them stays under all.
        local whole = self.code:getSize().w / units.scale()
        -- The code is a whole number of pixels to a square: a little under its side, at times.
        canvas:add((canvas.w - whole) / 2, y + (self.side - whole) / 2, self.code)
        y = y + self.side + 16
    end
    canvas:add(x, y, address_text(self.address, self.address_lines))
    self:foot(canvas, x, _("Sources"))
end

function Source:onCloseWidget()
    if self.code then
        self.code:free()
        self.code = nil
    end
    Looked.onCloseWidget(self)
end

router.register("reader_ai_places", function(params)
    return List:new{ params = params, title = _("In this book") }
end)
router.register("reader_ai_sources", function(params)
    return List:new{ params = params, title = _("Sources") }
end)
router.register("reader_ai_source", function(params) return Source:new{ params = params } end)
