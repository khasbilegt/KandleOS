--- Small facts that outlive screens and KOReader instances.
local UIManager = require("ui/uimanager")
local safemode = require("kandle/safemode")
local system = require("kandle/system")

local state = {}
local confirmed, failed = false, false
local started

--- fn runs once, when the first screen or book is up.
function state.on_start(fn) started = fn end

--- A screen or a book stayed up for a few seconds: the start worked.
--- Under the supervisor it judges that itself, from the beat this starts.
function state.confirm_start()
    if confirmed or failed then return end
    confirmed = true
    if started then started() end
    if not system.supervised() then UIManager:scheduleIn(5, safemode.succeeded) end
end

state.reader_opened = state.confirm_start

--- A screen threw: this start does not count as a good one. Supervised there is no bare KOReader to
--- fall back to: the exit code has the supervisor start again, or give up on the third time.
function state.failed()
    failed = true
    UIManager:unschedule(safemode.succeeded)
    if system.supervised() then system.quit(1) end
end

function state.has_failed() return failed end

--- A clean quit is not a failed start, unless a screen threw.
function state.quit()
    if not failed and not system.supervised() then safemode.succeeded() end
end

return state
