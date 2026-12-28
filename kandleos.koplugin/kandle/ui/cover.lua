--- A book cover in its own proportions, never cropped. The book's own picture, else a typographic one (2:3) in
--- the design's style.
--- Cover:new{ book = { title, author, cover }, w = units, h = units, titled = true }
--- w x h is the room for it: a cover fills the width, and only one taller than the room is narrower. getSize()
--- is the cover itself, so whoever places it sets it in the room. h = nil: Cover.TALLEST times the width.
--- titled = false where the title is printed beside the cover.
local Widget = require("ui/widget/widget")
local RenderImage = require("ui/renderimage")
local Blitbuffer = require("ffi/blitbuffer")
local Screen = require("device").screen
local Canvas = require("kandle/ui/canvas")
local Box = require("kandle/ui/box")
local Text = require("kandle/ui/text")
local Geom = require("ui/geometry")
local textutil = require("kandle/textutil")
local theme = require("kandle/theme")
local units = require("kandle/units")
local icons = require("kandle/icons")
local key = require("kandle/ui/key")
local _ = require("kandle/gettext")

local Cover = Widget:extend{ book = nil, w = 132, h = nil, titled = true }

Cover.TALLEST = 1.6 -- an ebook's usual cover is 1600 x 2560

--- The size of a picture of iw x ih as large as it goes in w x h, whole.
function Cover.fit(iw, ih, w, h)
    local zoom = math.min(w / iw, h / ih)
    return math.max(1, math.min(w, math.floor(iw * zoom + 0.5))), math.max(1, math.min(h, math.floor(ih * zoom + 0.5)))
end

local cache, cached = {}, 0

--- The whole picture, as large as it goes in w x h pixels.
local function picture(path, w, h)
    local key = path .. ":" .. w .. ":" .. h
    if cache[key] then return cache[key] end
    local image = RenderImage:renderImageFile(path)
    if not image then return end
    local sw, sh = Cover.fit(image:getWidth(), image:getHeight(), w, h)
    local scaled = RenderImage:scaleBlitBuffer(image, sw, sh)
    local out = Blitbuffer.new(sw, sh, Blitbuffer.TYPE_BB8)
    out:blitFrom(scaled, 0, 0, 0, 0, sw, sh)
    scaled:free()
    -- Never free on eviction: live Cover widgets hold these. The finalizer collects dropped ones.
    if cached >= 24 then cache, cached = {}, 0 end
    cache[key], cached = out, cached + 1
    return out
end

--- Colours are fixed: a cover is a printed object and does not invert with the theme.
local BLACK, WHITE = Blitbuffer.Color8(0), Blitbuffer.Color8(0xff)

local function typographic(book, w, titled)
    local k = w / 150
    local art = Canvas:new{ w = w, h = w * 1.5 }
    art:add(0, 0, Box:new{ w = w, h = w * 1.5, fill = WHITE })
    art:add(5 * k, 5 * k, Box:new{ w = 140 * k, h = 215 * k, border = 4 * k, border_color = BLACK })
    art:add(13 * k, 13 * k, Box:new{ w = 124 * k, h = 199 * k, border = math.max(1, k), border_color = BLACK })
    local function line(y, o)
        o.family, o.color, o.width, o.align = "serif", BLACK, 116 * k, "center"
        return art:add(17 * k, y * k, Text:new(o))
    end
    local title = book.title or "?"
    if titled then
        local longest = 0
        for word in title:gmatch("%S+") do longest = math.max(longest, textutil.length(word)) end
        local size = (longest > 9 or textutil.length(title) > 28) and 17 or 20
        -- No word broken in two: smaller until each fits the frame.
        local function too_wide(at)
            for word in title:gmatch("%S+") do
                local probe = Text:new{ text = word, family = "serif", size = at * k, weight = 700 }
                local natural = probe.natural
                probe:free()
                if natural > units.u(116 * k) then return true end
            end
        end
        while size > 11 and too_wide(size) do size = size - 1 end
        line(19, { text = title, size = size * k, weight = 700, lh = 22 * k, lines = 4 })
        art:add(55 * k, 122 * k, Box:new{ w = 40 * k, h = math.max(1, k), fill = BLACK })
        if book.author and book.author ~= "" then
            line(158, { text = book.author, size = 16 * k, italic = true, lh = 19 * k, lines = 2 })
        end
    else
        local initial = "?"
        for _, c in ipairs(textutil.chars(title)) do
            if not c:match("^[%p%s]$") and c ~= "\194\171" and c ~= "\226\128\156" then initial = c break end
        end
        line(62, { text = initial, size = 84 * k, italic = true, lh = 100 * k })
        art:add(55 * k, 176 * k, Box:new{ w = 40 * k, h = math.max(1, k), fill = BLACK })
    end
    return art
end

function Cover:init()
    local book = self.book or {}
    self.h = self.h or math.floor(self.w * Cover.TALLEST + 0.5)
    if book.cover then self.image = picture(book.cover, units.u(self.w), units.u(self.h)) end
    if self.image then
        self.pw, self.ph = self.image:getWidth(), self.image:getHeight()
    else
        self.art = typographic(book, self.w, self.titled)
        self.pw, self.ph = units.u(self.w), units.u(math.floor(self.w * 1.5 + 0.5))
    end
end

--- The cover itself, in pixels.
function Cover:getSize()
    return Geom:new{ w = self.pw, h = self.ph }
end

function Cover:paintTo(bb, x, y)
    if self.image then
        if Screen.sw_dithering then
            bb:ditherblitFrom(self.image, x, y, 0, 0, self.pw, self.ph)
        else
            bb:blitFrom(self.image, x, y, 0, 0, self.pw, self.ph)
        end
    else
        self.art:paintTo(bb, x, y)
    end
    -- A cover stays a print when the screen is inverted.
    if theme.compensate() then bb:invertRect(x, y, self.pw, self.ph) end
    bb:paintBorder(x, y, self.pw, self.ph, units.u(theme.size.border), theme.color("ink"))
end

local Art = Widget:extend{ bb = nil }
function Art:paintTo(target, x, y)
    target:blitFrom(self.bb, x, y, 0, 0, self.bb:getWidth(), self.bb:getHeight())
end

--- Where the covers would be, when there are none (design LibraryEmpty). Home and Library.
function Cover.emptyShelf(canvas, title)
    local candle = icons.art("empty", 264, 184)
    if candle then canvas:add(168, 144, Art:new{ bb = candle }) end
    local function center(y, o)
        o.family, o.width, o.align = "serif", o.width or 504, "center"
        canvas:add((600 - o.width) / 2, y, Text:new(o))
    end
    center(360, { text = title or _("No books yet"), size = 30, weight = 500, italic = true, lh = 48 })
    center(420, { text = _("Send them from your phone."), size = 19, lh = 28 })
    center(448, { text = _("EPUB, PDF, MOBI, FB2 and CBZ all open."), size = 19, lh = 28 })
    canvas:add(144, 508, key{ id = "add_books", label = _("Add books"), lead = "add", w = 312, h = 56, size = 19,
                              primary = true, on_tap = function() require("kandle/router").open("add_books") end })
    canvas:add(48, 668, Box:new{ w = 504, h = 1, fill = theme.color("ink") })
    canvas:add(48, 682, Text:new{
        text = _("Books bought from Amazon are locked to Amazon\226\128\153s reader and do not open here."),
        -- KOReader sets this a hair wider than the design, so it may run 8 units into the margin.
        family = "serif", italic = true, size = 15, lh = 20, width = 512, lines = 2, color = theme.color("soft"),
    })
end

return Cover
