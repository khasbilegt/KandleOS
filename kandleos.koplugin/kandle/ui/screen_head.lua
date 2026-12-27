--- The head below the tabs on second-level screens: Back key, centred title, hairline.
--- screen_head(canvas, title, { back = "Settings", on_back = fn })
local Text = require("kandle/ui/text")
local key = require("kandle/ui/key")
local rule = require("kandle/ui/rule")
local theme = require("kandle/theme")
local _ = require("kandle/gettext")

return function(canvas, title, o)
    o = o or {}
    local m = theme.size.margin
    canvas:add(m, 11, key{
        id = "back", label = o.back or _("Back"), w = 132, lead = "back",
        on_tap = o.on_back or function() require("kandle/router").back() end,
    })
    canvas:add(m + 144, 11, Text:new{
        text = title, family = "serif", size = 22, weight = 500, italic = true, lh = 48,
        width = theme.size.content - 2 * 144, align = "center",
    })
    canvas:add(m, theme.size.tab_rule_y, rule(theme.size.content))
end
