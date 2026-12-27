--- The Library's filter (design FilterSheet.dc.html): Show, Sort and Type in a sheet at the bottom.
--- A tap saves the choice at once; the Library behind is redrawn when the sheet closes.
local UIManager = require("ui/uimanager")
local Geom = require("ui/geometry")
local Screen_ = require("device").screen
local Sheet = require("kandle/ui/sheet")
local Tap = require("kandle/ui/tap")
local Box = require("kandle/ui/box")
local Text = require("kandle/ui/text")
local key = require("kandle/ui/key")
local library = require("kandle/library")
local router = require("kandle/router")
local log = require("kandle/log")
local theme = require("kandle/theme")
local units = require("kandle/units")
local _ = require("kandle/gettext")

local HEIGHT = 567 -- as drawn, with room for three rows of types
local PER_ROW, H, GAP_X, GAP_Y = 4, 48, 12, 8

local function type_cells(kinds)
    local cells = { { id = "all", label = _("All types") } }
    for _i, kind in ipairs(kinds) do cells[#cells + 1] = { id = kind, label = kind:upper() } end
    return cells
end

local function rows_of(count) return math.ceil(count / PER_ROW) end

--- One group: its name, then the choices in rows. Returns the height used.
local function group(canvas, y, o)
    local x, w = theme.size.margin, theme.size.content
    canvas:add(x, y, Text:new{ text = o.title, size = 15, lh = 20, color = theme.color("soft") })
    local n = #o.cells
    local cw = (w - GAP_X * (math.min(n, PER_ROW) - 1)) / math.min(n, PER_ROW)
    -- One type size for the group: smaller when a translated word needs it, cut short at the last.
    local size = 17
    local function fits(s)
        for _i, cell in ipairs(o.cells) do
            if Text:new{ text = cell.label, size = s, weight = 700, lh = 21 }.natural > units.u(cw - 10) then
                return false
            end
        end
        return true
    end
    while size > 14 and not fits(size) do size = size - 1 end
    for i, cell in ipairs(o.cells) do
        local on = cell.id == o.on
        local tap = Tap:new{ id = o.name .. "_" .. cell.id, label = cell.label, w = cw, h = H,
                             on_tap = not on and function() o.pick(cell.id) end or nil }
        tap:add(0, 0, Box:new{ w = cw, h = H, radius = theme.size.radius, border = on and 4 or theme.size.border,
                               border_color = theme.color("ink") })
        local text = { text = cell.label, size = size, weight = on and 700 or 500, lh = 21 }
        if Text:new(text).natural > units.u(cw - 10) then text.width = cw - 10 end
        local label = Text:new(text)
        local label_w = text.width or label.natural / units.scale()
        tap:add((cw - label_w) / 2, (H - 21) / 2, label)
        canvas:add(x + ((i - 1) % PER_ROW) * (cw + GAP_X), y + 28 + math.floor((i - 1) / PER_ROW) * (H + GAP_Y), tap)
    end
    return 28 + rows_of(n) * (H + GAP_Y) - GAP_Y
end

-- flash: the black Done key would otherwise ghost over the books.
local Filter = Sheet:extend{ dock = "bottom", flash = true }

local function is_default()
    return library.chosen("show").id == "all" and library.chosen("sort").id == "recent"
        and library.chosenType() == "all"
end

function Filter:build(canvas)
    local x, w, top = theme.size.margin, theme.size.content, self.edge + 3
    canvas:add(x, top + 19, Text:new{ text = _("Filter"), family = "serif", size = 30, weight = 500,
                                      italic = true, lh = 48, width = w })
    self.bands = {}
    local y = top + 83
    local function add(name, title, cells, on, setting)
        local height = group(canvas, y, { name = name, title = title, cells = cells, on = on,
                                          pick = function(id) self:pick(name, setting, id) end })
        self.bands[name] = { y, height }
        y = y + height + 24
    end
    local function listed(name)
        local cells = {}
        for _i, one in ipairs(library.CHOICES[name]) do cells[#cells + 1] = { id = one.id, label = _(one.label) } end
        return cells
    end
    add("show", _("Show"), listed("show"), library.chosen("show").id, library.CHOICES.show.setting)
    add("sort", _("Sort"), listed("sort"), library.chosen("sort").id, library.CHOICES.sort.setting)
    local kind, kinds = library.chosenType()
    -- With one type there is nothing to choose.
    if #kinds > 1 then add("type", _("Type"), type_cells(kinds), kind, library.TYPE_SETTING) end

    local bottom = canvas.h - 80
    canvas:add(x, bottom, key{ id = "filter_reset", label = _("Reset"), w = 244, h = 56, size = 19,
                               disabled = is_default(), on_tap = function() self:reset() end })
    canvas:add(x + 260, bottom, key{ id = "filter_done", label = _("Done"), w = 244, h = 56, size = 19,
                                     primary = true, on_tap = function() self:close() end })
    self.bands.reset = { bottom, 56 }
end

--- Saves it, and updates only its own rows (and Reset, when that wakes or sleeps).
function Filter:pick(name, setting, id)
    local was_default = is_default()
    G_reader_settings:saveSetting(setting, id)
    if not self:compose() then return end
    local bands = { self.bands[name] }
    if was_default ~= is_default() then bands[2] = self.bands.reset end
    for _i, band in ipairs(bands) do
        UIManager:setDirty(self, "ui", Geom:new{
            x = 0, y = units.u(band[1]), w = self.screen_dimen.w, h = units.u(band[2]) })
    end
end

function Filter:reset()
    G_reader_settings:delSetting(library.CHOICES.show.setting)
    G_reader_settings:delSetting(library.CHOICES.sort.setting)
    G_reader_settings:delSetting(library.TYPE_SETTING)
    self:rebuild()
end

--- Done, or a tap outside. router.back holds input for a moment: a second tap on Done must not turn
--- the Library's page.
function Filter:close()
    router.back(self)
    local on_close = self.on_close
    self.on_close = nil
    if on_close then log.try("filter closed", on_close) end
end

router.register("library_filter", function(params)
    units.init(Screen_:getWidth(), Screen_:getHeight())
    local _kind, kinds = library.chosenType()
    local rows = #kinds > 1 and rows_of(#kinds + 1) or 1
    local height = HEIGHT + math.max(0, rows - 3) * (H + GAP_Y)
    return Filter:new{ edge = Screen_:getHeight() / units.scale() - height - 3, on_close = params.on_close }
end)
