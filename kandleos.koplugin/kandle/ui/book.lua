--- A book as it lies on a table: its cover, the edge of its pages at the right and at the foot, and the line it
--- stands on, thick as far as the book is read (design TabLibrary). A dot at the start of the line: not begun;
--- at its end: finished.
--- Every book has the same room; its cover fills the width in its own proportions and stands at the room's foot.
--- Book:new{ book, w = 144, titled = true, read = 0..1 }   -- read = nil: no line (a book that does not open)
--- w is all of the width; the height is Book.height(w).
local Widget = require("ui/widget/widget")
local Blitbuffer = require("ffi/blitbuffer")
local Geom = require("ui/geometry")
local Cover = require("kandle/ui/cover")
local theme = require("kandle/theme")
local units = require("kandle/units")

local Book = Widget:extend{ book = nil, w = 144, titled = true, read = nil }

local UNDER = 13 -- units from the foot of the book to the end of the line's room
local LINE = 8   -- to the middle of the line

--- Width of the cover, the height of its room and the depth of the pages, in units.
local function measures(w)
    local depth = math.min(10, math.max(7, w * 0.075))
    local cover = math.floor(w - depth + 0.5)
    return cover, math.floor(cover * Cover.TALLEST + 0.5), depth
end

function Book.height(w)
    local _cover, room, depth = measures(w)
    return room + depth / 2 + UNDER
end

function Book:init()
    self.cover_w, self.room, self.depth = measures(self.w)
    self.cover = Cover:new{ book = self.book, w = self.cover_w, h = self.room, titled = self.titled }
end

function Book:getSize()
    return Geom:new{ w = units.u(self.w), h = units.u(Book.height(self.w)) }
end

--- The pages, column by column at the side and row by row at the foot. White paper in every theme, as the cover
--- is a print; the outline and the gap beside the cover are the theme's, to stand out from its ground.
function Book:paintPages(bb, x, y, w, h, depth, drop)
    local u, turned = units.u, theme.compensate()
    local white, black = Blitbuffer.Color8(turned and 0 or 0xff), Blitbuffer.Color8(turned and 0xff or 0)
    local ink, ground = theme.color("ink"), theme.color("paper")
    local edge, gap, thin = math.max(1, u(1.5)), math.max(1, u(1.2)), math.max(1, u(0.7))
    local function sheet(at, whole) -- the two sheets seen between the covers
        for _i, part in ipairs({ 0.33, 0.66 }) do
            local from = math.floor(whole * part + 0.5)
            if at >= from and at < from + thin then return true end
        end
    end
    for j = 0, drop - 1 do
        local left = math.floor(j * depth / drop)
        bb:paintRect(x + left, y + h + j, w, 1, j < gap and ground or sheet(j, drop) and black or white)
        bb:paintRect(x + left, y + h + j, edge, 1, ink)
    end
    for i = 0, depth - 1 do
        local down = math.floor(i * drop / depth)
        bb:paintRect(x + w + i, y + down, 1, h, i < gap and ground or sheet(i, depth) and black or white)
        bb:paintRect(x + w + i, y + down, 1, edge, ink)
        bb:paintRect(x + w + i, y + h + down, 1, math.min(edge, drop - down), ink)
    end
    bb:paintRect(x + w + depth - edge, y + drop, edge, h, ink)
    bb:paintRect(x + depth - edge, y + h + drop - edge, w + edge, edge, ink)
end

function Book:paintLine(bb, x, y, w)
    local u, ink = units.u, theme.color("ink")
    local thin, thick, r = math.max(1, u(1)), u(5), u(3.5)
    local read = math.max(0, math.min(1, self.read))
    local thin_y, thick_y = y - math.floor(thin / 2), y - math.floor(thick / 2)
    if read <= 0 then
        bb:paintCircle(x + r, y, r, ink)
        bb:paintRect(x + u(10), thin_y, w - u(10), thin, ink)
    elseif read >= 1 then
        bb:paintRect(x, thick_y, w - u(10), thick, ink)
        bb:paintCircle(x + w - r - 1, y, r, ink)
    else
        bb:paintRect(x, thin_y, w, thin, ink)
        bb:paintRect(x, thick_y, math.max(1, math.floor(w * read + 0.5)), thick, ink)
    end
end

function Book:paintTo(bb, x, y)
    local size = self.cover:getSize()
    local whole = units.u(self.w)
    local top = y + units.u(self.room) - size.h
    self:paintPages(bb, x, top, size.w, size.h, whole - units.u(self.cover_w), units.u(self.depth / 2))
    self.cover:paintTo(bb, x, top)
    if self.read then self:paintLine(bb, x, y + units.u(self.room + self.depth / 2 + LINE), whole) end
end

return Book
