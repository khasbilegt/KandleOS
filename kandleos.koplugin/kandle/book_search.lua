--- Searching the open book, up to the end of what is on the screen and not one character further.
--- read() is for the AI and runs in a forked child with its own copy of the document: it may be slow, and
--- it draws, saves and logs nothing. go(), snippet() and row_text() show what was found.
--- The words searched for and the book's text are never logged, so engine errors are not passed on.
local textutil = require("kandle/textutil")
local format = require("kandle/format")

local book_search = {
    -- Hits asked of crengine at once: its search takes much longer than in proportion beyond this.
    MAX_HITS = 5000,
}

local BEFORE, AFTER = 300, 500 -- characters of context each side, at most
local EACH = 4                 -- places from the start of the book, and as many from where the reader is
local AROUND = 3               -- pages of an EPUB to take a context from
local FLAGS = 0x00FF           -- as readersearch.lua: all foldings but diacritics; not whole words
local TAIL = 200               -- hits asked for backwards, when there are more than MAX_HITS
local ROW = 70                 -- characters of a row within which the found words end
local ELLIPSIS = "\226\128\166"
local SHOWING = 16             -- units of a scrolled line that must be on the screen for it to count
local MARK_SHOWN_S = 4         -- how long the found words stay marked on the page

local ENDS = { ["."] = true, ["!"] = true, ["?"] = true, [ELLIPSIS] = true,
               ["\227\128\130"] = true, ["\239\188\129"] = true, ["\239\188\159"] = true }
local CLOSING = { ['"'] = true, ["'"] = true, [")"] = true, ["]"] = true, ["\194\187"] = true,
                  ["\226\128\157"] = true, ["\226\128\153"] = true }

local function none() return { total = 0, places = {} } end

local function chars(s) return textutil.chars(s) end

local function flat(s)
    return ((s or ""):gsub("\194\173", ""):gsub("\194\160", " "):gsub("%s+", " "))
end

local function trim(s) return (s:match("^%s*(.-)%s*$")) end

local function lower_start(s)
    if s:match("^%l") then return true end
    local b1, b2 = s:byte(1, 2)
    -- Lower-case Cyrillic, the Mongolian two included.
    return b1 == 208 and b2 >= 176 or b1 == 209 or b1 == 211 and b2 == 169 or b1 == 210 and b2 == 175
end

local function space(c) return c == " " or c == "\n" end

--- One space between words, one newline between paragraphs; the ends are kept, for they tell whether a
--- space stands between the context and the found words.
local function tidy(s)
    return (tostring(s or ""):gsub("\194\173", ""):gsub("[\t\r ]+", " "):gsub(" ?\n[\n ]*", "\n"))
end

--- The index of the last character of a sentence that ends at i, or nil.
local function sentence_end(c, i)
    if c[i] == "\n" then return i end
    if not ENDS[c[i]] then return end
    local j = i
    while CLOSING[c[j + 1]] do j = j + 1 end
    if not c[j + 1] or space(c[j + 1]) then return j end
end

