-- books: mongol kubernetes crime
-- portable: yes
-- The quick panel with a Kindle's ranges: light, warmth, Wi-Fi, Night, Sleep, Settings, the bar's clock, battery
-- and zone, and the same bar on Home as time passes and Wi-Fi goes.
return {
    run = function(h)
        local Device = require("device")
        local UIManager = require("ui/uimanager")
        local router = require("kandle/router")
        local NetworkMgr = require("ui/network/manager")
        local units = require("kandle/units")
        local status_bar = require("kandle/ui/status_bar")

        -- the emulator counts to 100 and has no Wi-Fi: stand in a Paperwhite 11
        local pd = Device:getPowerDevice()
        local hasWifiToggle, hasNaturalLight, hasFrontlight = Device.hasWifiToggle, Device.hasNaturalLight, Device.hasFrontlight
        pd.fl_min, pd.fl_max, pd.fl_intensity, pd.hw_intensity = 0, 24, 14, 14
        pd.fl_warmth_max, pd.warmth_scale = 24, 100 / 24
        pd.fl_warmth = pd:fromNativeWarmth(8)
        pd.frontlightWarmthHW = function() return pd.fl_warmth end
        pd.getCapacity = function() return 76 end
        pd.isCharging = function() return false end
        pd:_decideFrontlightState()
        local radio, asked = true, {}
        Device.hasWifiToggle = function() return true end
        NetworkMgr.isWifiOn = function() return radio end
        NetworkMgr.restoreWifiAsync = function() radio = true; asked[#asked + 1] = "on" end
        NetworkMgr.disableWifi = function() radio = false; asked[#asked + 1] = "off" end

        -- what Amazon's settz writes for +8 hours: zic's output for "Zone tz 08:00 - AMZ"
        local zone = h.out .. "/tz"
        local hex = "545a69663200000000000000000000000000000000000000000000000000000000000000000000010000000100000000"
            .. "000000545a696632000000000000000000000000000000000000000000000000000000000000000000000100000004000070800000414d5a000a414d5a2d380a"
        local f = io.open(zone, "wb")
        f:write((hex:gsub("%x%x", function(b) return string.char(tonumber(b, 16)) end)))
        f:close()
        local now = os.time{ year = 2026, month = 12, day = 23, hour = 13, min = 47 }

        local function panel()
            local top = router.current()
            return top and top.kandle_screen == "quick_panel" and top or nil
        end
        local function open(tz)
            router.open("quick_panel", { now = now, tz = tz or zone }); h.idle()
            h.assert(panel(), "no panel: " .. h.stack())
            return panel()
        end

        local signs = function() return h.find("status_bar").canvas[1] end

        h.seed("mongol", { percent = 0.75, ago = 60 })
        h.seed("kubernetes", { ago = 120 })
        h.seed("crime", { ago = 180 })

        -- only a swipe that starts at the top
        router.tab("library"); h.idle()
        h.swipe("south", 618, 800); h.idle()
        h.assert(not panel(), "panel from mid-screen")

        -- the swipe, on the three places that have it
        for _, place in ipairs({ "library", "settings", "home" }) do
            if place == "settings" then router.open(place) else router.tab(place) end
            h.idle()
            h.swipe("south", 618, 30); h.idle()
            h.assert(panel(), place .. ": swipe down did not open the panel: " .. h.stack())
            h.tap("status_bar"); h.idle()
            h.assert(not panel(), place .. ": the bar did not close it")
        end

        local p = open()
        h.assert(signs().time == "21:47", "local time from the zone file: " .. signs().time)
        h.assert(signs().date == "Wednesday 23 December", signs().date)
        h.assert(signs().battery == "76%" and signs().sign == "wifi", "signs: " .. tostring(signs().sign))
        h.assert(not h.find("quick_stock") and not h.find("quick_close"), "keys the design has dropped")
        h.shot("1-panel")

        local refreshes = h.watchRefreshes()
        h.tap("light_up"); h.idle()
        h.assert(pd:frontlightIntensity() == 15, "light up: " .. pd:frontlightIntensity())
        for _, r in ipairs(refreshes) do h.assert(not r.whole and r.mode == "ui", "light step refreshed " .. r.mode) end
        h.tap("light_down"); h.tap("light_down"); h.idle()
        h.assert(pd:frontlightIntensity() == 13, "light down: " .. pd:frontlightIntensity())
        local track = h.find("light").dimen
        h.tap(track.x + track.w - 2, track.y + track.h / 2); h.idle()
        h.assert(pd:frontlightIntensity() == 24, "slider end: " .. pd:frontlightIntensity())
        h.tap("light_up"); h.idle()
        h.assert(pd:frontlightIntensity() == 24, "past the end")
        h.tap(track.x + 2, track.y + track.h / 2); h.idle()
        h.assert(pd:isFrontlightOff(), "slider start should turn the light off")
        h.shot("2-light-off")
        h.tap("light_up"); h.idle()
        h.assert(pd:frontlightIntensity() == 1 and pd:isFrontlightOn(), "on again: " .. pd:frontlightIntensity())

        h.tap("warmth_up"); h.idle()
        h.assert(pd:toNativeWarmth(pd:frontlightWarmth()) == 9, "warmth up")
        for i = 8, 0, -1 do
            h.tap("warmth_down"); h.idle()
            h.assert(pd:toNativeWarmth(pd:frontlightWarmth()) == i, "warmth step " .. i)
        end

        h.tap("quick_wifi"); h.idle()
        h.assert(not radio and p.wifi_on == false, "Wi-Fi off")
        h.shot("3-wifi-off")
        h.tap("quick_wifi"); h.idle()
        h.assert(radio and table.concat(asked, " ") == "off on", "Wi-Fi on: " .. table.concat(asked, " "))

        -- turned on, it joins a network some seconds later, and nothing tells of it
        local is_connected, joined = NetworkMgr.isConnected, false
        NetworkMgr.isConnected = function() return radio and joined end
        h.tap("quick_wifi"); h.idle(); h.tap("quick_wifi"); h.idle()
        h.assert(h.find("quick_wifi").kandle_label == "Not connected", h.find("quick_wifi").kandle_label)
        joined = true
        h.wait(3); h.idle()
        h.assert(h.find("quick_wifi").kandle_label == "Wi-Fi on" and signs().sign == "wifi",
                 "joined, and the panel says: " .. h.find("quick_wifi").kandle_label .. ", " .. tostring(signs().sign))
        NetworkMgr.isConnected = is_connected

        -- the clock moves on by itself
        now = now + 60
        p.now = now
        p:compose()
        refreshes = h.watchRefreshes()
        p.kandle_tick(); h.idle()
        h.assert(signs().time == "21:48", "tick: " .. signs().time)
        h.assert(#refreshes == 1 and refreshes[1].region.h <= units.u(37), "a minute refreshed more than the bar")

        h.swipe("north", 618, 500); h.idle()
        h.assert(not panel(), "swipe up did not close")
        open(); h.tap(618, 1400); h.idle()
        h.assert(not panel(), "tap outside did not close")

        -- Night and back to the theme there was, the panel staying
        local theme = require("kandle/theme")
        theme.set("large"); h.idle()
        open(); h.tap("quick_night"); h.idle()
        h.assert(theme.current().id == "night" and panel(), "no Night: " .. h.stack())
        h.shot("4-night")
        h.tap("quick_night"); h.idle()
        h.assert(theme.current().id == "large" and panel(), "not the theme from before: " .. theme.current().id)
        -- Night chosen in Settings, turned off here
        panel():close(); h.idle(); theme.set("modern"); theme.set("night"); h.idle()
        open(); h.tap("quick_night"); h.idle()
        h.assert(theme.current().id == "modern", "Night chosen in Settings leads back to " .. theme.current().id)
        theme.set("paper"); h.idle()

        -- Settings, and not a second one over it
        h.tap("quick_settings"); h.idle()
        h.assert(not panel() and router.current().kandle_screen == "settings", "no Settings: " .. h.stack())
        h.assert(h.find("back").kandle_label == "Home", h.find("back").kandle_label)
        h.shot("4b-settings")
        -- Wi-Fi switched in the panel: the page under it says so when the panel is gone
        local rebuilt, page = 0, router.current()
        local rebuild = page.rebuild
        page.rebuild = function(...) rebuilt = rebuilt + 1; return rebuild(...) end
        open(); h.tap("status_bar"); h.idle()
        h.assert(rebuilt == 0, "Settings drawn again for nothing")
        open(); h.tap("quick_wifi"); h.idle(); h.tap("quick_wifi"); h.idle()
        h.tap("status_bar"); h.idle()
        h.assert(rebuilt > 0 and router.current() == page, "Settings still shows the old Wi-Fi: " .. h.stack())
        page.rebuild = nil
        open(); h.tap("quick_settings"); h.idle()
        h.tap("back"); h.idle()
        h.assert(router.current().kandle_screen == "home", "two Settings: " .. h.stack())

        -- The bar on Home: a minute, the network and the charger repaint the bar and no more
        local Event = require("ui/event")
        local connected = NetworkMgr.isConnected
        NetworkMgr.isConnected = function() return false end
        for name, event in pairs({ tick = false, network = "NetworkDisconnected", charger = "Charging" }) do
            refreshes = h.watchRefreshes()
            if event == "Charging" then pd.isCharging = function() return true end end
            if event then UIManager:broadcastEvent(Event:new(event)) else router.current().kandle_tick() end
            h.idle()
            h.assert(#refreshes == 1 and refreshes[1].mode == "ui" and refreshes[1].region.h <= units.u(37),
                     name .. ": " .. #refreshes .. " refreshes")
        end
        h.assert(signs().sign == "wifi_none" and signs().charging, "the bar did not hear the news")
        h.shot("4c-home-charging")
        pd.isCharging = function() return false end
        pd.getCapacity = function() return 9 end
        status_bar.forget(); router.current():rebuild(); h.idle()
        h.shot("4d-home-low")
        pd.getCapacity = function() return 76 end
        NetworkMgr.isConnected = connected
        -- Under Settings Home's bar keeps quiet
        local home = router.current()
        router.open("settings"); h.idle()
        refreshes = h.watchRefreshes()
        home.kandle_tick(); h.idle()
        h.assert(#refreshes == 0, "a covered bar refreshed the screen")
        router.back(); h.idle()

        -- an old-style (version 1) file, west of Greenwich, and a broken one
        local old = h.out .. "/tz-v1"
        local v = io.open(old, "wb")
        v:write("TZif", ("\0"):rep(16), ("\0"):rep(12), ("\0"):rep(4), "\0\0\0\1", "\0\0\0\4",
                "\255\255\185\176", "\0\0", "AMZ\0") -- -18000 s
        v:close()
        local west = open(old)
        h.assert(signs().time == "08:48", "version 1 zone file: " .. signs().time)
        west:close(); h.idle()
        v = io.open(old, "wb"); v:write("TZif2"); v:close()
        local broken = open(old)
        h.assert(signs().time == "13:48", "broken zone file: " .. signs().time)
        broken:close(); h.idle()

        local utc = open("/nonexistent")
        h.assert(signs().time == "13:48", "no zone file: " .. signs().time)
        utc:close(); h.idle()

        -- without warmth, and without a light at all: a shorter sheet, no dead rows
        Device.hasNaturalLight = function() return false end
        open()
        h.assert(h.find("light") and not h.find("warmth"), "warmth on a device without it")
        h.shot("5-no-warmth")
        panel():close(); h.idle()
        Device.hasFrontlight = function() return false end
        Device.hasWifiToggle = function() return false end
        open()
        h.assert(not h.find("light") and not h.find("quick_wifi") and h.find("quick_settings"), "rows for missing hardware")
        h.shot("6-bare")
        panel():close(); h.idle()
        Device.hasNaturalLight, Device.hasFrontlight = hasNaturalLight, hasFrontlight
        Device.hasWifiToggle = function() return true end

        -- in a book
        require("kandle/library").open(h.books_dir .. "/kubernetes.epub"); h.wait(2); h.idle()
        h.reader():handleEvent(require("ui/event"):new("GotoPercent", 40)); h.idle()
        open()
        h.shot("7-in-book")
        h.tap("status_bar"); h.idle()
        h.assert(h.reader() and not panel(), "not back in the book: " .. h.stack())

        -- the very top of a page opens it; a little lower opens the book's controls
        h.swipe("south", 618, 30); h.idle()
        h.assert(panel(), "swipe from the top of a page: " .. h.stack())
        h.assert(not h.find("reader_leave"), "the controls opened too")
        h.shot("7b-swiped-in-book")
        h.tap("status_bar"); h.idle()
        h.swipe("south", 618, 150); h.idle()
        h.assert(not panel() and router.current().kandle_screen == "reader_controls", "lower swipe: " .. h.stack())
        -- With the book's bars open, or its Type sheet, the pull from the top takes their place.
        h.swipe("south", 618, 400); h.idle()
        h.assert(not panel() and h.find("reader_leave"), "a swipe in the middle of the page: " .. h.stack())
        h.swipe("south", 618, 30); h.wait(1); h.idle()
        h.assert(panel() and not h.find("reader_leave"), "pulled over the book's bars: " .. h.stack())
        h.shot("7b2-pulled-over-bars")
        h.tap("status_bar"); h.idle()
        h.assert(h.reader() and not router.current(), "the bars came back: " .. h.stack())
        h.shot("7b3-page-again")
        router.open("reader_type"); h.idle()
        h.swipe("south", 618, 30); h.wait(1); h.idle()
        h.assert(panel() and #h.stack() > 0, "pulled over Type: " .. h.stack())
        h.tap("status_bar"); h.idle()
        h.swipe("south", 618, 150); h.idle()
        h.tap(618, 824); h.idle()
        h.assert(not router.current(), "controls kept: " .. h.stack())

        -- Settings and Night over a book, and back to its page
        local page = h.reader():getCurrentPage()
        open(); h.tap("quick_settings"); h.idle()
        h.assert(router.current().kandle_screen == "settings" and h.find("back").kandle_label == "Back", h.stack())
        h.tap("back"); h.idle()
        h.assert(h.reader() and not router.current() and h.reader():getCurrentPage() == page, "not the page: " .. h.stack())
        open(); h.tap("quick_night"); h.wait(2); h.idle(40)
        h.shot("7c-night-in-book")
        h.assert(panel() and h.reader(), "Night lost the panel or the book: " .. h.stack())
        h.tap("quick_night"); h.wait(2); h.idle(40)
        h.tap("status_bar"); h.idle()
        h.shot("7d-day-again")

        open(); h.tap("quick_sleep"); h.wait(1)
        h.assert(Device.screen_saver_mode, "not asleep")
        h.assert(not panel(), "panel kept while asleep")
        h.shot("8-asleep")
        h.resume(); h.idle()
        Device.hasWifiToggle = hasWifiToggle
    end,
}
