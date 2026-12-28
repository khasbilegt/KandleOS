--- Asks GitHub once a day whether there is a newer KandleOS, when Wi-Fi happens to be on: it is never turned
--- on for this. Says nothing; Settings then has the new version in its Software update row.
local UIManager = require("ui/uimanager")
local log = require("kandle/log")

local EVERY = 10 * 60 -- seconds between checks of whether it is due; costs nothing while Wi-Fi is off
local AGAIN = 4 * 60 * 60 -- after a look that brought nothing
local tried

local function check()
    log.try("daily look", function()
        local radio = require("kandle/wifi")
        local releases = require("kandle/releases")
        if tried and math.abs(os.time() - tried) < AGAIN then return end
        if radio.available() and radio.on() and radio.connected() and releases.due() then
            tried = os.time()
            releases.look(function() end)
        end
    end)
    UIManager:scheduleIn(EVERY, check)
end

UIManager:scheduleIn(60, function()
    log.try("update leftovers", function() require("kandle/update").sweep() end)
    check()
end)
