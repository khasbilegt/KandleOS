--- The sentences around a selection: what goes to the AI with it. Before: whatever leads up to it.
--- After: never past the end of what is on the screen. A document that gives no text gives two "".
local Geom = require("ui/geometry")
local log = require("kandle/log")
local textutil = require("kandle/textutil")

local passage = {}

local LIMIT = 600 -- characters each side, at most
local BACK = 3    -- pages of an EPUB to start from: a chapter may open with a short one

local ENDS = { ["."] = true, ["!"] = true, ["?"] = true, ["\226\128\166"] = true }
local CJK_ENDS = { ["\227\128\130"] = true, ["\239\188\129"] = true, ["\239\188\159"] = true }
local CLOSING = { ['"'] = true, ["'"] = true, [")"] = true, ["]"] = true, ["\194\187"] = true,
                  ["\226\128\157"] = true, ["\226\128\153"] = true, ["\227\128\141"] = true, ["\227\128\143"] = true }

local function space(c) return c == " " or c == "\n" end

--- One space between words, one newline between paragraphs.
local function tidy(s)
    s = tostring(s or ""):gsub("\194\173", ""):gsub("[\t\r ]+", " "):gsub(" ?\n[\n ]*", "\n")
    return (s:gsub("^[ \n]+", ""):gsub("[ \n]+$", ""))
end

--- The index of the last character of a sentence that ends at i, or nil.
local function sentence_end(c, i)
    if c[i] == "\n" then return i end
    if not (ENDS[c[i]] or CJK_ENDS[c[i]]) then return end
    local j = i
    while CLOSING[c[j + 1]] do j = j + 1 end
    if CJK_ENDS[c[i]] or not c[j + 1] or space(c[j + 1]) then return j end
end

--- The end of s, from the start of a sentence or else of a word. more: s was cut from longer text.
function passage.before(s, more)
    local c = textutil.chars(tidy(s))
    local from = 1
    if #c > LIMIT then from, more = #c - LIMIT + 1, true end
    if more then
        local start
        for i = from, from + math.floor((#c - from) / 2) do
            local last = sentence_end(c, i)
            if last and last < #c then
                start = last + 1
                break
            end
        end
        if not start then
            start = from
            -- In the middle of a word: on to the next one. Text without spaces stays as it is.
            if from > 1 and not space(c[from - 1]) then
                for i = from, #c do
                    if space(c[i]) then
                        start = i + 1
                        break
                    end
                end
            end
        end
        from = start
    end
    return tidy(table.concat(c, "", from))
end

--- The start of s, up to the end of a sentence or else of a word.
function passage.after(s)
    local c = textutil.chars(tidy(s))
    if #c <= LIMIT then return table.concat(c) end
    local to
    for i = LIMIT, math.floor(LIMIT / 2), -1 do
        local last = sentence_end(c, i)
        if last and last <= LIMIT then
            to = last
            break
        end
    end
    if not to then
        for i = LIMIT + 1, 2, -1 do
            if space(c[i]) then
                to = i - 1
                break
            end
        end
    end
    return tidy(table.concat(c, "", 1, to or LIMIT))
end

--- crengine: from a few pages back to the selection, and from it to the last text on the screen.
local function rolling(reader, selected)
    local document = reader.document
    local page = document:getPageFromXPointer(selected.pos0)
    local ok, before, after = pcall(function()
        local first = math.max(1, page - BACK)
        local start = document:getPageXPointer(first)
        local before = start and document:getTextFromXPointers(start, selected.pos0) or ""
        -- Where the screen ends, as the search of the book has it; when that cannot be told, nothing after.
        local after, last = "", require("kandle/book_search").screen_end(reader)
        if last and document:compareXPointers(selected.pos1, last) == 1 then
            after = document:getTextFromXPointers(selected.pos1, last) or ""
        end
        return passage.before(before, first > 1), passage.after(after)
    end)
    -- Reading text took the drawn selection away.
    document:getTextFromXPointers(selected.pos0, selected.pos1, true)
    if not ok then error(before, 0) end
    return before, after
end

--- A PDF page's words in reading order, each with its box.
local function words(document, page, out)
    for _i, line in ipairs(document:getPageTextBoxes(page) or {}) do
        for j, word in ipairs(line) do
            if word.word and word.word ~= "" then
                out[#out + 1] = { text = word.word, box = word, last = j == #line }
            end
        end
    end
    return out
end

local function joined(list, from, to)
    local out = {}
    for i = from, to do
        local word = list[i]
        -- A word divided at the end of a line is one word.
        if word.last and word.text:sub(-1) == "-" and i < to then
            out[#out + 1] = word.text:sub(1, -2)
        else
            out[#out + 1] = word.text .. (i < to and " " or "")
        end
    end
    return table.concat(out)
end

local function inside(box, boxes)
    local x, y = (box.x0 + box.x1) / 2, (box.y0 + box.y1) / 2
    for _i, b in ipairs(boxes) do
        if x >= b.x and x <= b.x + b.w and y >= b.y and y <= b.y + b.h then return true end
    end
end

local function paging(reader, selected)
    local document = reader.document
    local page = selected.pos0.page
    local list = page > 1 and words(document, page - 1, {}) or {}
    local earlier = #list
    words(document, page, list)
    local first, last
    for i = earlier + 1, #list do
        if inside(list[i].box, selected.pboxes or {}) then first, last = first or i, i end
    end
    if not first then return "", "" end
    local after = ""
    -- A reflowed page's words cannot be told apart by where they are on the screen: none of them then.
    if document.configurable.text_wrap ~= 1 then
        local height = require("device").screen:getHeight()
        local to = last
        while list[to + 1] do
            local b = list[to + 1].box
            local shown = reader.view:pageToScreenTransform(page,
                Geom:new{ x = b.x0, y = b.y0, w = b.x1 - b.x0, h = b.y1 - b.y0 })
            if not shown or shown.y + shown.h > height or shown.y < 0 then break end
            to = to + 1
        end
        if to > last then after = joined(list, last + 1, to) end
    end
    -- Back to the nearest word out of sight: in two columns the foot of the first may still be below the screen.
    local from = 1
    if document.configurable.text_wrap ~= 1 then
        for i = first - 1, earlier + 1, -1 do
            if not require("kandle/book_search").word_read(reader, page, list[i].box) then
                from = i + 1
                break
            end
        end
    end
    local before = first > from and joined(list, from, first - 1) or ""
    return passage.before(before, page > 2 or from > 1), passage.after(after)
end

--- before, after
function passage.around(reader, selected)
    local ok, before, after = pcall(reader.rolling and rolling or paging, reader, selected)
    -- Only that it failed: the error may quote the book.
    if not ok then
        log.warn("no text around the selection")
        return "", ""
    end
    return before, after
end

return passage
