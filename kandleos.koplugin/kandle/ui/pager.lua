--- Previous key, "n of N", next key. An end that cannot turn is disabled, never hidden.
--- pager{ page, pages, w = 504, on_page = function(n) }  -- ids page_prev, page_next
local Canvas = require("kandle/ui/canvas")
local Text = require("kandle/ui/text")
local key = require("kandle/ui/key")
local theme = require("kandle/theme")
local _ = require("kandle/gettext")

return function(o)
    local w = o.w or theme.size.content
    local bar = Canvas:new{ w = w, h = 48 }
    local function turn(id, icon, label, to, off)
        return key{
            id = id, label = label, icon_only = true, lead = icon, icon_size = 24, w = 56, disabled = off,
            on_tap = function() o.on_page(to) end,
        }
    end
    bar:add(0, 0, turn("page_prev", "back", _("Previous page"), o.page - 1, o.page <= 1))
    bar:add(72, 0, Text:new{
        text = (_("%1 of %2"):gsub("%%1", o.page):gsub("%%2", o.pages)),
        family = "serif", italic = true, size = 19, lh = 48, width = w - 144, align = "center",
    })
    bar:add(w - 56, 0, turn("page_next", "open", _("Next page"), o.page + 1, o.page >= o.pages))
    return bar
end
