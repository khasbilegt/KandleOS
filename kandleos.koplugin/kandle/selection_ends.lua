--- The two ends of selected text, to move one after the other: in an EPUB letter by letter, in a PDF word by
--- word, since KOReader knows a PDF's words only. An end never passes the other one: one letter stays.
---
--- local ends = selection_ends.new(highlighter, selected, page, changed)
--- ends.edge(side)       where that end is on the screen, { x, y, h }; nil when it is on another page
--- ends.move(side, x, y, inside) to the letter nearest to that point of the screen; true if something changed.
---                       inside: an x near it that is in the word meant, see page_lines.nearest
--- side is "start" or "stop"; changed(selected) gets KOReader's new table after a move.
local Geom = require("ui/geometry")

local selection_ends = {}

local MOST = 80 -- letters looked at round a point: more than any word, less than a text without spaces

local function blank(text) return not text or text == "" or not text:find("[^%s\194\160]") end

--- EPUB and the like: places in the text are crengine's xpointers.
local function flowing(highlighter, selected, changed)
    local document = highlighter.ui.document
    local height = require("device").screen:getHeight()
    local at = { start = selected.pos0, stop = selected.pos1 }
    local ends = {}

    --- The box on the screen of the text from a to b, its first or its last one.
    local function box(a, b, last)
        local found = document:getScreenBoxesFromPositions(a, b, true)
        local one = found[last and #found or 1]
        return one and one.w > 0 and one.y + one.h > 0 and one.y < height and one or nil
    end

    function ends.edge(side)
        local a, b = at.start, at.stop
        if side == "start" then
            b = document:getNextVisibleChar(a)
        else
            a = document:getPrevVisibleChar(b)
        end
        if not a or not b then return end
        local here = box(a, b, side == "stop")
        return here and { x = side == "start" and here.x or here.x + here.w, y = here.y, h = here.h }
    end

    --- The letters of the word at x, y and the marks that touch it, each as { from, to }.
    local function letters(x, y)
        local word = document:getTextFromPositions({ x = x, y = y }, { x = x, y = y }, true)
        if not word or not word.pos0 or not word.pos1 then return {} end
        local out = {}
        local from = word.pos0
        while #out < MOST do
            local to = document:getNextVisibleChar(from)
            if not to or to == from or blank(document:getTextFromXPointers(from, to)) then break end
            out[#out + 1] = { from, to }
            from = to
        end
        local to = word.pos0
        while #out < MOST do
            from = document:getPrevVisibleChar(to)
            if not from or to == from or blank(document:getTextFromXPointers(from, to)) then break end
            table.insert(out, 1, { from, to })
            to = from
        end
        return out
    end

    function ends.move(side, x, y, inside)
        local best, off_line, off_x
        for _i, letter in ipairs(letters(inside or x, y)) do
            local here = box(letter[1], letter[2], side == "stop")
            if here then
                -- A hyphenated word is on two lines: the line first, then the letter.
                local line = y < here.y and here.y - y or y > here.y + here.h and y - here.y - here.h or 0
                local across = math.abs((side == "start" and here.x or here.x + here.w) - x)
                if not best or line < off_line or line == off_line and across < off_x then
                    best, off_line, off_x = letter, line, across
                end
            end
        end
        -- Looking for the word took away what crengine had drawn as selected.
        local function stay()
            document:getTextFromXPointers(at.start, at.stop, true)
            return false
        end
        if not best then return stay() end
        local start, stop = at.start, at.stop
        if side == "start" then
            start = best[1]
            if document:compareXPointers(start, stop) ~= 1 then start = document:getPrevVisibleChar(stop) end
        else
            stop = best[2]
            if document:compareXPointers(start, stop) ~= 1 then stop = document:getNextVisibleChar(start) end
        end
        if not start or not stop or start == at.start and stop == at.stop then return stay() end
        -- true: crengine draws it selected.
        local text = document:getTextFromXPointers(start, stop, true)
        if not text then return stay() end
        at.start, at.stop = start, stop
        changed({ text = text, pos0 = start, pos1 = stop,
                  sboxes = document:getScreenBoxesFromPositions(start, stop, true) })
        return true
    end

    return ends
end

--- PDF and DjVu: places are points of the page, and KOReader takes the words they are on.
local function fixed(highlighter, selected, page, changed)
    local document, view = highlighter.ui.document, highlighter.view
    -- A reflowed page has other coordinates than its words.
    if document.configurable.text_wrap == 1 or not page then return end
    local at, shown = {}, {}

    local function measure(boxes)
        local first, last = boxes and boxes[1], boxes and boxes[#boxes]
        if not first then return false end
        local middle = function(box) return box.y + box.h / 2 end
        shown = { start = first, stop = last }
        at.start = { x = first.x + 0.5, y = middle(first) }
        at.stop = { x = last.x + last.w - 0.5, y = middle(last) }
        for _side, pos in pairs(at) do
            pos.page, pos.zoom, pos.rotation = page, selected.pos0.zoom, selected.pos0.rotation
        end
        return true
    end
    if not measure(selected.sboxes) then return end

    local ends = {}
    function ends.edge(side)
        local box = shown[side]
        local here = view:pageToScreenTransform(page, Geom:new{ x = box.x, y = box.y, w = box.w, h = box.h })
        return here and { x = side == "start" and here.x or here.x + here.w, y = here.y, h = here.h }
    end

    function ends.move(side, x, y)
        local pos = view:screenToPageTransform(Geom:new{ x = x, y = y, w = 0, h = 0 })
        if not pos or pos.page ~= page then return false end
        local start, stop = side == "start" and pos or at.start, side == "stop" and pos or at.stop
        if document:comparePositions(start, stop) == -1 then return false end
        local found = document:getTextFromPositions(start, stop)
        if not found or blank(found.text) or not found.sboxes or not found.sboxes[1] then return false end
        local a, b = shown.start, shown.stop
        measure(found.sboxes)
        local same = function(one, two) return one.x == two.x and one.y == two.y and one.w == two.w end
        if same(a, shown.start) and same(b, shown.stop) then return false end
        found.pos0, found.pos1 = at.start, at.stop
        view.highlight.temp[page] = found.sboxes
        changed(found)
        return true
    end
    return ends
end

--- nil where the ends cannot be moved: a scan without words, a reflowed PDF.
function selection_ends.new(highlighter, selected, page, changed)
    if blank(selected.text) then return end
    if highlighter.ui.paging then return fixed(highlighter, selected, page, changed) end
    return flowing(highlighter, selected, changed)
end

return selection_ends
