--- Under the supervisor: the beat every 10 s from the UI loop, and the mark of the first handled tap.
local system = require("kandle/system")
if not system.supervised() then return end

local UIManager = require("ui/uimanager")
local Tap = require("kandle/ui/tap")
local app_state = require("kandle/app_state")

-- The task runs on through the lockscreen (the supervisor counts while the device is awake) and stops
-- with the process in suspend. It is not input, so autosuspend does not see it.
local count = 0
local function beat()
    if app_state.has_failed() then return end
    count = count + 1
    system.write("beat", count)
    UIManager:scheduleIn(10, beat)
end

-- One tick later, after the first paint: a screen that cannot be drawn never beats.
app_state.on_start(function() UIManager:tickAfterNext(beat) end)

-- Only a tap that one of our targets answered without throwing: a black screen answers none.
local function mark()
    if not app_state.has_failed() then system.touched() end
end
-- Taps elsewhere (page turns) arrive here once compat.lua calls the hook.
require("kandle/hooks").set("tap", mark)

local tapped = Tap.onKandleTap
function Tap:onKandleTap(...)
    local handled = tapped(self, ...)
    if handled then mark() end
    return handled
end
