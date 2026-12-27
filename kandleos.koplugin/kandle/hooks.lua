--- Where features plug into stock KOReader. compat.lua calls these; files in features/ register them.
--- A handler returns true when it has taken over; anything else leaves the stock behaviour.
local log = require("kandle/log")

local hooks = {}
local handlers = {}

--- Names: reader_menu, reader_config, highlight_menu, highlight_tap, define, screensaver,
--- screensaver_setup, quick_panel, tap,
--- theme_changed. See docs/DEVELOPING.md for arguments.
function hooks.set(name, handler)
    if handlers[name] then log.warn("hook replaced:", name) end
    handlers[name] = handler
end

function hooks.has(name) return handlers[name] ~= nil end

--- Returns handled, result.
function hooks.run(name, ...)
    local handler = handlers[name]
    if not handler then return false end
    local ok, handled, result = log.try("hook " .. name, handler, ...)
    if not ok then return false end
    return handled == true, result
end

return hooks
