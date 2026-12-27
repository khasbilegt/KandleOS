--- The QR code of an address for a phone: qr(url), or qr(url, side) for a code of another size than a
--- screen's 261 units. On white whatever the theme, because a phone needs the light border. A widget to
--- be freed by whoever made it.
local Blitbuffer = require("ffi/blitbuffer")
local Widget = require("ui/widget/widget")
local Geom = require("ui/geometry")
local theme = require("kandle/theme")
local units = require("kandle/units")

local SIDE, QUIET = 261, 12 -- units: the code, and the white around it

local Code = Widget:extend{ url = nil, side = SIDE }

function Code:init()
    local QRWidget = require("ui/widget/qrwidget")
    self.qr = QRWidget:new{ text = self.url, width = units.u(self.side), height = units.u(self.side) }
end

function Code:getSize()
    local side = (self.qr.image and self.qr.image:getWidth() or 0) + 2 * units.u(QUIET)
    return Geom:new{ w = side, h = side }
end

function Code:paintTo(bb, x, y)
    if not self.qr.image then return end
    local side, quiet, code = self:getSize().w, units.u(QUIET), self.qr.image:getWidth()
    bb:paintRect(x, y, side, side, Blitbuffer.COLOR_WHITE)
    bb:blitFrom(self.qr.image, x + quiet, y + quiet, 0, 0, code, code)
    if theme.compensate() then bb:invertRect(x, y, side, side) end
end

function Code:free() self.qr:free() end

return function(url, side) return Code:new{ url = url, side = side } end
