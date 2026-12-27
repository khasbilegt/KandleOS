--- Library grid cell: the book on its line, and its name in two lines.
--- book_cell{ id, book, read, note, w = 144, on_tap }  -- height is book_cell.height(w)
--- note: words that take the name's second line ("Opening", "Cannot open here").
local Tap = require("kandle/ui/tap")
local Book = require("kandle/ui/book")
local Text = require("kandle/ui/text")
local theme = require("kandle/theme")

local GAP, LINE = 3, 22

local cell = {}

function cell.height(w) return Book.height(w) + GAP + 2 * LINE end

--- Where the name stands in a cell, in units from its top, and how high it is.
function cell.name(w) return Book.height(w) + GAP, 2 * LINE end

return setmetatable(cell, { __call = function(_self, o)
    local w = o.w or 144
    local tap = Tap:new{ id = o.id, label = o.book.title, w = w, h = cell.height(w), on_tap = o.on_tap }
    tap:add(0, 0, Book:new{ book = o.book, w = w, read = o.read })
    local y = cell.name(w)
    tap:add(0, y, Text:new{ text = o.book.title, family = "serif", size = 17, lh = LINE, width = w,
                            lines = o.note and 1 or 2 })
    if o.note then
        tap:add(0, y + LINE, Text:new{ text = o.note, size = 15, lh = LINE, width = w, color = theme.color("soft") })
    end
    return tap
end })
