--- The bar at the foot: Home and Library, an icon beside each word (design TabHome). Adds itself to a canvas.
--- tabs(canvas, "library", on_active)  -- on_active: what a tap on the tab one is on does, if anything
local Tap = require("kandle/ui/tap")
local Text = require("kandle/ui/text")
local Icon = require("kandle/ui/icon")
local rule = require("kandle/ui/rule")
local theme = require("kandle/theme")
local units = require("kandle/units")
local _ = require("kandle/gettext")

local ITEMS = { { id = "home", label = "Home" }, { id = "library", label = "Library" } }
local ICON, GAP = 26, 10

return function(canvas, active, on_active)
    local m, height = theme.size.margin, theme.size.tabs - 1
    local w = theme.size.content / #ITEMS
    local top = canvas.h - theme.size.tabs
    canvas:add(0, top, rule(canvas.w))
    for i, item in ipairs(ITEMS) do
        local on, name = item.id == active, _(item.label)
        local color = theme.color(on and "ink" or "soft")
        local go = on_active
        if not on then go = function() require("kandle/router").tab(item.id) end end
        local tap = Tap:new{ id = "tab_" .. item.id, label = name, w = w, h = height, on_tap = go }
        local words = { text = name, size = 17, weight = on and 700 or 400, lh = 24, color = color }
        local label = Text:new(words)
        local room = w - ICON - GAP - 16
        if label.natural > units.u(room) then
            label:free()
            words.width = room
            label = Text:new(words)
        end
        local label_w = words.width or label.natural / units.scale()
        local x = (w - ICON - GAP - label_w) / 2
        tap:add(x, (height - ICON) / 2, Icon:new{ name = item.id .. (on and "_on" or ""), size = ICON, color = color })
        tap:add(x + ICON + GAP, (height - 24) / 2, label)
        canvas:add(m + (i - 1) * w, top + 1, tap)
    end
end
