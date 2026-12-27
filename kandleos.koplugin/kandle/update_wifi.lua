--- Wi-Fi and staying awake for a screen that receives something, as Add books does them.
---   local link = wifi.take()   turns Wi-Fi on; link:connected(), link:release()
---   local awake = wifi.awake() awake:hold(true|false), and awake:beat() once a second while held
local Device = require("device")
local UIManager = require("ui/uimanager")
local time = require("ui/time")
local log = require("kandle/log")
local radio = require("kandle/wifi")

local OURS = "kandleos_wifi_on" -- setting: we turned Wi-Fi on and have not turned it off (as Add books)
local OFF_SETTLE = time.s(5)    -- after turning Wi-Fi off, how long the interface may still seem to be there
local RESET = time.s(60)

local wifi = {}
local off_at

local function network() return require("ui/network/manager") end

local function ours(on)
    if on then G_reader_settings:makeTrue(OURS) else G_reader_settings:delSetting(OURS) end
    G_reader_settings:flush() -- at once: it is for the start after a crash
end

--- `now`: going to sleep, where nothing can wait for an answer or queue behind another call.
local function off(now)
    off_at = time.now()
    log.try("wifi off", function()
        if not radio.available() then
            network():disableWifi()
        elseif not now then
            radio.power(false)
        elseif not radio.off_now() then
            network():disableWifi()
        end
    end)
    ours(false)
end

local Link = {}

function Link:connected() return network():isWifiOn() and network():isConnected() end

--- Wi-Fi as it was, unless the person has since turned it on or off themselves. `now`: see off().
function Link:release(now)
    if self.released then return end
    self.released = true
    if not self.was_on and self.choices == radio.choices then off(now) end
end

function wifi.take()
    local going = off_at and time.now() - off_at < OFF_SETTLE
    local link = setmetatable({ was_on = not going and radio.on(), choices = radio.choices },
                              { __index = Link })
    if not link.was_on then ours(true) end
    if not link.was_on or not link:connected() then
        log.try("wifi on", function()
            if radio.available() then radio.power(true) else network():restoreWifiAsync() end
        end)
    end
    return link
end

local Awake = {}

--- powerd would sleep 10 minutes after the last touch. Resetting its timer, as KOReader's AutoSuspend
--- does, leaves the power button alone and nothing behind if we are killed.
function Awake:beat()
    if not self.held or not Device:isKindle() or time.now() - (self.reset_at or 0) < RESET then return end
    local powerd = Device.powerd
    if powerd:isCharging() and not powerd:isCharged() then return end
    self.reset_at = time.now()
    powerd:resetT1Timeout()
end

function Awake:hold(on)
    if on == (self.held ~= nil) then return end
    local share = require("pluginshare")
    if on then
        self.held, self.reset_at = { pause = share.pause_auto_suspend }, nil
        share.pause_auto_suspend = true
        self:beat()
    else
        share.pause_auto_suspend = self.held.pause
        self.held = nil
    end
end

function wifi.awake() return setmetatable({}, { __index = Awake }) end

-- Loaded once per start. A run that died with such a screen up left Wi-Fi on.
if G_reader_settings:isTrue(OURS) then UIManager:nextTick(off) end

return wifi
