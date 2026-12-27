--- Search in the open book: whole words, any case, four results a page. The search runs in a child
--- process, so a long book never freezes the screen and Cancel works.
local UIManager = require("ui/uimanager")
local Screen = require("kandle/ui/screen")
local Text = require("kandle/ui/text")
local TextField = require("kandle/ui/text_field")
local key = require("kandle/ui/key")
local pager = require("kandle/ui/pager")
local screen_head = require("kandle/ui/screen_head")
local passage_row = require("kandle/ui/passage_row")
local format = require("kandle/format")
local router = require("kandle/router")
local book_search = require("kandle/book_search")
local log = require("kandle/log")
local _ = require("kandle/gettext")

local PER_PAGE, MAX_HITS, CONTEXT_WORDS = 4, 5000, 8
local CRE_FLAGS, WHOLE_WORDS = 0x00FF, 0x1000 -- as readersearch.lua: all foldings but diacritics

-- The last search of this process: { file, query, results, page }.
local last

local function book()
    return require("apps/reader/readerui").instance
end

local function phrase(template, a, b)
    return (template:gsub("%%(%d)", function(n) return tostring(n == "1" and a or b) end))
end

local function flat(s)
    return ((s or ""):gsub("\194\173", ""):gsub("%s+", " "))
end

--- Runs a key's action. An error must not reach router.fail: supervised, that restarts the reader.
local function safe(fn)
    return function(...) log.try("search", fn, ...) end
end

local Search = Screen:extend{}

function Search:init()
    local reader = assert(book(), "no book open")
    self.file = reader.document.file
    self.title = reader.doc_props.display_title
    local query = self.params and self.params.query
    query = query and flat(query):match("^%s*(.-)%s*$")
    if query == "" then query = nil end
    local kept = last and last.file == self.file and last
    if kept and (not query or query == kept.query) then
        self.query, self.results, self.page = kept.query, kept.results, kept.page
    else
        self.query = query
    end
    self.page = self.page or 1
    self.generation = 0
    self.field = TextField:new{ window = self, id = "search_field", w = 440, lead = "search", text = self.query or "",
        hint = _("Search in this book"), on_enter = safe(function(text) self:search(text) end) }
    Screen.init(self)
    UIManager:nextTick(safe(function()
        if not UIManager:isWidgetShown(self) then return end
        if not self.query then
            self.field:showKeyboard()
        elseif not self.results then
            self:search(self.query)
        end
    end))
end

--- Stops a running search.
function Search:cancel()
    self.generation = self.generation + 1
    local trap = self.trap
    self.trap, self.busy = nil, false
    if trap and trap.dismiss_callback then trap.dismiss_callback() end
end

function Search:search(text)
    local query = flat(text):match("^%s*(.-)%s*$")
    self:cancel()
    if query == "" then return self:rebuild() end
    local reader = book()
    if not reader then return end
    local generation = self.generation
    self.query, self.results, self.page, self.busy, self.broke = query, nil, 1, true, false
    self:rebuild()

    local document = reader.document
    local pattern, flags = query, CRE_FLAGS + WHOLE_WORDS
    if not reader.rolling then pattern = " " .. query .. " " end -- as KOReader asks for whole words here
    local Trapper = require("ui/trapper")
    Trapper:wrap(function()
        local ok = log.try("find all", function()
            UIManager:forceRePaint()
            -- A table of our own as the "trap widget": Cancel calls the dismiss_callback put on it.
            local trap = {}
            self.trap = trap
            local completed, found = Trapper:dismissableRunInSubprocess(function()
                if reader.rolling then
                    return document:findAllText(pattern, true, CONTEXT_WORDS, MAX_HITS, false, flags)
                end
                return document:findAllText(pattern, true, CONTEXT_WORDS, MAX_HITS)
            end, trap)
            if generation ~= self.generation then return end
            assert(completed, "the search did not run")
            self.trap, self.busy = nil, false
            self.results = found or {}
            self:rebuild()
        end)
        if not ok and generation == self.generation then
            self.trap, self.busy, self.broke = nil, false, true
            self:rebuild()
        end
    end)
end

function Search:go(item)
    book_search.go(item)
end

function Search:row(reader, canvas, slot, index)
    local item = self.results[index]
    local at = item.start
    local page = reader.rolling and reader.document:getPageFromXPointer(at) or at
    local text, marks = book_search.snippet(item)
    canvas:add(48, 193 + 132 * slot, passage_row{
        id = "search_hit_" .. index,
        chapter = format.chapter(reader.toc:getTocTitleByPage(at), _),
        page = reader.annotation:getPageRef(at, page) or page,
        text = text, marks = marks,
        on_tap = safe(function() self:go(item) end),
    })
end

local function note(canvas, y, text)
    canvas:add(48, y, Text:new{ text = text, family = "serif", size = 19, lh = 28, width = 504, lines = 3 })
end

function Search:build(canvas)
    screen_head(canvas, _("Search"), { on_back = safe(function() router.back(self) end) })
    canvas:add(48, 88, self.field)
    canvas:add(504, 88, key{ id = "search_clear", label = _("Clear search"), w = 48, h = 56, lead = "close",
        icon_only = true, icon_size = 24, on_tap = safe(function()
            self:cancel()
            self.query, self.results, self.broke, last = nil, nil, false, nil
            self.field:setText("")
            self:rebuild()
            self.field:showKeyboard()
        end) })
    local function count(text)
        canvas:add(48, 160, Text:new{ text = text, size = 17, weight = 600, lh = 22, width = 504 })
    end
    if self.busy then
        note(canvas, 193, phrase(_("Searching for \226\128\156%1\226\128\157\226\128\166"), self.query))
        canvas:add(48, 261, key{ id = "search_cancel", label = _("Cancel"), w = 132, on_tap = safe(function()
            self:cancel()
            self:rebuild()
        end) })
        return
    end
    if self.broke then return note(canvas, 193, _("The search did not work.")) end
    local reader = book()
    if not self.results or not reader then return end
    local found = #self.results
    if found == 0 then
        return note(canvas, 193, phrase(_("No results for \226\128\156%1\226\128\157."), self.query))
    end
    last = { file = self.file, query = self.query, results = self.results, page = self.page }
    if found >= MAX_HITS then
        count(phrase(_("First %1 results in %2"), found, self.title))
    elseif found == 1 then
        count(phrase(_("1 result in %1"), self.title))
    else
        count(phrase(_("%1 results in %2"), found, self.title))
    end
    local pages = math.ceil(found / PER_PAGE)
    self.page = math.max(1, math.min(self.page, pages))
    for slot = 0, PER_PAGE - 1 do
        local index = (self.page - 1) * PER_PAGE + slot + 1
        if not self.results[index] then break end
        self:row(reader, canvas, slot, index)
    end
    canvas:add(48, 732, pager{ page = self.page, pages = pages, on_page = safe(function(n)
        self.page = n
        self:rebuild()
    end) })
end

function Search:onPage(step)
    if not self.results or self.field:keyboardVisible() then return end
    local page = math.max(1, math.min(math.ceil(#self.results / PER_PAGE), self.page + step))
    if page == self.page then return end
    self.page = page
    self:rebuild()
end

function Search:onLeave()
    self:cancel()
end

router.register("reader_search", function(params) return Search:new{ params = params } end)
