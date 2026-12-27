--- Piazzolla (book voice) and Commissioner (interface voice, "sans"), static instances in fonts/.
local Font = require("ui/font")
local Screen = require("device").screen
local log = require("kandle/log")
local root = require("kandle/env").root
local units = require("kandle/units")

local fonts = {}

-- ascender and descender in em, as CSS uses them to place a baseline in a line box
fonts.metrics = {
    serif = { ascent = 1.110, descent = 0.310 },
    sans = { ascent = 1.017, descent = 0.206 },
}

local function file(family, weight, italic)
    if family == "sans" then
        local name = weight >= 700 and "Bold" or weight >= 600 and "SemiBold" or weight >= 500 and "Medium" or "Regular"
        return "Commissioner-" .. name
    end
    if italic then return weight >= 500 and "Piazzolla-MediumItalic" or "Piazzolla-Italic" end
    return "Piazzolla-" .. (weight >= 600 and "Bold" or weight >= 500 and "Medium" or "Regular")
end

--- A KOReader face whose em is `size` design units. Never pass bold to text widgets; pick a weight.
function fonts.face(family, size, weight, italic)
    local px = math.max(1, math.floor(size * units.scale() + 0.5))
    -- getFace multiplies by scaleBySize's factor and rounds up: undo it to land on px.
    local factor = Screen:scaleBySize(10000) / 10000
    local face = Font:getFace(root .. "/fonts/" .. file(family, weight or 400, italic) .. ".ttf", (px - 0.5) / factor)
    if not face then
        log.warn("font missing, using the stock face")
        face = Font:getFace("cfont", (px - 0.5) / factor)
    end
    return face, px
end

return fonts
