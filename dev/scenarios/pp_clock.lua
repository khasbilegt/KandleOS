-- books: dune
-- portable: yes
-- The time zone: nothing known, the list over the world, a choice applied at once and kept, every rule read
-- by the C library, Amazon's two files, Settings and the quick panel's "Set the time zone".

-- Minutes east of UTC on 15 January and 15 July 2028, from tzdata 2026f.
local EXPECT = {
    ["Etc/GMT+12"] = { -720, -720 },
    ["Pacific/Pago_Pago"] = { -660, -660 },
    ["Pacific/Honolulu"] = { -600, -600 },
    ["America/Adak"] = { -600, -540 },
    ["Pacific/Marquesas"] = { -570, -570 },
    ["America/Anchorage"] = { -540, -480 },
    ["America/Los_Angeles"] = { -480, -420 },
    ["America/Denver"] = { -420, -360 },
    ["America/Phoenix"] = { -420, -420 },
    ["America/Chicago"] = { -360, -300 },
    ["America/Mexico_City"] = { -360, -360 },
    ["America/New_York"] = { -300, -240 },
    ["America/Bogota"] = { -300, -300 },
    ["America/Halifax"] = { -240, -180 },
    ["America/Caracas"] = { -240, -240 },
    ["America/Santiago"] = { -180, -240 },
    ["America/St_Johns"] = { -210, -150 },
    ["America/Sao_Paulo"] = { -180, -180 },
    ["America/Argentina/Buenos_Aires"] = { -180, -180 },
    ["America/Miquelon"] = { -180, -120 },
    ["America/Nuuk"] = { -120, -60 },
    ["America/Noronha"] = { -120, -120 },
    ["Atlantic/Azores"] = { -60, 0 },
    ["Atlantic/Cape_Verde"] = { -60, -60 },
    ["Etc/UTC"] = { 0, 0 },
    ["Atlantic/Reykjavik"] = { 0, 0 },
    ["Europe/London"] = { 0, 60 },
    ["Europe/Berlin"] = { 60, 120 },
    ["Africa/Lagos"] = { 60, 60 },
    ["Europe/Athens"] = { 120, 180 },
    ["Africa/Cairo"] = { 120, 180 },
    ["Africa/Johannesburg"] = { 120, 120 },
    ["Asia/Jerusalem"] = { 120, 180 },
    ["Asia/Beirut"] = { 120, 180 },
    ["Europe/Istanbul"] = { 180, 180 },
    ["Europe/Moscow"] = { 180, 180 },
    ["Asia/Riyadh"] = { 180, 180 },
    ["Africa/Nairobi"] = { 180, 180 },
    ["Asia/Tehran"] = { 210, 210 },
    ["Asia/Dubai"] = { 240, 240 },
    ["Asia/Kabul"] = { 270, 270 },
    ["Asia/Karachi"] = { 300, 300 },
    ["Asia/Tashkent"] = { 300, 300 },
    ["Asia/Almaty"] = { 300, 300 },
    ["Asia/Kolkata"] = { 330, 330 },
    ["Asia/Kathmandu"] = { 345, 345 },
    ["Asia/Dhaka"] = { 360, 360 },
    ["Asia/Yangon"] = { 390, 390 },
    ["Asia/Bangkok"] = { 420, 420 },
    ["Asia/Jakarta"] = { 420, 420 },
    ["Asia/Hovd"] = { 420, 420 },
    ["Asia/Ulaanbaatar"] = { 480, 480 },
    ["Asia/Shanghai"] = { 480, 480 },
    ["Asia/Hong_Kong"] = { 480, 480 },
    ["Asia/Singapore"] = { 480, 480 },
    ["Australia/Perth"] = { 480, 480 },
    ["Australia/Eucla"] = { 525, 525 },
    ["Asia/Tokyo"] = { 540, 540 },
    ["Asia/Seoul"] = { 540, 540 },
    ["Asia/Yakutsk"] = { 540, 540 },
    ["Australia/Darwin"] = { 570, 570 },
    ["Australia/Adelaide"] = { 630, 570 },
    ["Australia/Brisbane"] = { 600, 600 },
    ["Australia/Sydney"] = { 660, 600 },
    ["Asia/Vladivostok"] = { 600, 600 },
    ["Australia/Lord_Howe"] = { 660, 630 },
    ["Pacific/Noumea"] = { 660, 660 },
    ["Pacific/Norfolk"] = { 720, 660 },
    ["Pacific/Fiji"] = { 720, 720 },
    ["Pacific/Auckland"] = { 780, 720 },
    ["Pacific/Chatham"] = { 825, 765 },
    ["Pacific/Apia"] = { 780, 780 },
    ["Pacific/Kiritimati"] = { 840, 840 },
}

