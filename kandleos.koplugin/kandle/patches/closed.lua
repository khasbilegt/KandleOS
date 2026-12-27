--- The ways into KOReader's windows that a finger can still find in a book: each is closed, or leads to
--- ours instead. Where ours cannot open, KOReader's does.
local log = require("kandle/log")

--- Our screen over the book. A book in landscape is turned upright first: ours are laid out that way.
local function ours(name)
    local ok, shown = log.try("open " .. name, function()
        local router = require("kandle/router")
        local current = router.current()
        if current and current.kandle_screen == name then return true end
        local Screen = require("device").screen
        local reader = require("apps/reader/readerui").instance
        if reader and Screen:getRotationMode() % 2 == 1 then
            reader:handleEvent(require("ui/event"):new("SetRotationMode", Screen.DEVICE_ROTATED_UPRIGHT))
        end
        return router.open(name) ~= nil
    end)
    return ok and shown
end

--- KOReader's gestures plugin takes the taps in the four corners of a page (page flipping, bookmark, light).
--- A corner belongs to the edge it is on: these let the tap through, to our controls.
local CORNERS = {
    tap_top_left_corner = true, tap_top_right_corner = true,
    tap_left_bottom_corner = true, tap_right_bottom_corner = true,
}

local function pass() return false end

return function(tools)
    -- A two-finger swipe to the right.
    tools.wrap("apps/reader/modules/readertoc", "onShowToc", function(original)
        return function(self, ...)
            if ours("reader_contents") then return true end
            return original(self, ...)
        end
    end)

    -- Only in a book (`document`): the plugin registers its corners there one by one.
    tools.wrap("ui/widget/container/inputcontainer", "registerTouchZones", function(original)
        return function(self, zones, ...)
            if self.document then
                for _, zone in ipairs(zones) do
                    if CORNERS[zone.id] then zone.handler = pass end
                end
            end
            return original(self, zones, ...)
        end
    end)

    -- Spread and pinch: the type changes by accident, and Type in the controls does it on purpose.
    for _, method in ipairs({ "onIncreaseFontSize", "onDecreaseFontSize" }) do
        tools.wrap("apps/reader/modules/readerfont", method, function()
            return function() return true end
        end)
    end

    -- The target and selection icons in the top left corner while a finger rests on a word.
    tools.wrap("apps/reader/modules/readerflipping", "paintTo", function(original)
        return function(self, bb, x, y)
            local paging = self.ui.paging and self.view.flipping_visible
            local highlight = self.ui.highlight
            if not paging and highlight and (highlight.select_mode or highlight.long_hold_reached) then return end
            return original(self, bb, x, y)
        end
    end)

    -- A book left scrolling by an earlier setting turns pages too.
    tools.wrap("apps/reader/modules/readerview", "onReadSettings", function(original)
        return function(self, ...)
            local result = original(self, ...)
            if self.ui.paging then
                self.page_scroll = false
                self.document.configurable.page_scroll = 0
            end
            return result
        end
    end)
end
