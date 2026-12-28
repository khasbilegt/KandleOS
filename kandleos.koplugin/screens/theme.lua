--- Theme (design AiTheme), route "theme": four samples, each the page as that theme sets it. A tap
--- changes the theme at once and the screen stays.
local Screen = require("kandle/ui/screen")
local Tap = require("kandle/ui/tap")
local Box = require("kandle/ui/box")
local Text = require("kandle/ui/text")
local Icon = require("kandle/ui/icon")
local screen_head = require("kandle/ui/screen_head")
local router = require("kandle/router")
local theme = require("kandle/theme")
local units = require("kandle/units")
local _ = require("kandle/gettext")

local TOP, W, H, COLUMN, ROW = 96, 244, 256, 260, 316
local PAD, WORDS_H = 16, 224 -- the sample's words from the tile's edge, and the room they have

--- A page of a book, so not translated. As QUIET in design/lib/kandle.py.
local SAMPLE = "Consider how patient the sand is; how it keeps its true shape out of sight, and shows the eye only a "
    .. "soft and golden country where nothing seems to wait. Consider also how still it lies at noon, when the heat "
    .. "stands over the rocks like a held breath, and the smallest of its creatures rests in the shadow of a stone."

local function sample(t)
    local fit = math.floor(WORDS_H / t.lh)
    -- 401, not 400: the current theme must not set another's regular as medium.
    local words = Text:new{ text = SAMPLE, family = t.family, size = t.size, weight = t.weight == 400 and 401 or t.weight,
                            lh = t.lh, width = W - 2 * PAD, lines = fit + 1, color = theme.color("ink", t) }
    -- Cut at a whole line, as a page ends: no ellipsis.
    while #words.widgets > fit do table.remove(words.widgets).widget:free() end
    return words
end

local Themes = Screen:extend{}

function Themes:tile(t, on)
    local name = _(t.name)
    local tap = Tap:new{ id = "theme_" .. t.id, label = name, w = W, h = H + 36,
                         on_tap = not on and function() theme.set(t.id) end or nil }
    tap:add(0, 0, Box:new{ w = W, h = H, radius = theme.size.radius, border = on and 4 or theme.size.border,
                           border_color = theme.color("ink"), fill = theme.color("paper", t) })
    tap:add(PAD, PAD, sample(t))
    local label = Text:new{ text = name, size = 17, weight = on and 700 or 400, lh = 22 }
    tap:add(0, H + 5, label)
    if on then tap:add(label.natural / units.scale() + 8, H + 6, Icon:new{ name = "check", size = 20 }) end
    return tap
end

function Themes:build(canvas)
    screen_head(canvas, _("Theme"), { back = _("Settings") })
    local current = theme.current()
    for i, t in ipairs(theme.list) do
        canvas:add(theme.size.margin + (i - 1) % 2 * COLUMN, TOP + math.floor((i - 1) / 2) * ROW,
                   self:tile(t, t == current))
    end
end

router.register("theme", function() return Themes:new{} end)
