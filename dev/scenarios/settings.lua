-- books: dune
-- portable: yes
-- Settings: what the system cannot do is absent, each way of leaving asks on a sheet, the themes and
-- "Sleep after" take effect in place.
return {
    run = function(h)
        -- The real module, with its answers swapped: nothing is written and nothing quits.
        local system, requests, cannot = require("kandle/system"), {}, {}
        system.can = function(action) return not cannot[action] end
        system.request = function(action) requests[#requests + 1] = action end
        local router, theme = require("kandle/router"), require("kandle/theme")
        -- Rows of screens that may not be there: stand-ins for those, so that every row shows.
        local Sheet = require("kandle/ui/sheet")
        for name, module in pairs({ wifi = "kandle/wifi", lock_style = "kandle/lock_style" }) do
            if not router.registered(name) then
                if not pcall(require, module) then
                    package.loaded[module] = { label = function() return name == "wifi" and "Off" or "Last book" end }
                end
                router.register(name, function() return Sheet:new{} end)
            end
        end
        local function screen() return router.current().kandle_screen end
        h.idle(40)
        h.settings()
        h.assert(screen() == "settings", h.stack())
        h.assert(not h.find("resume"), "Resume with no book read")
        h.shot("0-settings")

        -- The rows, in their order.
        local above = 0
        for _, id in ipairs({ "theme", "wifi", "add_books", "lock_style", "ai", "sleep_after", "time_zone",
                              "software_update", "leave" }) do
            local row = h.find(id)
            if row then
                h.assert(row.dimen.y > above, "rows out of order at " .. id)
                above = row.dimen.y
            else
                h.assert(id == "software_update", "no row " .. id)
            end
        end
        h.assert(above < require("device").screen:getHeight(), "the last row is off the screen")
        h.tap("time_zone"); h.idle()
        h.assert(screen() == "time_zone", h.stack())
        h.tap("back"); h.idle()

        -- A long value in Cyrillic, a label that fails, and the fullest screen: with the update's news.
        local wifi, update = require("kandle/wifi"), require("kandle/update")
        local label, last, installed = wifi.label, update.last, update.installed
        wifi.label = function() return "Гэрийн маш урт нэртэй сүлжээ, хоёрдугаар давхар, зочдын өрөө" end
        update.last = function() return "returned" end
        update.installed = function() return { version = "1.0.0", build = 1798466343 } end
        package.loaded["screens/settings"] = nil
        dofile(require("kandle/env").root .. "/screens/settings.lua")
        router.clear(); router.tab("settings"); h.idle()
        h.shot("0-settings-long")
        h.assert(h.find("leave").dimen.y + h.find("leave").dimen.h <= require("device").screen:getHeight(),
                 "the last row is off the screen")
        wifi.label = function() error("made to fail") end
        router.current():rebuild(); h.idle()
        h.assert(h.find("wifi"), "a failing label took the row")
        wifi.label, update.last, update.installed = label, last, installed
        dofile(require("kandle/env").root .. "/screens/settings.lua")
        router.clear(); router.tab("settings"); h.idle()

        local refreshes = h.watchRefreshes()
        for _, action in ipairs({ "reboot", "off", "stock" }) do
            h.tap("leave"); h.idle()
            h.assert(screen() == "leave", h.stack())
            h.tap(action); h.idle()
            h.assert(screen() == "power" and h.find("yes") and h.find("cancel"), "no question: " .. h.stack())
            h.tap("cancel"); h.idle()
            h.assert(screen() == "settings", "cancel kept the sheet: " .. h.stack())
        end
        for _, r in ipairs(refreshes) do h.assert(not r.whole, "the sheet refreshed the whole screen") end

        h.tap("leave"); h.idle()
        h.tap(618, 300); h.idle()
        h.assert(screen() == "settings", "a tap outside kept the choice")
        h.tap("leave"); h.idle()
        h.tap("off"); h.idle()
        h.tap(618, 300); h.idle()
        h.assert(screen() == "settings", "a tap outside kept the sheet")

        -- A double tap on a key of the choice never confirms.
        for _, action in ipairs({ "reboot", "off", "stock" }) do
            h.tap("leave"); h.idle()
            local row = h.find(action).dimen
            local x, y = row.x + math.floor(row.w * 0.9), row.y + math.floor(row.h / 2)
            h.tap(x, y); h.tap(x, y); h.idle()
            h.assert(#requests == 0, "a double tap confirmed " .. action)
            if screen() == "power" then h.tap("cancel"); h.idle() end
        end

        h.tap("leave"); h.idle()
        h.tap("stock"); h.idle()
        h.tap("yes"); h.idle()
        h.assert(#requests == 1 and requests[1] == "stock", "requests: " .. table.concat(requests, ","))
        h.assert(screen() == "settings", h.stack())

        -- Themes: each sample takes effect, and the screen stays.
        h.tap("theme"); h.idle()
        for _, t in ipairs({ "large", "modern", "night", "paper" }) do
            h.tap("theme_" .. t); h.idle()
            h.assert(theme.current().id == t and screen() == "theme", "theme is " .. theme.current().id)
        end
        h.tap("back"); h.idle()

        -- Sleep after.
        h.assert(h.find("sleep_after"), "no Sleep after row")
        h.tap("sleep_after"); h.idle()
        h.assert(screen() == "sleep_after", h.stack())
        refreshes = h.watchRefreshes()
        h.tap("sleep_1800"); h.idle()
        for _, r in ipairs(refreshes) do h.assert(not r.whole, "picking refreshed the whole screen") end
        h.assert(G_reader_settings:readSetting("auto_suspend_timeout_seconds") == 1800, "not saved")
        h.assert(require("apps/filemanager/filemanager").instance.autosuspend.auto_suspend_timeout_seconds == 1800,
                 "the running timer kept the old value")
        h.tap("back"); h.idle()
        h.assert(screen() == "settings" and require("screens/sleep_after").current() == 1800, h.stack())
        h.shot("1-after-sleep")

        -- Software update opens only once its screen exists.
        if not router.registered("software_update") then
            router.register("software_update", function() return Sheet:new{} end)
            router.current():rebuild(); h.idle()
        end
        h.tap("software_update"); h.idle()
        h.assert(screen() == "software_update", "Software update did not open: " .. h.stack())
        router.back(); h.idle()

        -- Without KOReader's autosuspend there is nothing to set.
        local files = require("apps/filemanager/filemanager").instance
        local plugin = files.autosuspend
        files.autosuspend = nil
        router.current():rebuild(); h.idle()
        h.assert(not h.find("sleep_after"), "a Sleep after row that does nothing")
        files.autosuspend = plugin

        cannot.reboot, cannot.off = true, true
        h.tap("leave"); h.idle()
        h.assert(h.find("stock") and not h.find("reboot") and not h.find("off"), "keys that cannot act are shown")
        h.shot("2-stock-only")
        h.tap("cancel"); h.idle()
        cannot.stock = true
        router.current():rebuild(); h.idle()
        h.assert(not h.find("leave"), "a row with nothing behind it")
        h.tap("back"); h.idle()
        h.assert(screen() == "home", h.stack())
    end,
}
