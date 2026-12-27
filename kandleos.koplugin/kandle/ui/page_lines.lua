--- Where the lines of the open page are, so that whatever lies over a book ends between two lines, not
--- through one. Screen pixels, measured through the document.
local Geom = require("ui/geometry")
local log = require("kandle/log")

local page_lines = {}

local function boxes(reader)
    local document = reader.document
    local Screen = require("device").screen
    if reader.rolling then
        -- true: the text is only read, nothing is drawn selected.
        local found = document:getTextFromPositions({ x = 0, y = 0 },
            { x = Screen:getWidth(), y = Screen:getHeight() }, true)
        return found and found.sboxes or {}
    end
    -- A reflowed page has its own coordinates; a scan has no text to measure.
    if document.configurable.text_wrap == 1 then return {} end
    local out = {}
    for _i, page in ipairs(reader.view:getCurrentPageList()) do
        for _j, line in ipairs(document:getPageTextBoxes(page) or {}) do
            local box = reader.view:pageToScreenTransform(page, Geom:new{ x = line.x0, y = line.y0,
                w = line.x1 - line.x0, h = line.y1 - line.y0 })
            if box then out[#out + 1] = box end
        end
    end
    return out
end

--- The page's lines as { top, bottom, left, right }, from the top down: what stands side by side, in columns or beside a
--- large first letter, is one. Empty when unknown. boxes: each line of each column by itself, for nearest().
function page_lines.get(reader)
    if not reader then return {} end
    local ok, list = log.try("page lines", boxes, reader)
    if not ok then return {} end
    table.sort(list, function(a, b) return a.y + a.h / 2 < b.y + b.h / 2 end)
    local lines = { boxes = {} }
    for _i, box in ipairs(list) do
        local line = lines[#lines]
        if box.h > 0 and box.w > 0 then
            lines.boxes[#lines.boxes + 1] = box
            if line and box.y + box.h / 2 < line.bottom then
                line.top, line.bottom = math.min(line.top, box.y), math.max(line.bottom, box.y + box.h)
                line.left, line.right = math.min(line.left, box.x), math.max(line.right, box.x + box.w)
            else
                lines[#lines + 1] = { top = box.y, bottom = box.y + box.h, left = box.x, right = box.x + box.w }
            end
        end
    end
    return lines
end

--- How far x, y is from a box, across and down; 0 within it.
local function away(box, x, y)
    return math.max(box.x - x, x - box.x - box.w, 0), math.max(box.y - y, y - box.y - box.h, 0)
end

--- The box nearest to x, y, the row before the column; only: those it may be.
local function closest(boxes, x, y, only)
    local best, best_dx, best_dy
    for _i, box in ipairs(boxes) do
        if not only or only(box) then
            local dx, dy = away(box, x, y)
            if not best or dy < best_dy or dy == best_dy and (dx < best_dx or dx == best_dx and box.h < best.h) then
                best, best_dx, best_dy = box, dx, dy
            end
        end
    end
    return best, best_dx, best_dy
end

local function over(a, b) return a.x < b.x + b.w - 1 and b.x < a.x + a.w - 1 end
local function beside(a, b) return a.y < b.y + b.h - 1 and b.y < a.y + a.h - 1 and not over(a, b) end
local function tall(a, b) return a.h > 1.5 * b.h end

--- The line that x, y means. On a line that one; past its end or before its start still that one; else the
--- nearest above or below, in the column where the point is.
local function meant(boxes, x, y)
    local best, best_dx = closest(boxes, x, y)
    if not best or best_dx == 0 then return best end
    local own, _dx, own_dy = closest(boxes, x, y, function(box) return (away(box, x, y)) == 0 end)
    if not own then return best end
    -- A large first letter reaches over several lines: between two of them it is not what is meant.
    if tall(best, own) and own_dy <= own.h / 2 then return own end
    for _i, box in ipairs(boxes) do
        -- Something stands beside the point's own line, and the nearest line is under or over that: a column
        -- of its own.
        if beside(box, own) and over(box, best) and not tall(box, own) then
            return (closest(boxes, x, y, function(other) return over(other, own) end))
        end
    end
    return best
end

--- The point of the text nearest to x, y: in the middle of a line, not beyond its ends. There KOReader takes
--- the first word of the next line, or of the next page, and already from the middle of the last letter on.
--- Also returns an x on that line that is surely inside a word of it.
function page_lines.nearest(lines, x, y)
    local line = meant(lines.boxes or {}, x, y)
    if not line then return x, y, x end
    local right = line.x + line.w
    local inside = math.min(right - 0.2 * line.h, x)
    return math.max(line.x, math.min(right, x)), line.y + line.h / 2, math.max(line.x + 1, inside)
end

--- y moved up (step -1) or down (step 1) until it cuts no line.
function page_lines.clear_of(lines, y, step)
    local moved = true
    while moved do
        moved = false
        for _i, line in ipairs(lines) do
            if line.top < y and line.bottom > y then
                y, moved = step < 0 and line.top or line.bottom, true
            end
        end
    end
    return y
end

return page_lines
