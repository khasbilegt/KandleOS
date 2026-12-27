--- Shown for a screen nobody has registered yet.
local Screen = require("kandle/ui/screen")
local Text = require("kandle/ui/text")
local tabs = require("kandle/ui/tabs")
local screen_head = require("kandle/ui/screen_head")
local _ = require("kandle/gettext")

local Placeholder = Screen:extend{ place = nil }

local TITLES = { library = "Library", settings = "Settings", add_books = "Add books" }

function Placeholder:build(canvas)
    local title = _(TITLES[self.place] or self.place or "")
    local router = require("kandle/router")
    if router.TABS[self.place] then
        tabs(canvas, self.place)
    else
        screen_head(canvas, title, { on_back = function() router.back(self) end })
    end
    canvas:add(48, 340, Text:new{ text = title, family = "serif", italic = true, weight = 500, size = 30, lh = 48, width = 504, align = "center" })
    canvas:add(48, 404, Text:new{ text = _("Not built yet."), family = "serif", size = 19, lh = 28, width = 504, align = "center" })
end

return function(_params, name)
    return Placeholder:new{ place = name }
end
