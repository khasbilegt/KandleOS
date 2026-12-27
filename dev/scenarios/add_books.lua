-- books: moby
-- portable: yes
-- Add books, with stand-ins for Wi-Fi and kandle/receive: every state, few updates, the books in the
-- Library afterwards, Wi-Fi and sleep put back, a server that ended by itself, and the ways out, each back
-- to where the screen was opened from. Run also --books empty, --theme night, and
-- --env KANDLEOS_SUPERVISED=1 for the heartbeat.
local net = { on = false, connected = false, turned_on = 0, turned_off = 0, chosen = 0 }
local server = { starts = 0, stops = 0 }

return {
    setup = function(h)
        pcall(h.seed, "moby", { percent = 0.4, ago = 60 }) -- a book to resume, when there are books
        package.loaded["kandle/receive"] = {
            start = function(o)
                server.starts = server.starts + 1
                if server.no_address then return nil, "Connect to Wi-Fi first.", true end
                if server.refuse then return nil, server.refuse end
                server.dir, server.ended, server.last = o.dir, nil, nil
                server.send = function(news) server.last = news.items; o.on_change(news) end
                return { url = "http://192.0.2.17:8080/" .. ("k3Qz9vT1"):rep(4) .. "/", address = "192.0.2.17:8080", code = "4827" }
            end,
            stop = function() server.stops = server.stops + 1; server.send = nil end,
            -- As the real one: what it received can still be asked for once it is stopped.
            state = function()
                return { items = server.unheard or server.last or {}, connected = false, ended = server.ended }
            end,
        }
    end,
    run = function(h)
        local NetworkMgr = require("ui/network/manager")
        NetworkMgr.isWifiOn = function() return net.on end
        NetworkMgr.isConnected = function() return net.connected end
        NetworkMgr.restoreWifiAsync = function() net.turned_on = net.turned_on + 1; net.on = true end
        NetworkMgr.disableWifi = function() net.turned_off = net.turned_off + 1; net.on, net.connected = false, false end
        local share = require("pluginshare")
        local router = require("kandle/router")
        local library = require("kandle/library")
        -- The Wi-Fi screen has its own scenario (pp_wifi): here only that it is asked for.
        local Stub = require("kandle/ui/screen"):extend{ build = function() end }
        router.register("wifi", function() net.chosen = net.chosen + 1; return Stub:new{} end)
        local function top() return router.current() and router.current().kandle_screen end
        local function view() return router.current().view end
        local function held() return share.pause_auto_suspend == true end
        local function said(what) return router.current().parts.more.what:find(what, 1, true) end
        local function rows()
            local out = {}
            for i = 0, 5 do
                local part = router.current().parts["row" .. i]
                out[#out + 1] = part and part.what
            end
            return table.concat(out, "\n")
        end
        --- News from the server, shown without waiting out the time between two updates.
        local function heard(news)
            router.current().updated = nil
            server.send(news)
            h.wait(0.5)
        end
        local function lose_wifi()
            net.connected = false
            router.current().lost = 4 -- the fifth second without it
            h.wait(1.5)
        end
        local function enter()
            if top() == "home" then h.tap("tab_library"); h.idle() end
            h.tap("add_books"); h.wait(1)
            h.assert(top() == "add_books", "did not open: " .. h.stack())
        end
        local function gone(what, place)
            h.assert(top() == (place or "library"), what .. ": " .. h.stack())
            h.assert(not held(), what .. ": still kept awake")
        end

        h.idle(40)
        h.assert(top() == router.START, "started on: " .. h.stack())
        h.tap("tab_library"); h.idle(40)
        local before = #library.books()
        h.shot("0-library")

        -- Wi-Fi off: turned on, then nothing in reach, then a network.
        enter()
        h.assert(view() == "wifi" and net.turned_on == 1, "Wi-Fi was not turned on: " .. view())
        h.assert(h.find("back").kandle_label == "Library", "Back does not say where it goes")
        h.assert(not h.find("resume"), "there is no Resume key")
        h.shot("1-wifi")
        router.current().waited = 100
        h.wait(1.5)
        h.assert(view() == "offline", "not offline: " .. view())
        h.shot("2-offline")
        h.tap("choose_network"); h.wait(0.5)
        h.assert(net.chosen == 1 and top() == "wifi", "not to the Wi-Fi screen: " .. h.stack())
        router.back(); h.wait(0.3)
        h.assert(top() == "add_books", "not back: " .. h.stack())
        h.assert(server.starts == 0 and not held(), "served without a network")
        net.connected = true
        h.wait(1.5)
        h.assert(view() == "ready" and server.starts == 1, "not ready: " .. view())
        h.assert(server.dir == library.booksDir(), "wrong folder")
        h.assert(held(), "may fall asleep")
        h.wait(0.5)
        h.shot("3-ready")
        server.send{ items = {}, connected = false, locked = true }
        h.wait(2.5)
        h.shot("3-locked")
        server.send{ items = {}, connected = false }
        h.wait(2.5)

        local refreshes = h.watchRefreshes()
        server.send{ items = {}, connected = true }
        h.wait(2.5)
        h.assert(#refreshes >= 1, "the phone was not noticed")
        for _, r in ipairs(refreshes) do h.assert(not r.whole, "a whole refresh for one line") end

        -- A burst of news: one update at once at most, the next two seconds later.
        h.wait(2)
        local function items(percent, second)
            local list = { { name = "A book with a rather long name that will not fit on one line at all.epub",
                             status = "receiving", percent = percent } }
            if second then list[2] = { name = "second.epub", status = second, percent = 100,
                                       reason = second == "failed" and "not a book" or nil } end
            return { items = list, connected = true }
        end
        server.send(items(1)); h.wait(0.5)
        h.assert(view() == "list", "no list")
        for i = 1, #refreshes do refreshes[i] = nil end
        for percent = 2, 30 do server.send(items(percent)) end
        h.wait(0.5)
        h.assert(#refreshes == 0, "updated again within 2 s: " .. #refreshes)
        h.wait(2)
        h.assert(#refreshes == 1 and not refreshes[1].whole, "one small update expected, got " .. #refreshes)
        h.assert(refreshes[1].region.h < 300, "more than the row was updated: " .. refreshes[1].region.h)
        h.shot("4-receiving")

        -- A book really arrives: a copy with its cover, or a plain one when there is none to copy.
        local text = before > 0 and assert(io.open(h.book("moby"), "rb")):read("*a")
            or "Words."
        local arrived = before > 0 and "arrived.epub" or "arrived.txt"
        local to = assert(io.open(library.booksDir() .. "/" .. arrived, "wb"))
        to:write(text); to:close()
        server.send{ items = { { name = arrived, status = "done", percent = 100 } }, connected = true }
        h.wait(2.5)
        h.shot("5-done")
        server.send(items(100, "failed"))
        h.wait(2.5)
        h.shot("6-failed")
        local many = {}
        for i = 1, 9 do many[i] = { name = "book " .. i .. ".epub", status = "done", percent = 100 } end
        server.send{ items = many, connected = true }
        h.wait(2.5)
        h.shot("7-many")
        server.send{ items = many, connected = true, locked = true }
        h.wait(2.5)
        h.assert(said("wrong codes"), "a dead code is still offered")
        h.shot("7-many-locked")

        -- A failed one among the earlier books is not hidden behind the newer ones.
        many[1] = { name = "book 1.epub", status = "failed", percent = 3, reason = "The connection was lost." }
        heard{ items = many, connected = true }
        h.assert(rows():find("book 1.epub", 1, true), "the failed book is hidden: " .. rows())
        h.assert(rows():find("book 9.epub", 1, true) and not rows():find("book 4.epub", 1, true), "which rows: " .. rows())
        h.assert(router.current().parts.earlier.what == "and 3 more", router.current().parts.earlier.what)
        h.shot("7-many-failed")

        -- Long names that differ at the end still differ on the screen.
        local long = "Достоевский Фёдор Михайлович - Преступление и наказание, том "
        heard{ items = { { name = long .. "1.epub", status = "done", percent = 100 },
            { name = long .. "2.epub", status = "failed", percent = 1, reason = "The connection was lost." },
            { name = long .. "2.pdf", status = "done", percent = 100 } }, connected = true }
        for _, tail in ipairs({ "том 1.epub", "том 2.epub", "том 2.pdf" }) do
            h.assert(rows():find(tail, 1, true), "the end of a name is cut: " .. rows())
        end
        h.assert(rows():find("Достоевский", 1, true) and rows():find("\226\128\166", 1, true), rows())
        h.shot("7-long")
        heard{ items = many, connected = true, locked = true }

        h.tap("back"); h.idle(40)
        gone("back")
        h.assert(server.stops == 1, "server left running")
        h.assert(net.turned_off == 1 and not net.on, "Wi-Fi not put back")
        h.assert(#library.books() == before + 1, "the new book is not there")
        local found
        for _, book in ipairs(library.books()) do
            if book.file == arrived then found = book end
        end
        h.assert(found and found.meta_ready and (before == 0 or found.cover), "no cover for the new book")
        h.assert(h.find("book_1"), "Library not redrawn")
        h.shot("8-library-after")

        -- Wi-Fi already on stays on. The server refuses, then works.
        h.wait(5.5) -- past the time a just turned off interface is not believed
        net.on, net.connected, server.refuse = true, true, "The port is taken."
        enter()
        h.assert(view() == "failed" and not held(), "no failure: " .. view())
        h.shot("9-cannot")
        local tried = server.starts
        h.wait(2.5)
        h.assert(server.starts == tried, "a failure that stays was retried")
        server.refuse = nil
        h.tap("retry"); h.wait(0.5)
        h.assert(view() == "ready" and held(), "retry: " .. view())

        -- Wi-Fi goes away and comes back.
        local starts, stops = server.starts, server.stops
        net.connected = false
        h.wait(6.5)
        h.assert(view() == "offline" and server.stops == stops + 1 and not held(), "lost Wi-Fi: " .. view())
        net.connected = true
        h.wait(1.5)
        h.assert(view() == "ready" and server.starts == starts + 1, "did not come back")

        -- What came before Wi-Fi dropped can still be read after it, together with what comes next.
        heard{ items = { { name = "before.epub", status = "failed", percent = 3, reason = "not a book" } },
               connected = true }
        lose_wifi()
        h.assert(view() == "offline", "lost Wi-Fi again: " .. view())
        net.connected = true
        h.wait(1.5)
        h.assert(view() == "list" and rows():find("before.epub", 1, true), "the list is gone: " .. view())
        heard{ items = { { name = "after.epub", status = "done", percent = 100 } }, connected = true }
        h.assert(rows():find("before.epub", 1, true) and rows():find("after.epub", 1, true), rows())

        if require("kandle/system").supervised() then
            local function beat() local f = io.open("/var/tmp/kandleos.beat"); return f and f:read("*a") end
            local was = beat()
            h.wait(11)
            h.assert(beat() and beat() ~= was, "the heartbeat stopped")
        end

        stops = server.stops
        h.tap("back"); h.idle()
        gone("back")
        h.assert(net.turned_off == 1 and net.on and server.stops == stops + 1, "Wi-Fi that was on was turned off")

        -- Connected, but no IPv4 address yet: asked again until there is one, with no error page.
        server.no_address = true
        net.on, net.connected = true, true
        enter()
        local asked = server.starts
        h.wait(1.5)
        h.assert(view() == "wifi" and server.starts > asked, "without an address: " .. view())
        router.current().waited = 100
        h.wait(1.5)
        h.assert(view() == "offline", "no way to the networks without an address: " .. view())
        server.no_address = false
        h.wait(1.5)
        h.assert(view() == "ready" and held(), "stuck without an address: " .. view())
        -- Try again without an address says so, and still goes on by itself once there is one.
        h.tap("back"); h.idle()
        server.refuse = "The port is taken."
        enter()
        server.refuse, server.no_address = nil, true
        h.tap("retry"); h.wait(0.5)
        h.assert(view() == "failed", "retry without an address: " .. view())
        server.no_address = false
        h.wait(1.5)
        h.assert(view() == "ready", "stuck on the failed page: " .. view())
        -- A book the last poll never told of is still looked for on leaving.
        local refresh, scanned = library.refresh, 0
        library.refresh = function(...) scanned = scanned + 1; return refresh(...) end
        h.tap("back"); h.idle()
        local plain = scanned
        enter(); h.wait(0.5)
        server.unheard, scanned = { { name = "late.epub", status = "done", percent = 100 } }, 0
        h.tap("back"); h.idle()
        h.assert(scanned == plain + 1, "a late book was not looked for: " .. scanned .. " against " .. plain)
        library.refresh, server.unheard = refresh, nil

        -- Reopened while the interface we turned off still seems to be there.
        net.on, net.connected = false, false
        enter(); h.tap("back"); h.idle()
        net.on, net.connected = true, true
        local on, off = net.turned_on, net.turned_off
        enter()
        h.assert(net.turned_on == on + 1, "Wi-Fi was not turned on again")
        h.assert(G_reader_settings:isTrue("kandleos_wifi_on"), "no note that the Wi-Fi is ours")
        h.tap("back"); h.idle()
        h.assert(net.turned_off == off + 1 and not G_reader_settings:isTrue("kandleos_wifi_on"), "Wi-Fi left on")

        -- A run that died with the screen up: the next start turns Wi-Fi off.
        G_reader_settings:makeTrue("kandleos_wifi_on")
        net.on, off = true, net.turned_off
        package.loaded["kandle/update_wifi"] = nil
        require("kandle/update_wifi")
        h.wait(0.5)
        h.assert(net.turned_off == off + 1 and not net.on, "Wi-Fi left on after a crash")
        h.assert(not G_reader_settings:isTrue("kandleos_wifi_on"), "the note stayed")
        h.wait(5.5)

        -- Put to sleep by hand.
        net.on, net.connected = false, false
        enter(); net.connected = true; h.wait(1.5)
        stops = server.stops
        h.suspend()
        h.assert(server.stops == stops + 1 and not net.on and not held(), "awake things left while asleep")
        h.resume(); h.wait(1); h.idle()
        gone("after sleep")

        -- Left alone, on a Kindle: powerd's timer is reset while the server runs, not while charging.
        local Device = require("device")
        local isKindle, powerd, resets, charging = Device.isKindle, Device.powerd, 0, false
        local own = { resetT1Timeout = rawget(powerd, "resetT1Timeout"), isCharging = rawget(powerd, "isCharging"),
                      isCharged = rawget(powerd, "isCharged") }
        Device.isKindle = function() return true end
        powerd.resetT1Timeout = function() resets = resets + 1 end
        powerd.isCharging = function() return charging end
        powerd.isCharged = function() return false end
        net.on, net.connected = true, true
        enter(); h.wait(1)
        h.assert(resets == 1, "resets at the start: " .. resets)
        local function age() router.current().awake.reset_at = router.current().awake.reset_at - h.time.s(61) end
        age(); h.wait(1.5)
        h.assert(resets == 2, "not reset after a minute: " .. resets)
        charging = true; age(); h.wait(1.5)
        h.assert(resets == 2, "reset while charging")
        router.current().active = router.current().active - h.time.s(10 * 60 + 1)
        h.wait(1.5)
        Device.isKindle = isKindle
        for _, name in ipairs({ "resetT1Timeout", "isCharging", "isCharged" }) do powerd[name] = own[name] end
        gone("left alone")

        -- Back goes where the screen was opened from.
        h.wait(5.5) -- past the time a just turned off interface is not believed
        net.on, net.connected = true, true
        h.settings()
        h.tap("add_books"); h.wait(1)
        h.assert(top() == "add_books" and h.find("back").kandle_label == "Settings", "from Settings: " .. h.stack())
        h.tap("back"); h.idle()
        gone("back to Settings", "settings")
        h.tap("back"); h.idle()
        h.assert(top() ~= "settings", h.stack())
        router.tab("home"); h.idle()
        router.open("add_books"); h.wait(1)
        h.assert(h.find("back").kandle_label == "Home", "from Home: " .. h.stack())
        h.tap("back"); h.idle()
        gone("back to Home", "home")

        -- The server ended by itself: no dead code, one line and "Try again".
        enter()
        local starts2 = server.starts
        server.ended = true
        server.send{ items = {}, connected = false, ended = true }
        h.wait(2.5)
        h.assert(view() == "ended" and not held(), "a dead code stays: " .. view())
        h.assert(server.starts == starts2, "started again by itself")
        h.shot("10-ended")
        server.refuse = "The port is taken."
        h.tap("retry"); h.wait(0.5)
        h.assert(view() == "failed", "retry that cannot: " .. view())
        server.refuse = nil
        h.tap("retry"); h.wait(0.5)
        h.assert(view() == "ready" and held() and server.starts == starts2 + 2, "retry after the end: " .. view())
        -- With a book listed, the list stays. Heard by the poll alone, without a call from the server.
        server.send{ items = { { name = "kept.epub", status = "done", percent = 100 } }, connected = true }
        h.wait(2.5)
        server.unheard, server.ended = { { name = "kept.epub", status = "done", percent = 100 },
            { name = "cut.epub", status = "failed", percent = 40, reason = "Stopped before it arrived." } }, true
        h.wait(2.5)
        h.assert(view() == "list" and said("Receiving has stopped.") and h.find("retry") and not held(),
            "the list after the end: " .. view())
        h.shot("11-ended-list")
        server.unheard = nil
        -- Ended, and no address yet: "Try again" says so instead of doing nothing.
        server.no_address = true
        h.tap("retry"); h.wait(0.5)
        h.assert(view() == "failed", "retry without an address after the end: " .. view())
        server.no_address = false
        h.wait(1.5)
        h.assert(view() == "list" and rows():find("kept.epub", 1, true) and rows():find("cut.epub", 1, true),
            "did not come back with what had arrived: " .. view())
        h.tap("back"); h.idle()
        gone("after the end")
    end,
}
