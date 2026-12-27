--- A numbered row whose title wraps to three lines; leader, page and chevron sit on the last.
--- contents_row{ id, number, title, page, current, here = "You are here", w = 504, on_tap, on_hold,
---               indent = 0, number_w = 40, measure = false }
--- Height in units is the returned widget's .h: 56, 80 or 104. measure: only { h = height }, cheaply
--- for a title on one line, to lay out pages of a long list.
local Tap = require("kandle/ui/tap")
local Text = require("kandle/ui/text")
local Box = require("kandle/ui/box")
local Icon = require("kandle/ui/icon")
local textutil = require("kandle/textutil")
local theme = require("kandle/theme")
local units = require("kandle/units")
local _ = require("kandle/gettext")

local NUMBER_W = 40

return function(o)
    local w = o.w or theme.size.content
    local weight = o.current and 700 or 400
    local function width_of(widget) return widget.natural / units.scale() end
    local function title_text(text, max)
        return Text:new{ text = text, family = "serif", size = 21, weight = weight, lh = 28, width = max }
    end
    local function measure(s) return width_of(Text:new{ text = s, family = "serif", size = 21, weight = weight }) end

    local page = o.page and Text:new{ text = tostring(o.page), size = 17, weight = weight, lh = 22 }
    local page_w = page and width_of(page) or 0
    local here = o.current and Text:new{ text = o.here or _("You are here"), family = "serif", italic = true,
                                         size = 17, lh = 22 }
    local here_w = here and width_of(here) + 12 or 0
    local indent, number_w = o.indent or 0, o.number_w or NUMBER_W
    local left = indent + number_w
    local full = w - left
    -- margin, shortest leader, margin, page, gap, chevron less its overhang
    local tail = 10 + 24 + 10 + page_w + 8 + 15

    if o.measure and measure(tostring(o.title)) <= full - tail - here_w then return { h = 56 } end

    local lines = textutil.wrap(tostring(o.title), measure, units.u(full) / units.scale(), 3)
    if #lines < 3 and measure(lines[#lines]) > full - tail - here_w then
        local head, last = lines[#lines]:match("^(.-)%s+(%S+)$")
        if head then
            lines[#lines] = head
            lines[#lines + 1] = last
        end
    end
    if here and measure(lines[#lines]) > full - tail - here_w then here, here_w = nil, 0 end

    local h = 56 + 24 * (#lines - 1)
    if o.measure then return { h = h } end
    local tap = Tap:new{ id = o.id, label = o.title, w = w, h = h, on_tap = o.on_tap, on_hold = o.on_hold }
    local top = (h - 28 * #lines) / 2
    if o.current then tap:add(-16, 12, Box:new{ w = 6, h = h - 24, fill = theme.color("ink") }) end
    if o.number then
        tap:add(indent, top + 3, Text:new{ text = tostring(o.number), size = 17, weight = weight, lh = 22,
            width = number_w })
    end
    for i = 1, #lines - 1 do tap:add(left, top + 28 * (i - 1), title_text(lines[i], full)) end

    local y = top + 28 * (#lines - 1)
    local title = title_text(lines[#lines], full - tail - here_w)
    tap:add(left, y, title)
    local x = left + math.min(width_of(title), full - tail - here_w)
    if here then
        tap:add(x + 12, y + 4, here)
        x = x + here_w
    end
    local page_x = w - 15 - 8 - page_w
    tap:add(x + 10, y + 18, Box:new{ w = page_x - x - 20, h = 2, dots = theme.color("mid") })
    if page then tap:add(page_x, y + 3, page) end
    tap:add(w - 15, y + 4, Icon:new{ name = "open", size = 20 })
    tap.h = h
    return tap
end