-- A TZif file of version 1 with one fixed zone and no rule line, as seen on a 5.19 Kindle. `version` "2" with
-- the second block and no rule line is a file our reader takes and the C library does not.
local function tzif(offset, abbr, version)
    local function int(n)
        n = n % 4294967296
        return string.char(math.floor(n / 16777216), math.floor(n / 65536) % 256, math.floor(n / 256) % 256, n % 256)
    end
    local header = "TZif" .. (version or "\0") .. ("\0"):rep(15)
    local counts = int(0) .. int(0) .. int(0) .. int(0) .. int(1) .. int(#abbr + 1)
    local body = int(offset) .. "\0\0" .. abbr .. "\0"
    local block = header .. counts .. body
    return version and block .. block or block
end

return {
    run = function(h)
        local router = require("kandle/router")
        local clock = require("kandle/clock")
        local function write(path, data)
            local f = assert(io.open(path, "wb"))
            f:write(data)
            f:close()
        end
        local function exported()
            local f = io.open(require("datastorage"):getDataDir() .. "/" .. clock.EXPORT)
            if not f then return end
            local line = f:read("*l")
            f:close()
            return line
        end
        local function screen() return router.current() and router.current().kandle_screen end
        local function hour() return tonumber(os.date("%H")) end
        local utc_hour = function() return tonumber(os.date("!%H")) end
        local function ahead(minutes, when)
            h.assert(clock.offset() == minutes, ("%s: offset %d, not %d"):format(when, clock.offset(), minutes))
        end
        h.idle(40)

        -- A Kindle with no zone at all.
        clock.files = { tz = h.out .. "/tz", var = h.out .. "/tzVar", localtime = h.out .. "/localtime" }
        os.remove(clock.files.tz); os.remove(clock.files.var)
        clock.start()
        h.assert(not clock.chosen() and not clock.known() and not clock.kindle(), "a zone from nowhere")
        h.assert(clock.label() == "Not set", clock.label())
        ahead(0, "unset")

        router.tab("settings"); h.idle()
        h.assert(h.find("time_zone"), "no Time zone row")
        h.shot("1-settings-not-set")

        -- The quick panel asks, quietly.
        router.open("quick_panel"); h.idle()
        h.shot("2-quick-not-set")
        h.assert(h.find("quick_time_zone"), "the quick panel does not ask for the time zone")
        h.tap("quick_time_zone"); h.idle()
        h.assert(screen() == "time_zone", "not the time zone screen: " .. h.stack())
        h.assert(not h.find("zone_kindle"), "a row for Amazon's zone with none to give")
        h.assert(h.find("zone_Etc/UTC"), "with nothing known, not on the page of UTC")
        h.shot("3-list")
        while router.current().page > 1 do h.tap("page_prev"); h.idle() end

        -- Every zone is on some page, once.
        local seen, count = {}, 0
        while true do
            for _, z in ipairs(clock.zones) do
                if h.find("zone_" .. z[1]) then
                    h.assert(not seen[z[1]], "listed twice " .. z[1])
                    seen[z[1]], count = true, count + 1
                end
            end
            local view = router.current()
            if view.page >= view.pages then break end
            local refreshes = h.watchRefreshes()
            h.tap("page_next"); h.idle()
            for _, r in ipairs(refreshes) do h.assert(not r.whole, "a page turn refreshed the whole screen") end
        end
        h.assert(count == #clock.zones, "listed " .. count .. " of " .. #clock.zones)
        h.shot("4-last-page")
        h.swipe("east"); h.idle()
        h.assert(router.current().page == router.current().pages - 1, "no page back by swipe")

        while not h.find("zone_Asia/Singapore") do h.tap("page_prev"); h.idle() end
        local refreshes = h.watchRefreshes()
        h.tap("zone_Asia/Singapore"); h.idle()
        for _, r in ipairs(refreshes) do h.assert(not r.whole, "picking refreshed the whole screen") end
        ahead(480, "picked")
        h.assert((hour() - utc_hour()) % 24 == 8, "os.date is not eight hours ahead")
        h.assert(G_reader_settings:readSetting(clock.SETTING) == "Asia/Singapore" and clock.known(), "not saved")
        h.assert(exported() == "<+08>-8", "for session.sh: " .. tostring(exported()))
        h.shot("5-chosen")
        h.tap("back"); h.idle()
        h.assert(screen() == "settings" and clock.label() == "Singapore", h.stack() .. " " .. clock.label())
        h.shot("6-settings-chosen")
        -- It opens on the page of the choice.
        h.tap("time_zone"); h.idle()
        h.assert(h.find("zone_Asia/Singapore"), "not on the page of the choice")
        router.back(); h.idle()
        router.open("quick_panel"); h.idle()
        h.assert(not h.find("quick_time_zone"), "still asking")
        h.shot("7-quick-chosen")
        h.tap("status_bar"); h.idle()

        -- Every rule is read, with its summer time. os.time{} goes through the zone, so count from UTC.
        local jan, jul = 1831550400, 1847275200 -- 15 January and 15 July 2028, 12:00 UTC
        for _, z in ipairs(clock.zones) do
            clock.choose(z[1])
            local want = EXPECT[z[1]]
            h.assert(want, "no expectation for " .. z[1])
            h.assert(clock.offset(jan) == want[1] and clock.offset(jul) == want[2],
                     ("%s: %d and %d, not %d and %d"):format(z[1], clock.offset(jan), clock.offset(jul), want[1], want[2]))
            h.assert(exported() == z[3], z[1] .. " fell back to a fixed rule")
        end
        -- A place with offset 0 is a choice like any other.
        clock.choose("Europe/London")
        h.assert(clock.known(), "London counts as not set")

        -- Amazon's zone file.
        write(clock.files.tz, tzif(8 * 3600, "AMZ"))
        router.open("time_zone"); h.idle()
        while router.current().page > 1 do h.tap("page_prev"); h.idle() end
        h.assert(h.find("zone_kindle"), "no row for Amazon's zone")
        h.shot("8-kindle-row")
        h.tap("zone_kindle"); h.idle()
        ahead(480, "Amazon's")
        h.assert(clock.chosen() == "kindle" and not exported(), "kindle not saved")
        router.back(); h.idle()
        h.assert(clock.label() == "UTC+8", clock.label())
        clock.choose("America/New_York")
        h.assert(clock.offset(jan) == -300, "New York")
        clock.choose("kindle")
        ahead(480, "back to Amazon's")

        -- "kindle" chosen and nothing left to give: not a choice.
        os.remove(clock.files.tz)
        clock.apply()
        ahead(0, "nothing left")
        h.assert(not clock.known(), "an empty choice counts")

        -- A zone file the C library cannot read: the offset is set all the same.
        write(clock.files.tz, tzif(8 * 3600, "AMZ", "2"))
        clock.apply()
        ahead(480, "a file the C library refuses")
        write(clock.files.tz, tzif(8 * 3600, "AMZ"))

        -- A slim file: its list of changes stops long ago and the rule at its end holds since. The C library
        -- reads it, and its answer is kept, summer and winter.
        local function be(n, size)
            n = n % 4294967296
            local word = string.char(math.floor(n / 16777216), math.floor(n / 65536) % 256, math.floor(n / 256) % 256,
                                     n % 256)
            return size == 8 and "\0\0\0\0" .. word or word
        end
        local head = "TZif2" .. ("\0"):rep(15)
        local zone = be(-18000) .. "\0\0EST\0"
        write(clock.files.tz, head .. be(0) .. be(0) .. be(0) .. be(0) .. be(1) .. be(4) .. zone
            .. head .. be(0) .. be(0) .. be(0) .. be(1) .. be(1) .. be(4) .. be(0, 8) .. "\0" .. zone
            .. "\nEST5EDT,M3.2.0,M11.1.0\n")
        local january, july = 1831550400, 1847275200
        clock.apply()
        h.assert(clock.offset(january) == -300 and clock.offset(july) == -240,
                 ("slim file: %d and %d"):format(clock.offset(january), clock.offset(july)))
        h.assert(clock.kindle(july).offset == -240 and clock.kindle(january).offset == -300, "slim file, as listed")
        write(clock.files.tz, tzif(8 * 3600, "AMZ"))

        -- Not chosen yet: the file is used, and nothing is asked.
        G_reader_settings:delSetting(clock.SETTING)
        clock.apply()
        ahead(480, "unchosen, with a file")
        h.assert(clock.known() and clock.label() == "UTC+8", clock.label())

        -- A file that says plain UTC says nothing; the place in tzVar does.
        write(clock.files.tz, tzif(0, "UTC"))
        clock.apply()
        ahead(0, "plain UTC")
        h.assert(not clock.known(), "plain UTC counts as known")
        write(clock.files.var, "export KINDLE_TZ=Asia/Tokyo\n")
        clock.apply()
        ahead(540, "tzVar")
        h.assert(clock.known(), "tzVar not known")
        -- Which way "GMT+8" counts is not known.
        write(clock.files.var, "KINDLE_TZ=GMT+8\n")
        clock.apply()
        h.assert(not clock.known(), "a GMT+8 was used")
        ahead(0, "GMT+8")

        -- Damaged files, and a chosen "kindle" with nothing left.
        write(clock.files.tz, "TZif2 cut")
        write(clock.files.var, "nonsense")
        clock.choose("kindle")
        ahead(0, "damaged")
        h.assert(clock.label() == "Not set" and not clock.known(), clock.label())
        write(clock.files.tz, "")
        clock.start()

        -- The panel's own reading of a zone file, without a choice (pp_quick).
        G_reader_settings:delSetting(clock.SETTING)
        write(h.out .. "/amz", tzif(8 * 3600, "AMZ"))
        local t = clock.local_time(os.time{ year = 2026, month = 12, day = 23, hour = 13, min = 47 }, h.out .. "/amz")
        h.assert(t.hour == 21 and t.min == 47, "local_time " .. t.hour)

        -- Over a book: the panel asks, the choice is made, and Back is the same page.
        G_reader_settings:delSetting(clock.SETTING)
        os.remove(clock.files.tz); os.remove(clock.files.var)
        clock.apply()
        require("kandle/library").open(h.book("dune")); h.wait(2); h.idle(40)
        local reader = h.assert(h.reader(), "no book: " .. h.stack())
        reader:handleEvent(require("ui/event"):new("GotoPage", 40)); h.idle(40)
        router.open("quick_panel"); h.idle()
        h.tap("quick_time_zone"); h.idle()
        h.assert(screen() == "time_zone" and h.find("Back"), "over a book: " .. h.stack())
        h.shot("9-over-a-book")
        while not h.find("zone_Asia/Singapore") do h.tap("page_next"); h.idle() end
        h.tap("zone_Asia/Singapore"); h.idle()
        h.tap("back"); h.idle()
        h.assert(h.reader() == reader and reader:getCurrentPage() == 40 and not router.current(), h.stack())
        reader:onHome(); h.wait(2); h.idle(40)

        -- Night.
        require("kandle/theme").set("night")
        router.open("time_zone"); h.idle()
        h.shot("10-night")
        router.back()
        require("kandle/theme").set("paper")
    end,
}