--- The end of s, at most `limit` characters: from the start of a sentence, or else of a word.
local function cut_before(s, limit)
    local c = chars(tidy(s))
    local from = math.max(1, #c - limit + 1)
    if from > 1 then
        local start
        for i = from - 1, from + math.floor((#c - from) / 2) do
            local last = sentence_end(c, i)
            if last and last < #c then
                start = last + 1
                break
            end
        end
        if not start and not space(c[from - 1]) then
            for i = from, #c do
                if space(c[i]) then
                    start = i + 1
                    break
                end
            end
        end
        from = start or from
    end
    return (table.concat(c, "", from):gsub("^[ \n]+", ""))
end

--- The start of s, at most `limit` characters: up to the end of a sentence, or else of a word.
local function cut_after(s, limit)
    local c = chars(tidy(s))
    local to = #c
    if #c > limit then
        to = nil
        for i = limit, math.floor(limit / 2), -1 do
            local last = sentence_end(c, i)
            if last and last <= limit then
                to = last
                break
            end
        end
        if not to then
            for i = limit + 1, 2, -1 do
                if space(c[i]) then
                    to = i - 1
                    break
                end
            end
        end
        to = to or limit
    end
    return (table.concat(c, "", 1, to):gsub("[ \n]+$", ""))
end

--- Which of n hits (in book order) become places: the first EACH and the last EACH, a hit that the context
--- of one already taken holds being left out. make(i) -> place; gap(i, j): characters between two hits.
local function choose(n, gap, make)
    local front, back, last = {}, {}, 0
    local i = 1
    while i <= n and #front < EACH do
        local prior = front[#front]
        if not prior or gap(last, i) >= #chars(prior.after) then
            front[#front + 1], last = make(i), i
        end
        i = i + 1
    end
    local first
    for j = n, i, -1 do
        if #back >= EACH then break end
        local later = back[#back]
        if (not later or gap(j, first) >= #chars(later.before))
                and gap(last, j) >= #chars(front[#front].after) then
            back[#back + 1], first = make(j), j
        end
    end
    for k = #back, 1, -1 do front[#front + 1] = back[k] end
    return front
end

--- The chapter a hit is in: the last entry of the contents at or before it.
local function chapter_at(reader, is_before)
    local title
    reader.toc:fillToc()
    for _i, entry in ipairs(reader.toc.toc or {}) do
        if is_before(entry) then title = entry.title end
    end
    return format.chapter(title, require("kandle/gettext"))
end

local function label(reader, at, page)
    return reader.annotation and reader.annotation:getPageRef(at, page) or page
end

local function count_plain(s, q)
    local n, at = 0, 1
    while true do
        local from, to = s:find(q, at, true)
        if not from then return n end
        n, at = n + 1, to + 1
    end
end

local function lower(s)
    return require("util").stringLower(s)
end

-- EPUB and the other formats crengine lays out.

--- The end of the last word of the book, walking on from `from`, which is near it.
local function book_end(document, from)
    for _i = 1, 5000 do
        local next = from and document:getNextVisibleWordEnd(from)
        if not next or document:compareXPointers(from, next) ~= 1 then return from end
        from = next
    end
end

--- The end of the last text on the screen: what ends after it has not been read. nil when not certain.
--- Also returns the last page shown.
local function screen_end(reader)
    local document, screen = reader.document, require("device").screen
    local page_view = reader.view.view_mode == "page"
    -- The engine's own: CreDocument's puts the text into the debug log.
    local shown = document._document:getTextFromPositions(0, 0, screen:getWidth(), screen:getHeight(), false, false)
    local last = shown and shown.pos1
    local page = document:getCurrentPage()
    if page_view then
        -- The first page that is not on the screen. Two columns may be numbered as one page or as two, so
        -- it is asked, not counted.
        local next, start = page + 1, nil
        while next <= document:getPageCount() do
            start = document:getPageXPointer(next)
            if not start then return end
            if not document:isXPointerInCurrentPage(start) then break end
            next, start = next + 1, nil
        end
        page = next - 1
        if not start then
            -- The last page: all of it is on the screen, though the corner asked about may be white.
            last = book_end(document, document:getPageXPointer(document:getCurrentPage()))
        else
            -- The last place found may be on the next page: no further than where that starts.
            local order = last and document:compareXPointers(start, last)
            if not last or order == 1 then
                last = start
            elseif not order then
                return
            end
        end
    else
        -- Whole words are found: a word divided at the foot of the screen ends below it.
        local height = screen:getHeight() - require("kandle/units").u(SHOWING)
        local steps = 0
        while last do
            local prior = document:getPrevVisibleChar(last)
            local y = prior and document:getScreenPositionFromXPointer(prior)
            if not y then return end
            if y < height then break end
            steps = steps + 1
            if steps > 400 then return end
            last = prior
        end
        page = last and document:getPageFromXPointer(last)
    end
    if last and page then return last, page end
end

local function crengine(reader, query)
    local document = reader.document
    local limit, last_page = screen_end(reader)
    if not limit then return none() end
    -- The engine's own, not CreDocument's: that one puts the words into the debug log.
    local engine = document._document

    local function seen(hit)
        local order = document:compareXPointers(hit["end"], limit)
        if order ~= 1 and order ~= 0 then return false end
        if reader.view.view_mode ~= "page" then return true end
        return document:getPageFromXPointer(hit.start) <= last_page
    end

    local found = engine:findAllText(query, true, false, book_search.MAX_HITS, true, 0, FLAGS) or {}
    local hits = {}
    -- The book's own list of contents is made of links and names chapters still to come: what is found in a
    -- link counts only when there is nothing else.
    local linked = {}
    local function add(hit)
        local list = hit.start:find("/a[%[/]") and linked or hits
        list[#list + 1] = { start = hit.start, ["end"] = hit["end"] }
    end
    for _i, hit in ipairs(found) do
        if seen(hit) then add(hit) end
    end
    local total = #hits

    -- So many that the engine stopped before the reader's place: the latest ones are looked for backwards
    -- from here, and the number is counted in the text itself.
    local final = found[#found]
    if #found >= book_search.MAX_HITS and final and seen(final) then
        local tail = engine:findText(query, 0, true, true, false, TAIL, FLAGS) or {}
        if document.clearSelection then document:clearSelection() end
        local later = {}
        for _i, hit in ipairs(tail) do
            if seen(hit) and document:compareXPointers(final.start, hit.start) == 1 then later[#later + 1] = hit end
        end
        table.sort(later, function(a, b) return document:compareXPointers(a.start, b.start) == 1 end)
        for _i, hit in ipairs(later) do add(hit) end
        local text = document:getTextFromXPointers(document:getPageXPointer(1), limit) or ""
        total = math.max(#hits, count_plain(lower(flat(text)), lower(query)))
    end

    if #hits == 0 then hits, total = linked, #linked end

    local function page_of(hit)
        hit.page = hit.page or document:getPageFromXPointer(hit.start)
        return hit.page
    end

    local function text(from, to)
        local order = document:compareXPointers(from, to)
        if order ~= 1 then return "" end
        return document:getTextFromXPointers(from, to) or ""
    end

    local function gap(i, j)
        local a, b = hits[i], hits[j]
        if page_of(b) - page_of(a) > AROUND then return math.huge end
        return #chars(text(a["end"], b.start))
    end

    local function make(i)
        local hit = hits[i]
        local page = page_of(hit)
        local from = document:getPageXPointer(math.max(1, page - AROUND))
        local to = limit
        if page + AROUND <= document:getPageCount() then
            local further = document:getPageXPointer(page + AROUND)
            if further and document:compareXPointers(further, limit) == 1 then to = further end
        end
        return {
            start = hit.start, ["end"] = hit["end"], page = page,
            label = label(reader, hit.start, page),
            chapter = chapter_at(reader, function(entry)
                if not entry.xpointer then return false end
                local order = document:compareXPointers(entry.xpointer, hit.start)
                return order == 1 or order == 0
            end),
            before = from and cut_before(text(from, hit.start), BEFORE) or "",
            match = trim(flat(text(hit.start, hit["end"]))),
            after = cut_after(text(hit["end"], to), AFTER),
        }
    end

    return { total = total, places = choose(#hits, gap, make) }
end

book_search.screen_end = screen_end -- kandle/passage stops where the search does

-- PDF and DjVu.

local function last_visible(reader)
    local view = reader.view
    if not view.page_scroll then return view.state.page end
    local last
    for _i, page in ipairs(view:getCurrentPageList()) do last = math.max(last or page, page) end
    return last
end

--- Whether a word of the last page can have been read: it is on the screen or was scrolled past, neither
--- below it nor right of it. Each word is asked by itself: in two columns, or with a running head written
--- last, the file's order says nothing about the screen.
function book_search.word_read(reader, page, box)
    local screen = require("device").screen
    local shown = reader.view:pageToScreenTransform(page, require("ui/geometry"):new{
        x = box.x0, y = box.y0, w = box.x1 - box.x0, h = box.y1 - box.y0 })
    return shown ~= nil and shown.y + shown.h <= screen:getHeight() and shown.x + shown.w / 2 <= screen:getWidth()
end

--- The words read, pages 1..last, in reading order: { text, glue (what follows it), page, box }. Where words
--- not read were left out the glue is a line break, which no query matches.
local function page_words(reader, last)
    local document = reader.document
    local util = require("util")
    local out = {}
    local function cjk(word) return word and util.hasCJKChar(word) end
    for page = 1, last do
        local first = #out
        for _i, line in ipairs(document:getPageTextBoxes(page) or {}) do
            for j, box in ipairs(line) do
                local word = box.word and flat(box.word)
                if word and word ~= "" then
                    local prior = out[#out]
                    if prior and cjk(prior.text) and cjk(word) then prior.glue = "" end
                    local item = { text = word, glue = " ", page = page, box = box }
                    -- A word divided at the end of a line is one word.
                    if j == #line and #word > 1 and word:sub(-1) == "-" then
                        item.text, item.glue = word:sub(1, -2), ""
                    end
                    out[#out + 1] = item
                end
            end
        end
        if page == last then
            -- A reflowed page's words cannot be told apart by where they are: none of them then.
            local reflowed = document.configurable.text_wrap == 1
            local kept = first
            for i = first + 1, #out do
                local word = out[i]
                out[i] = nil
                if not reflowed and book_search.word_read(reader, page, word.box) then
                    kept = kept + 1
                    out[kept] = word
                elseif out[kept] then
                    out[kept].glue = "\n"
                end
            end
        end
    end
    return out
end

--- How many bytes of `word` make up the first `n` bytes of its folded form.
local function unfolded(word, n)
    local size, bytes = 0, 0
    for _i, c in ipairs(chars(word)) do
        if size >= n then break end
        size, bytes = size + #lower(c), bytes + #c
    end
    return bytes
end

local function paging(reader, query)
    local document = reader.document
    local last = last_visible(reader)
    if not last then return none() end
    local words = page_words(reader, last)

    local folded, starts, cache, size = {}, {}, {}, 0
    for i, word in ipairs(words) do
        local low = cache[word.text]
        if not low then
            low = lower(word.text)
            cache[word.text] = low
        end
        starts[i], word.size = size + 1, #low
        folded[#folded + 1] = low
        folded[#folded + 1] = word.glue
        size = size + #low + #word.glue
    end
    local haystack, needle = table.concat(folded), lower(query)

    --- The word that byte `at` of the haystack belongs to.
    local function word_at(at)
        local low, high = 1, #words
        while low < high do
            local mid = math.floor((low + high + 1) / 2)
            if starts[mid] <= at then low = mid else high = mid - 1 end
        end
        return low
    end

    local hits, at = {}, 1
    while needle ~= "" do
        local from, to = haystack:find(needle, at, true)
        if not from then break end
        hits[#hits + 1] = { from = from, to = to, i = word_at(from), j = word_at(to) }
        at = to + 1
    end

    local function joined(from, to)
        local out = {}
        for i = from, to do out[#out + 1] = words[i].text .. (i < to and words[i].glue or "") end
        return table.concat(out)
    end

    --- The bytes of the first and last word before the match, and up to its end.
    local function inside(hit)
        local head = math.min(#words[hit.i].text, unfolded(words[hit.i].text, hit.from - starts[hit.i]))
        local tail = math.min(#words[hit.j].text, unfolded(words[hit.j].text, hit.to - starts[hit.j] + 1))
        return head, tail
    end

    local function parts(hit)
        local head, tail = inside(hit)
        local whole = joined(hit.i, hit.j)
        return head, tail, whole:sub(head + 1, #whole - (#words[hit.j].text - tail))
    end

    local function gap(a, b)
        a, b = hits[a], hits[b]
        if b.i - a.j > AFTER then return math.huge end
        local n = 0
        for i = a.j, b.i do n = n + #chars(words[i].text) + #words[i].glue end
        local head = inside(b)
        local _, tail = inside(a)
        return n - tail - (#words[b.i].text - head) - #words[b.i].glue
    end

    local function make(index)
        local hit = hits[index]
        local head, tail, match = parts(hit)
        local page = words[hit.i].page
        local boxes = {}
        for i = hit.i, hit.j do
            if words[i].page == page then
                local box = words[i].box
                boxes[#boxes + 1] = { x = box.x0, y = box.y0, w = box.x1 - box.x0, h = box.y1 - box.y0 }
            end
        end
        --- The contents name only a page. An entry of the hit's own page counts when its words stand before the
        --- hit; when they are not found, only on a page read to its end: below the screen it is not read.
        local function before_hit(entry)
            if not entry.page or entry.page > page then return false end
            if entry.page < page then return true end
            local top = hit.i
            while top > 1 and words[top - 1].page == page do top = top - 1 end
            local title = lower(trim(flat(entry.title)))
            local from = title ~= "" and haystack:find(title, starts[top], true)
            if from then return from <= hit.from end
            return page < last
        end
        local first, final = math.max(1, hit.i - BEFORE), math.min(#words, hit.j + AFTER)
        local before = words[hit.i].text:sub(1, head)
        if hit.i > first then before = joined(first, hit.i - 1) .. words[hit.i - 1].glue .. before end
        local after = words[hit.j].text:sub(tail + 1)
        if hit.j < final then after = after .. words[hit.j].glue .. joined(hit.j + 1, final) end
        return {
            start = page, boxes = boxes, page = page,
            label = label(reader, page, page),
            chapter = chapter_at(reader, before_hit),
            before = cut_before(before, BEFORE),
            match = match,
            after = cut_after(after, AFTER),
        }
    end

    return { total = #hits, places = choose(#hits, gap, make) }
end

--- The `search` of kandle/ai: { total, places } of the query in what has been read, any case, anywhere in a
--- word. Nothing for less than two characters, or when where the screen ends cannot be told.
function book_search.read(reader, query)
    query = trim(flat(tostring(query or "")))
    if #chars(query) < 2 then return none() end
    local ok, result = pcall(reader.rolling and crengine or paging, reader, query)
    if not ok then error("the book search failed", 0) end
    return result
end

--- The snippet of one of KOReader's hits and the byte range of the found words in it.
function book_search.snippet(item)
    local before, after = flat(item.prev_text), flat(item.next_text)
    local word = flat((item.matched_word_prefix or "") .. (item.matched_text or "") .. (item.matched_word_suffix or ""))
    word, before, after = trim(word), trim(before), trim(after)
    local cut = false
    while #before > 70 do -- the found words must stay within the two lines
        local rest = before:match("^%S+ (.*)$")
        if not rest then break end
        before, cut = rest, true
    end
    if before ~= "" then
        if cut or lower_start(before) then before = ELLIPSIS .. before end
        before = before .. " "
    end
    local head = before .. word
    if after ~= "" then
        head = head .. (after:match("^%p") and "" or " ") .. after
        if not after:match("[%.!?\"]$") and not after:match("\226\128\157$") then head = head .. ELLIPSIS end
    end
    return head, { { #before + 1, #before + #word } }
end

--- A place's text for passage_row: from the start of its sentence when the found words are still within
--- the two lines then, else from a few words before them. No marks, as drawn.
function book_search.row_text(place)
    local before = chars((flat(place.before):gsub("^ ", "")))
    local match = flat(place.match)
    local after = flat(place.after):gsub(" $", "")
    local room = ROW - #chars(match)

    local from = 1
    for i = #before, 1, -1 do
        local last = sentence_end(before, i)
        if last and last < #before then
            from = last + 1
            break
        end
    end
    while before[from] == " " do from = from + 1 end
    local head, cut = table.concat(before, "", from), false
    if #before - from + 1 > room then
        local first = math.max(1, #before - math.max(0, room) + 1)
        while first <= #before and first > 1 and before[first - 1] ~= " " do first = first + 1 end
        head, cut = table.concat(before, "", first), true
    end
    if head ~= "" and (cut or lower_start(head)) then head = ELLIPSIS .. head end

    -- cut_after drops nothing at the start, so a space after the found words stays.
    local out = head .. match .. cut_after(after, 160)
    local done = out:match("[%.!?\"]$") or out:match("\226\128\157$") or out:match(ELLIPSIS .. "$")
    if not done then out = out .. ELLIPSIS end
    return out, nil
end

--- To a hit: the sheets close, "back" will return, and the found words are marked for a moment.
function book_search.go(item)
    local UIManager = require("ui/uimanager")
    local Event = require("ui/event")
    local router = require("kandle/router")
    local log = require("kandle/log")
    local function book() return require("apps/reader/readerui").instance end
    local function safe(fn)
        return function() log.try("search", fn) end
    end
    router.clear()
    UIManager:nextTick(safe(function()
        local reader = book()
        if not reader then return end
        reader.link:addCurrentLocationToStack() -- so "back" returns
        if reader.rolling then
            reader:handleEvent(Event:new("GotoXPointer", item.start)) -- no marker in the margin
            reader.document:getTextFromXPointers(item.start, item["end"], true) -- marks the words
        else
            local page, boxes = item.start, {}
            reader:handleEvent(Event:new("GotoPage", page))
            for i, box in ipairs(item.boxes or {}) do
                boxes[i] = reader.document:nativeToPageRectTransform(page, box)
            end
            reader.view.highlight.temp[page] = boxes
        end
        UIManager:setDirty(reader.dialog, "ui")
        UIManager:scheduleIn(MARK_SHOWN_S, safe(function()
            if book() ~= reader or reader.highlight.hold_pos then return end
            if reader.rolling then
                reader.document:clearSelection()
            else
                reader.view.highlight.temp = {}
            end
            UIManager:setDirty(reader.dialog, "ui")
        end))
    end))
end

-- For dev/tests.
book_search.cut_before, book_search.cut_after, book_search.choose = cut_before, cut_after, choose

return book_search
