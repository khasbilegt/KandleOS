--- A bordered key: the cue for an action. primary = solid, at most one per screen.
--- Key:new{ id, label, w, h = 48, primary, disabled, lead, trail, size = 17, on_tap }
--- pad: units around the frame that take the tap too; place such a key that much further up and left.
local Tap = require("kandle/ui/tap")
local Box = require("kandle/ui/box")
local Text = require("kandle/ui/text")
local Icon = require("kandle/ui/icon")
local theme = require("kandle/theme")
local units = require("kandle/units")

return function(o)
    local w, h, size = o.w, o.h or theme.size.key, o.size or 17
    local pad = o.pad or 0
    local fg = theme.color(o.primary and "paper" or o.disabled and "faint" or "ink")
    local tap = Tap:new{ id = o.id, label = o.label, w = w + 2 * pad, h = h + 2 * pad, on_tap = o.on_tap,
                         disabled = o.disabled }
    tap:add(pad, pad, Box:new{
        w = w, h = h, radius = theme.size.radius, border = theme.size.border,
        border_color = theme.color(o.disabled and "faint" or "ink"),
        fill = theme.color(o.primary and "ink" or "paper"),
    })
    local lead_size, trail_size, gap = o.icon_size or 22, 18, 8
    local label, label_w = nil, 0
    if o.label and o.label ~= "" and not o.icon_only then
        local room = w - 2 * 6 - (o.lead and lead_size + gap or 0) - (o.trail and trail_size + gap or 0)
        local text = { text = o.label, size = size, weight = 600, lh = size + 4, color = fg }
        label = Text:new(text)
        label_w = label.natural / units.scale()
        if label_w > room then
            text.width = room
            label, label_w = Text:new(text), room
        end
    end
    local total = label_w
    if o.lead then total = total + lead_size + (label and gap or 0) end
    if o.trail then total = total + trail_size + gap end
    local x = pad + (w - total) / 2
    if o.lead then
        tap:add(x, pad + (h - lead_size) / 2, Icon:new{ name = o.lead, size = lead_size, color = fg })
        x = x + lead_size + gap
    end
    if label then
        tap:add(x, pad + (h - size - 4) / 2, label)
        x = x + label_w + gap
    end
    if o.trail then tap:add(x, pad + (h - trail_size) / 2, Icon:new{ name = o.trail, size = trail_size, color = fg }) end
    return tap
end
