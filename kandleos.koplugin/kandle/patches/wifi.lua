--- KOReader's list of networks and its Wi-Fi messages give way to our Wi-Fi screen (screens/wifi.lua), on
--- a Kindle. NetworkMgr stays informed, so that whoever asked it for a network still works.
return function(tools)
    local log = require("kandle/log")
    local wifi = require("kandle/wifi")

    local function open(after)
        wifi.after = nil
        log.try("open wifi", function()
            local router = require("kandle/router")
            local top = router.current()
            if not (top and top.kandle_screen == "wifi") then router.open("wifi") end
            wifi.after = after
        end)
    end

    --- `ours(self, ...)` where there is a wifid, KOReader's own method elsewhere.
    local function instead(method, ours)
        tools.wrap("ui/network/manager", method, function(original)
            return function(self, ...)
                if not wifi.available() then return original(self, ...) end
                return ours(self, ...)
            end
        end)
    end

    -- Not false: enableWifi would turn Wi-Fi off again.
    instead("reconnectOrShowNetworkMenu", function(self, callback, interactive)
        local long = self.wifi_toggle_long_press
        self.wifi_toggle_long_press = nil
        if interactive and (long or not wifi.connected()) then
            self.pending_connection = false
            open(callback)
            return
        end
        -- wifid joins a saved network by itself; the callback watches for it.
        if callback then callback() end
    end)
    instead("toggleWifiOn", function(self, callback, long_press, interactive)
        wifi.chose()
        self.wifi_toggle_long_press = long_press
        self:enableWifi(callback, interactive)
    end)
    instead("toggleWifiOff", function(self, callback, interactive)
        wifi.chose()
        self:disableWifi(callback, interactive)
    end)
    instead("promptWifiOn", function(_self, callback) open(callback) end)
    instead("promptWifiOff", function() end)
    instead("promptWifi", function(_self, callback) open(callback) end)
    instead("turnOnWifiAndWaitForConnection", function(self, callback)
        if wifi.connected() then
            if callback then callback() end
        else
            open(callback)
        end
    end)
end
