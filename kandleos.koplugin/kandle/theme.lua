--- Design tokens (design/SYSTEM.md) and the four themes. Colours are read when a widget is built;
--- screens are rebuilt after a theme change.
local Blitbuffer = require("ffi/blitbuffer")

local theme = {}

local DAY = { ink = 0x00, soft = 0x33, mid = 0x55, faint = 0x99, sel = 0xcc, tint = 0xee, paper = 0xff }
local NIGHT = { ink = 0xff, soft = 0xcc, mid = 0xaa, faint = 0x66, sel = 0x33, tint = 0x11, paper = 0x00 }

--- page_*: the reading page. aa: size of the "Aa" on the theme tile.
theme.list = {
    { id = "paper",  name = "Paper",  family = "serif", weight = 400, size = 21, lh = 32, aa = 34, greys = DAY },
    { id = "large",  name = "Large",  family = "serif", weight = 500, size = 26, lh = 40, aa = 48, greys = DAY },
    { id = "modern", name = "Modern", family = "sans",  weight = 400, size = 20, lh = 32, aa = 34, greys = DAY },
    { id = "night",  name = "Night",  family = "serif", weight = 500, size = 21, lh = 32, aa = 34, greys = NIGHT, regular = 500 },
}
theme.by_id = {}
for _, t in ipairs(theme.list) do theme.by_id[t.id] = t end

--- Component sizes, in design units.
theme.size = {
    margin = 48, content = 504, tab_rule_y = 71, tabs = 60, touch = 48, key = 48, key_big = 56,
    radius = 6, hairline = 1, border = 1.5, edge = 2, sheet_edge = 3,
}

function theme.current()
    return theme.by_id[G_reader_settings:readSetting("kandleos_theme") or "paper"] or theme.by_id.paper
end

function theme.set(id)
    if not theme.by_id[id] then return end
    local before = theme.current().id
    local ground = theme.current().greys.paper
    if id == "night" and before ~= "night" then G_reader_settings:saveSetting("kandleos_day_theme", before) end
    G_reader_settings:saveSetting("kandleos_theme", id)
    -- Flash when the ground turns over, to leave no ghost.
    require("kandle/router").refresh(theme.current().greys.paper ~= ground and "flashui" or nil)
    if id ~= before then require("kandle/hooks").run("theme_changed", id) end
end

--- Night, or back from it to the theme there was before.
function theme.toggleNight()
    if theme.current().id ~= "night" then return theme.set("night") end
    local day = G_reader_settings:readSetting("kandleos_day_theme")
    theme.set(theme.by_id[day] and day ~= "night" and day or "paper")
end

--- Light text on black looks thinner: Night sets regular weights as medium (design/lib/set2.py).
function theme.weight(weight)
    return weight == 400 and theme.current().regular or weight
end

--- KOReader's night mode inverts the whole screen. With our Night theme on top of it, we paint the
--- inverse, so the result is still Night. Covers use this too.
function theme.compensate()
    return theme.current().id == "night" and G_reader_settings:isTrue("night_mode")
end

local function grey(token, of)
    local v = (of or theme.current()).greys[token]
    if theme.compensate() then return 0xff - v end
    return v
end

--- color("ink"), of the current theme or of the given one.
function theme.color(token, of)
    return Blitbuffer.Color8(grey(token, of))
end

function theme.hex(token, of)
    local v = grey(token, of)
    return ("#%02x%02x%02x"):format(v, v, v)
end

return theme
