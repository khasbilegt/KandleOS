--- kandle/ui/page_lines.nearest: which line a finger means, in columns, beside a large first letter and past
--- the ends of a line. Boxes as crengine gives them: one for each line of each column.
package.preload["ui/geometry"] = package.preload["ui/geometry"] or function() return {} end
package.preload["logger"] = package.preload["logger"] or function() return { info = print, warn = print, err = print } end
local page_lines = require("kandle/ui/page_lines")

local function box(name, x, right, y, bottom) return { name = name, x = x, y = y, w = right - x, h = bottom - y } end

--- The name of the line that is meant at x, y; the x to look at has to be on it.
local function line_at(boxes, x, y)
    local _x, middle, inside = page_lines.nearest({ boxes = boxes }, x, y)
    local found
    for _i, b in ipairs(boxes) do
        if middle == b.y + b.h / 2 and inside >= b.x and inside <= b.x + b.w then
            eq(nil, found)
            found = b.name
        end
    end
    return found
end

describe("the line a finger means", function()
    local plain = { box("one", 99, 1137, 91, 157), box("two", 99, 1137, 157, 223), box("short", 99, 230, 223, 289),
                    box("head", 500, 740, 340, 440), box("next", 99, 1137, 480, 546) }

    it("is the one under it, and never beyond its end", function()
        eq("two", line_at(plain, 700, 160))
        eq("two", line_at(plain, 1236, 190))
        eq("two", line_at(plain, 3, 190))
        eq("short", line_at(plain, 900, 250))
        eq("next", line_at(plain, 600, 1500))
        eq("one", line_at(plain, 600, 5))
        eq("head", line_at(plain, 150, 390))
        local x, _y, inside = page_lines.nearest({ boxes = plain }, 1200, 190)
        eq(1137, x)
        eq(true, inside < 1130 and inside > 1110)
    end)

    it("stays in its column", function()
        local list = { box("intro", 99, 1137, 20, 86) }
        for i = 0, 5 do list[#list + 1] = box("left" .. i, 103, 312, 95 + 52 * i, 147 + 52 * i) end
        list[#list].w = 60 -- the last line of the cell is short
        for i = 0, 13 do list[#list + 1] = box("right" .. i, 319, 1132, 95 + 42 * i, 137 + 42 * i) end
        list[#list + 1] = box("after", 99, 1137, 700, 766)
        for i = 0, 5 do
            for y = 96 + 52 * i, 146 + 52 * i, 5 do eq("left" .. i, line_at(list, 150, y)) end
        end
        for i = 0, 4 do eq("left" .. i, line_at(list, 310, 100 + 52 * i)) end
        for i = 0, 13 do eq("right" .. i, line_at(list, 330, 100 + 42 * i)) end
        eq("left5", line_at(list, 230, 380)) -- past its end, beside the other column
        eq("left5", line_at(list, 200, 520)) -- below the end of the column
        eq("right13", line_at(list, 1200, 670))
        eq("after", line_at(list, 150, 695))
        eq("left3", line_at(list, 40, 260))
    end)

    it("is every line beside a large first letter", function()
        local list = { box("cap", 99, 224, 91, 267) }
        for i = 0, 2 do list[#list + 1] = box("line" .. i, 224, 1137, 91 + 66 * i, 157 + 66 * i) end
        list[#list + 1] = box("under", 99, 1137, 289, 355)
        list[#list + 1] = box("end", 99, 925, 355, 421)
        for i = 0, 2 do
            for _, x in ipairs({ 230, 700, 1230 }) do eq("line" .. i, line_at(list, x, 95 + 66 * i)) end
        end
        eq("cap", line_at(list, 150, 200))
        eq("end", line_at(list, 1100, 390))
        -- With white between the lines, as in a PDF.
        local loose = { box("cap", 99, 224, 91, 289) }
        for i = 0, 2 do loose[#loose + 1] = box("line" .. i, 230, 1137, 95 + 66 * i, 140 + 66 * i) end
        eq("line0", line_at(loose, 700, 145))
        eq("line1", line_at(loose, 700, 157))
    end)

    it("is in its own column of a page whose columns are not level", function()
        local list = {}
        for i = 0, 9 do
            list[#list + 1] = box("a" .. i, 60, 560, 100 + 40 * i, 128 + 40 * i)
            list[#list + 1] = box("b" .. i, 640, 1140, 110 + 40 * i, 138 + 40 * i)
        end
        eq("a3", line_at(list, 300, 251)) -- between two lines of a, on a line of b
        eq("b2", line_at(list, 800, 221))
        list[7].w = 90 -- a3 ends early
        eq("a3", line_at(list, 540, 235))
    end)

    it("is nothing without text", function()
        local x, y, inside = page_lines.nearest({}, 5, 6)
        eq(5, x); eq(6, y); eq(5, inside)
    end)
end)
