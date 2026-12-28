-- books: dune
-- portable: yes
-- The ways through, as one reader takes them: the Settings rows in their order, a new network with its
-- password, Add books with the real server before and after a change of network (two loopback addresses stand
-- for the two networks), Send a photo, Software update at a new address, the quick panel's ways to Wi-Fi and
-- Time zone, and the Wi-Fi screen where lipc does not load. Stand-ins for lipc
-- as in pp_wifi. Run with --env KANDLEOS_SUPERVISED=1.
local ffi = require("ffi")
pcall(ffi.cdef, "int setenv(const char *, const char *, int);")
local FAKE = "/dev-kandle/tests/lipc_fake"
ffi.C.setenv("KANDLE_LIPC", FAKE, 1)
ffi.C.setenv("KANDLE_LIPC_STATE", "/tmp/kandle-lipc.lua", 1)
local world = dofile(FAKE .. "/world.lua")

world.save{
    enabled = true, join_time = 1,
    networks = {
        { essid = "Harbour", signal = 5, key_mgmt = "WPA2-PSK", password = "plum-wagon-42" },
        { essid = "Library corner", signal = 4, key_mgmt = "WPA2-PSK", password = "books-and-tea" },
    },
    saved = { { essid = "Library corner", netid = 7, psk = "books-and-tea", secured = "yes" } },
    current = "Library corner", slow = {}, fail = {}, calls = {},
}

