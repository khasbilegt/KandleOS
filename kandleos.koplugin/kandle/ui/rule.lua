--- Rule(w, t, color): a horizontal line, sizes in units.
local Box = require("kandle/ui/box")
local theme = require("kandle/theme")

return function(w, t, color)
    return Box:new{ w = w, h = t or theme.size.hairline, fill = color or theme.color("ink") }
end
