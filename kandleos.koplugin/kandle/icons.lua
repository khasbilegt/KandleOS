--- The design's icons (icons/*.svg), rendered once to an alpha mask and painted in any grey.
local Blitbuffer = require("ffi/blitbuffer")
local RenderImage = require("ui/renderimage")
local log = require("kandle/log")
local root = require("kandle/env").root
local theme = require("kandle/theme")
local units = require("kandle/units")

local icons = {}
local cache = {}

--- NanoSVG: CRengine's renderer mis-scales small viewBoxes.
local function render(path, w, h)
    local image = RenderImage:renderSVGImageFile(path, w, h)
    if not image then return log.warn("no image", path) end
    local out = Blitbuffer.new(w, h, Blitbuffer.TYPE_BB8)
    out:fill(Blitbuffer.COLOR_WHITE)
    out:alphablitFrom(image, 0, 0, 0, 0, w, h)
    image:free()
    return out
end

--- Black-is-255 mask of an icon, for colorblitFrom.
function icons.mask(name, size)
    local px = units.u(size)
    local key = name .. ":" .. px
    if cache[key] == nil then
        local bb = render(root .. "/icons/" .. name .. ".svg", px, px)
        if bb then bb:invertRect(0, 0, px, px) end
        cache[key] = bb or false
    end
    return cache[key], px
end

--- A picture from art/, w x h in units: ink on the theme's paper, so white on black under Night.
function icons.art(name, w, h)
    local pw, ph = units.u(w), units.u(h)
    local dark = theme.color("paper").a < 128
    local key = ("art:%s:%d:%s"):format(name, pw, tostring(dark))
    if cache[key] == nil then
        local bb = render(root .. "/art/" .. name .. ".svg", pw, ph)
        if bb and dark then bb:invertRect(0, 0, pw, ph) end
        cache[key] = bb or false
    end
    return cache[key]
end

return icons