return {
    run = function(h)
        local Device = require("device")
        local NetworkMgr = require("ui/network/manager")
        NetworkMgr.isWifiOn = function() return world.load().enabled end
        NetworkMgr.isConnected = function() local s = world.load(); return s.enabled and s.current ~= nil end
        Device.hasWifiToggle = function() return true end
        local router = require("kandle/router")
        local receive = require("kandle/receive")
        local start = receive.start
        receive.start = function(o)
            o.ip = world.load().current == "Harbour" and "127.0.0.2" or "127.0.0.1"
            return start(o)
        end
        local function screen() return router.current() end
        local function top() return screen() and screen().kandle_screen end
        local function until_(what, seconds, fn)
            for _ = 1, seconds * 10 do
                if fn() then return h.wait(0.3) end
                h.wait(0.1)
            end
            error("waited in vain: " .. what .. " (" .. h.stack() .. " " .. tostring(screen() and screen().view) .. ")")
        end
        local function row(name)
            for i = 1, 7 do
                local widget = h.find("net_" .. i)
                if widget and widget.kandle_label == name then return "net_" .. i end
            end
        end
        local function join(name, password)
            until_("search", 30, function() return not screen().searching and row(name) end)
            h.tap(row(name)); h.wait(1)
            if password then
                h.assert(screen().view == "password", screen().view)
                h.type(password); h.tap("join"); h.wait(0.3)
            end
            until_("join " .. name, 60, function() return screen().view == "connected" end)
        end

        h.idle(40)

        h.settings()
        local below = 0
        for _, id in ipairs({ "theme", "wifi", "add_books", "lock_style", "ai", "sleep_after", "time_zone",
                              "software_update", "leave" }) do
            local found = h.find(id)
            if found then
                h.assert(found.dimen.y > below, id .. " is out of order")
                below = found.dimen.y
            else
                h.assert(id == "sleep_after", "no row: " .. id)
            end
        end
        h.assert(below < Device.screen:getHeight(), "the last row is off the screen")
        h.shot("1-settings")

        h.tap("wifi"); h.wait(0.5)
        h.assert(top() == "wifi" and screen().from == "Settings", h.stack())
        join("Harbour", "plum-wagon-42")
        h.tap("done"); h.wait(1)
        h.assert(top() == "settings", h.stack())
        h.assert(require("kandle/wifi").label() == "Harbour", require("kandle/wifi").label())
        h.shot("2-settings-after")

        h.tap("add_books"); until_("server", 30, function() return screen().server end)
        local receiver, before = screen(), screen().server.address
        h.assert(before:find("^127%.0%.0%.2:"), before)
        h.shot("3-add-books")
        h.tap("network"); h.wait(0.5)
        h.assert(top() == "wifi" and screen().from == "Add books", h.stack())
        join("Library corner")
        h.tap("done"); until_("server again", 30, function() return screen() == receiver and receiver.server end)
        h.assert(receiver.server.address:find("^127%.0%.0%.1:"), "the old address stays: " .. receiver.server.address)
        h.assert(receiver.parts.network.what == "Network: Library corner", receiver.parts.network.what)
        h.shot("4-add-books-new-address")
        h.tap("back"); h.idle()

        -- Send a photo offers the same way out when nothing is in reach.
        local state = world.load(); state.current = nil; world.save(state)
        h.tap("lock_style"); h.wait(0.5)
        h.tap("send_photo"); h.wait(23)
        h.assert(screen().view == "offline", screen().view)
        h.shot("5-photo-offline")
        h.tap("choose_network"); h.wait(0.5)
        h.assert(top() == "wifi", h.stack())
        join("Library corner")
        h.tap("done"); until_("photo server", 30, function() return top() == "send_photo" and screen().server end)
        h.shot("6-photo-ready")
        h.tap("back"); h.wait(0.5)
        h.tap("back"); h.wait(0.5)

        -- Software update the same: the receiver starts again at the new network's address. The receiver
        -- itself is software_update.lua's.
        local update = require("kandle/update")
        local can, begin, stop, pending = update.can, update.start, update.stop, update.pending
        update.can = function() return true end
        update.pending, update.stop = function() end, function() end
        update.start = function()
            local address = (world.load().current == "Harbour" and "192.0.2.17" or "198.51.100.4") .. ":8780"
            return { url = "http://" .. address .. "/abc/", address = address, code = "1234" }
        end
        router.tab("settings"); h.idle()
        h.tap("software_update"); h.idle()
        h.tap("update_computer"); until_("receiver", 30, function() return screen().server end)
        local updater = screen()
        h.assert(updater.server.address == "198.51.100.4:8780", updater.server.address)
        h.tap("network"); h.wait(0.5)
        h.assert(top() == "wifi", h.stack())
        join("Harbour") -- saved above
        h.tap("done"); until_("receiver again", 30, function() return screen() == updater and updater.server end)
        h.assert(updater.server.address == "192.0.2.17:8780", "the old address stays: " .. updater.server.address)
        h.shot("9-update-new-address")
        h.tap("back"); h.wait(0.5)
        update.can, update.start, update.stop, update.pending = can, begin, stop, pending

        router.tab("home"); h.idle()
        router.open("quick_panel"); h.wait(1.5)
        h.assert(h.find("quick_wifi") and h.find("quick_time_zone"), "the panel's ways")
        h.shot("7-panel")
        h.hold("quick_wifi"); h.wait(1)
        h.assert(top() == "wifi" and screen().from == "Home", h.stack())
        h.tap("back"); h.wait(0.5)
        router.open("quick_panel"); h.wait(1.5)
        h.tap("quick_time_zone"); h.wait(0.5)
        h.assert(top() == "time_zone", h.stack())
        h.shot("8-time-zone")
        h.tap("back"); h.wait(0.5)
        h.assert(top() == "home", h.stack())

        -- A Kindle whose lipc libraries do not load: the screen stays, says so once, and still answers.
        ffi.C.setenv("KANDLE_LIPC", "/dev-kandle/tests/lipc_broken", 1)
        NetworkMgr.turnOffWifi = function() local w = world.load(); w.enabled = false; world.save(w) end
        NetworkMgr.restoreWifiAsync = function() local w = world.load(); w.enabled = true; world.save(w) end
        router.tab("settings"); h.idle()
        h.tap("wifi"); h.wait(0.5)
        until_("no answer", 40, function() return not screen().searching end)
        h.assert(top() == "wifi" and screen().failed_search, "not said: " .. h.stack())
        h.shot("10-no-lipc")
        h.tap("wifi_off"); h.wait(3)
        h.assert(top() == "wifi" and not world.load().enabled, "Off did nothing")
        h.tap("wifi_on"); h.wait(3)
        until_("on again", 40, function() return not screen().searching end)
        h.assert(top() == "wifi" and world.load().enabled, "On did nothing")
        h.tap("back"); h.wait(0.5)
        h.assert(top() == "settings", h.stack())
        for _, w in ipairs(require("ui/uimanager")._window_stack) do
            h.assert(not w.widget.network_list and not (w.widget.text and (w.widget.ok_text or w.widget.timeout)),
                "a KOReader window is up: " .. tostring(w.widget.text))
        end
    end,
}
