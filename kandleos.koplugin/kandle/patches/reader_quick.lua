--- A swipe down that starts at the very top of a page opens the quick panel. Anything lower is left to
--- the reader menu, which opens the book's controls (features/reader_controls.lua).
local log = require("kandle/log")

local TOP = 1 / 16 -- of the screen's height

--- True when the gesture is ours.
local function take(menu, ges)
    local Screen = require("device").screen
    if ges.direction ~= "south" then return false end
    -- A pan's position is where the finger is now, a swipe's where it went down.
    local y = ges.ges == "pan" and ges.pos.y - ges.relative.y or ges.pos.y
    if y >= Screen:getHeight() * TOP then return false end
    local router = require("kandle/router")
    if not router.registered("quick_panel") then return false end
    -- The swipe that follows opens it: the pan before it must not open the controls.
    if ges.ges == "pan" then return true end
    local current = router.current()
    if not (current and current.kandle_screen == "quick_panel") then
        if Screen:getRotationMode() % 2 == 1 then -- our sheets are laid out upright
            menu.ui:handleEvent(require("ui/event"):new("SetRotationMode", Screen.DEVICE_ROTATED_UPRIGHT))
        end
        if not router.open("quick_panel") then return false end
    end
    menu.ui:handleEvent(require("ui/event"):new("HandledAsSwipe")) -- cancel any pan scroll made
    return true
end

return function(tools)
    tools.wrap("apps/reader/modules/readermenu", "onSwipeShowMenu", function(original)
        return function(self, ges)
            local ok, taken = log.try("quick panel swipe", take, self, ges)
            if ok and taken then return true end
            return original(self, ges)
        end
    end)
end
