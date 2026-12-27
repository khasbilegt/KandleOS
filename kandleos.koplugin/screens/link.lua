--- A web address tapped in a book: the address, and a code for a phone to read it with. The Kindle has no
--- browser here, so there is nothing else to offer.
local Widget = require("ui/widget/widget")
local Geom = require("ui/geometry")
local Sheet = require("kandle/ui/sheet")
local Text = require("kandle/ui/text")
local key = require("kandle/ui/key")
local overlay = require("kandle/ui/reader_overlay")
local router = require("kandle/router")
local theme = require("kandle/theme")
local units = require("kandle/units")
local _ = require("kandle/gettext")

local CODE = 200 -- units
local QUIET = 12 -- white around the code, which readers need

--- Black on white whatever the theme.
local Code = Widget:extend{ text = "" }

function Code:getSize() return Geom:new{ w = units.u(CODE + 2 * QUIET), h = units.u(CODE + 2 * QUIET) } end

function Code:paintTo(bb, x, y)
    local size = self:getSize()
    bb:paintRect(x, y, size.w, size.h, require("ffi/blitbuffer").Color8(0xff))
    self.qr = self.qr or require("ui/widget/qrwidget"):new{ text = self.text, width = units.u(CODE),
        height = units.u(CODE), scale_factor = 1 }
    if not self.qr.image then return end
    local w, h = self.qr.image:getWidth(), self.qr.image:getHeight()
    bb:blitFrom(self.qr.image, x + math.floor((size.w - w) / 2), y + math.floor((size.h - h) / 2), 0, 0, w, h)
end

function Code:free()
    if self.qr then
        self.qr:free()
        self.qr = nil
    end
end

local Link = Sheet:extend{}
Link.paintTo = overlay.paint -- its ground ends between two lines of the page

local function address(url)
    return Text:new{ text = url, size = 17, lh = 24, width = theme.size.content, lines = 3 }
end

function Link:build(canvas)
    local m, w = theme.size.margin, theme.size.content
    local height = self.screen_dimen.h / units.scale()
    local text = address(self.params.url)
    -- Placed from the bottom, whatever line of the page the ground starts on.
    local y = height - Sheet.KEY_GAP - 56
    canvas:add(m, y, key{ id = "link_close", label = _("Close"), w = w, h = theme.size.key_big, size = 19,
        primary = true, on_tap = function() self:close() end })
    y = y - 44
    canvas:add(m, y, Text:new{ text = _("Scan it with a phone to open it."), family = "serif", size = 19, lh = 28,
        width = w, align = "center" })
    y = y - (CODE + 2 * QUIET) - 8
    canvas:add(m + (w - CODE - 2 * QUIET) / 2, y, Code:new{ text = self.params.url })
    y = y - select(2, text:units()) - 8
    canvas:add(m, y, text)
    canvas:add(m, y - 56, Text:new{ text = _("Web address"), family = "serif", italic = true, weight = 500,
        size = 30, lh = 48, width = w })
end

router.register("link", function(params)
    local Screen = require("device").screen
    units.init(Screen:getWidth(), Screen:getHeight())
    local text = address(params.url)
    local panel = 24 + 56 + select(2, text:units()) + 8 + CODE + 2 * QUIET + 8 + 44 + Sheet.KEY_GAP + 56
    text:free()
    local reader = require("apps/reader/readerui").instance
    local edge = Screen:getHeight() / units.scale() - panel
    if reader then edge = select(2, overlay.edges(reader, nil, panel)) end
    return Link:new{ dock = "bottom", edge = edge, params = params }
end)
