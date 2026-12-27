--- What a Screen or Sheet owes the text fields on it: their keyboard must not outlive or leak.
local fields = {}

local function visible(window)
    for field in pairs(window.kandle_fields or {}) do
        if field:keyboardVisible() then return field end
    end
end

function fields.open(window) return visible(window) ~= nil end

function fields.hide(window)
    for field in pairs(window.kandle_fields or {}) do field:hideKeyboard() end
end

--- For a gesture arriving at a window with fields: true to swallow it (it fell between the keys),
--- false to ignore it (the window is covered), nil to carry on.
function fields.filter(window, event)
    if event.handler ~= "onGesture" or not window.kandle_fields then return end
    local field = visible(window)
    if not field then
        -- The keyboard may have closed itself: stop listening from underneath other windows.
        local covered = window.is_always_active and require("ui/uimanager"):getTopmostVisibleWidget() ~= window
        window.is_always_active = false
        if covered then return false end
        return
    end
    local area = field.input.keyboard.dimen
    local ges = event.args and event.args[1]
    if area and ges and ges.pos and ges.pos.y >= require("device").screen:getHeight() - area.h then return true end
end

return fields
