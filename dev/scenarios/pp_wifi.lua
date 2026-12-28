-- books: dune
-- portable: yes
-- Wi-Fi: the screen and kandle/wifi.lua for real, down to the process that calls lipc, against stand-ins
-- for the Kindle's two lipc libraries (dev/tests/lipc_fake). On and off, the list and its pages, joining
-- saved, open, new and hidden networks, each way it fails, forgetting, slow and failing calls without the
-- screen waiting, the ways in from Settings, the quick panel, Add books and Software update, and nothing
-- of KOReader's list. Networks and passwords are made up. Takes some minutes: --timeout 480.
local ffi = require("ffi")
pcall(ffi.cdef, "int setenv(const char *, const char *, int);")
local FAKE = "/dev-kandle/tests/lipc_fake"
ffi.C.setenv("KANDLE_LIPC", FAKE, 1)
ffi.C.setenv("KANDLE_LIPC_STATE", "/tmp/kandle-lipc.lua", 1)
local world = dofile(FAKE .. "/world.lua")

local SECRET = "plum-wagon-42"
local function start_world()
    local networks = {
        { essid = "Harbour", signal = 5, key_mgmt = "WPA2-PSK", password = SECRET },
        { essid = "Harbour", signal = 2, key_mgmt = "WPA2-PSK", password = SECRET },
        { essid = "Library corner", signal = 4, key_mgmt = "WPA2-PSK", password = "books-and-tea" },
        { essid = "Open yard", signal = 3, key_mgmt = "" },
        { essid = "Гэрийн сүлжээ Өргөө", signal = 3, key_mgmt = "WPA2-PSK", password = "өвөл-цас-2026" },
        { essid = "Campus", signal = 2, key_mgmt = "WPA2-EAP" },
        { essid = "Caf\233 net", signal = 1, key_mgmt = "" }, -- not UTF-8
        { essid = "A network with a very long name indeed 5G", signal = 1, key_mgmt = "WPA2-PSK", password = "x" },
        { essid = "Back room", signal = 4, key_mgmt = "WPA2-PSK", password = SECRET, hidden = true },
    }
    for i = 1, 9 do
        networks[#networks + 1] = { essid = "Neighbour " .. i, signal = 1, key_mgmt = "WPA2-PSK", password = "n" }
    end
    world.save{
        enabled = true, networks = networks, join_time = 1.5,
        saved = { { essid = "Library corner", netid = 7, psk = "books-and-tea", secured = "yes" },
                  { essid = "Summer house", netid = 8, psk = "gone", secured = "yes" } },
        current = "Library corner", slow = {}, fail = {}, calls = {},
    }
end
local function change(fn)
    local s = world.load()
    fn(s)
    world.save(s)
end
start_world()

return {
    setup = function(h)
        h.seed("dune", { percent = 0.4, ago = 60 })
    end,
    run = function(h)
        local NetworkMgr = require("ui/network/manager")
        local UIManager = require("ui/uimanager")
        NetworkMgr.isWifiOn = function() return world.load().enabled end
        NetworkMgr.isConnected = function() local s = world.load(); return s.enabled and s.current ~= nil end
        -- As frontend/device/kindle/device.lua has it.
        NetworkMgr.turnOnWifi = function(self, cb, interactive) return self:reconnectOrShowNetworkMenu(cb, interactive) end
        local informed = {}
        local broadcast = UIManager.broadcastEvent
        UIManager.broadcastEvent = function(self, event, ...)
            informed[#informed + 1] = event.handler
            return broadcast(self, event, ...)
        end
        local router = require("kandle/router")
        local wifi = require("kandle/wifi")
        local function screen() return router.current() end
        local function top() return screen() and screen().kandle_screen end
        local function view() return screen().view end
        local function until_(what, seconds, fn)
            for _ = 1, seconds * 10 do
                if fn() then return h.wait(0.3) end
                h.wait(0.1)
            end
            error("waited in vain: " .. what .. " (" .. tostring(top()) .. " " .. tostring(screen() and screen().view)
                .. " " .. tostring(screen() and screen().reason) .. ")")
        end
        local function settled() until_("search", 30, function() return not screen().searching end); h.wait(0.3) end
        local function row(name)
            for i = 1, 7 do
                local widget = h.find("net_" .. i)
                if widget and widget.kandle_label == name then return "net_" .. i end
            end
        end
        local function listed(name) return screen().by_name[name] ~= nil end
        local function called(prop)
            for _, c in ipairs(world.load().calls) do
                if c == prop then return true end
            end
        end
        local function forget_calls() change(function(s) s.calls = {} end) end
        local function no_stock()
            for _, w in ipairs(UIManager._window_stack) do
                local widget = w.widget
                h.assert(not widget.network_list, "KOReader's list of networks is up")
                h.assert(not (widget.text and (widget.ok_text or widget.timeout)), "a KOReader message is up: "
                    .. tostring(widget.text))
            end
        end

        h.idle(40)
        h.assert(router.registered("wifi"), "not registered")

        -- From Settings' row, or as it opens it.
        h.settings()
        if h.find("wifi") then h.tap("wifi") else router.open("wifi") end
        h.wait(0.3)
        h.assert(top() == "wifi" and screen().from == "Settings", "from Settings: " .. h.stack())
        settled()
        h.assert(screen().current == "Library corner", "in use: " .. tostring(screen().current))
        h.assert(screen().list[1].essid == "Harbour", "strongest first: " .. screen().list[1].essid)
        local harbours = 0
        for _, net in ipairs(screen().list) do
            if net.essid == "Harbour" then harbours = harbours + 1 end
            h.assert(net.essid ~= "Library corner", "the one in use is listed twice")
        end
        h.assert(harbours == 1, "one row per name: " .. harbours)
        h.assert(not listed("Back room"), "a hidden network in the list")
        h.assert(wifi.label() == "Library corner", "label: " .. wifi.label())
        h.shot("1-list")
        h.tap("page_next"); h.wait(0.5)
        h.assert(screen().page == 2, "no second page")
        h.shot("2-page-two")
        h.tap("page_prev"); h.wait(0.5)

        -- A new network: the password on our keyboard, hidden until Show, starting on the English keys.
        G_reader_settings:saveSetting("kandle_keyboard_layout", "mn")
        h.tap(row("Harbour")); h.wait(1)
        h.assert(view() == "password" and screen().pass:keyboardVisible(), "no password: " .. view())
        h.assert(screen().pass.input.keyboard.layout[1][1].key == "q", "the keyboard does not start in English")
        h.tap("join"); h.wait(0.5)
        h.assert(view() == "password" and screen().notice, "an empty password was taken")
        h.wait(0.5)
        h.type("wrong-guess-1")
        h.assert(screen().pass:getText() == "wrong-guess-1", screen().pass:getText())
        local function shown() return screen().pass.input.text_widget.text or screen().pass.input.text_widget.text_widget.text end
        h.assert(shown() == ("*"):rep(12) .. "1", "not hidden: " .. shown())
        h.shot("3-password")
        h.tap("wifi_password_show"); h.wait(0.5)
        h.assert(shown() == "wrong-guess-1" and screen().pass:keyboardVisible(), "not shown: " .. shown())
        h.shot("3-password-shown")
        h.tap("wifi_password_show"); h.wait(0.5)
        h.assert(shown() == ("*"):rep(13), "not hidden again: " .. shown())
        h.assert(screen().pass:getText() == "wrong-guess-1", "Show changed the password")
        -- Shown and left behind: neither the text nor its being shown goes to the next network.
        h.tap("wifi_password_show"); h.wait(0.3)
        h.tap("back"); h.wait(1); settled()
        h.tap(row("Harbour")); h.wait(1)
        h.assert(screen().pass:getText() == "" and screen().pass.input.text_type == "password", "the password was kept")
        h.type("wrong-guess-1")
        h.tap("join"); h.wait(0.5)
        h.assert(view() == "connecting", "not connecting: " .. view())
        h.assert(screen().pass:getText() == "", "the password stays in the field")
        h.shot("4-connecting")
        until_("wrong password", 60, function() return view() ~= "connecting" end)
        h.assert(view() == "failed" and screen().reason == "The password did not work.", tostring(screen().reason))
        h.shot("5-wrong-password")
        for _, p in ipairs(world.load().saved) do h.assert(p.essid ~= "Harbour", "a wrong password was saved") end
        h.tap("retype"); h.wait(1)
        h.assert(view() == "password", view())
        h.wait(0.5); h.type(SECRET)
        informed = {}
        -- The black key of the keyboard joins too.
        screen().pass.input.enter_callback()
        until_("joined", 60, function() return view() ~= "connecting" end)
        h.assert(view() == "connected", "not connected: " .. tostring(screen().reason))
        h.shot("6-connected")
        local s = world.load()
        h.assert(s.current == "Harbour", "on: " .. tostring(s.current))
        local kept
        for _, p in ipairs(s.saved) do if p.essid == "Harbour" then kept = p end end
        h.assert(kept and kept.psk == SECRET and kept.store == 0 and kept.secured == "yes", "the profile")
        h.assert(table.concat(informed, " "):find("onNetworkConnected"), "NetworkMgr's others were not told")
        h.assert(NetworkMgr.lease_ssid == "Harbour" and not NetworkMgr.pending_connection, "NetworkMgr's state")
        h.assert(wifi.label() == "Harbour", "label: " .. wifi.label())
        h.tap("done"); h.idle()
        h.assert(top() == "settings", "done: " .. h.stack())
        router.open("wifi"); h.wait(0.3); settled()

        -- A saved one: one tap, no password.
        forget_calls()
        h.tap(row("Library corner")); h.wait(0.3)
        until_("saved", 60, function() return view() ~= "connecting" end)
        h.assert(view() == "connected" and world.load().current == "Library corner", view())
        h.assert(not called("createProfile"), "a saved network was made again")

        -- A saved one can be forgotten: its chevron, then the key.
        local function options_of(name)
            local id = h.assert(row(name), name .. " is not on this page")
            h.tap("more_" .. id); h.wait(0.5)
            h.assert(view() == "saved", view())
        end
        h.tap("done"); h.idle()
        router.open("wifi"); h.wait(0.3); settled()
        options_of("Harbour")
        h.shot("7-saved")
        h.tap("forget"); h.wait(0.5)
        until_("forgotten", 30, function() return not screen().job and not screen().searching end)
        for _, p in ipairs(world.load().saved) do h.assert(p.essid ~= "Harbour", "not forgotten") end
        h.assert(listed("Harbour") and not screen().by_name["Harbour"].saved, "still marked saved")

        -- Firmware that takes the profile's number instead of its name.
        change(function(st) st.delete_by_number = true end)
        screen().page = 1
        h.tap("more_current"); h.wait(0.5)
        h.assert(view() == "saved", view())
        h.tap("forget"); h.wait(0.5)
        until_("forgotten by number", 30, function() return not screen().job and not screen().searching end)
        for _, p in ipairs(world.load().saved) do h.assert(p.essid ~= "Library corner", "not forgotten by number") end
        h.assert(not screen().current and not screen().notice, "still in use: " .. tostring(screen().current))
        h.shot("8-not-connected")
        change(function(st) st.delete_by_number = nil end)

        -- Forgetting that does not work says so.
        change(function(st) st.fail.deleteProfile = "Refused" end)
        screen().page = #screen().list > 7 and math.ceil(#screen().list / 7) or 1
        screen():rebuild(); h.wait(0.3)
        options_of("Summer house")
        h.shot("9-saved-away")
        h.tap("forget"); h.wait(0.5)
        until_("forget failed", 30, function() return not screen().job end)
        h.assert(screen().notice == "Could not forget it.", tostring(screen().notice))
        change(function(st) st.fail = {} end)

        -- A saved network that is not there.
        h.tap(row("Summer house")); h.wait(0.3)
        until_("out of reach", 60, function() return view() ~= "connecting" end)
        h.assert(view() == "failed" and screen().reason == "The network is out of reach.", tostring(screen().reason))
        h.shot("10-out-of-reach")
        h.tap("to_list"); h.wait(0.3)
        screen().page = 1; screen():rebuild(); h.wait(0.3)

        -- A saved password that no longer works, then the new one.
        change(function(st) st.saved[#st.saved + 1] = { essid = "Harbour", netid = 55, psk = "old-password", secured = "yes" } end)
        h.tap("search_again"); h.wait(0.3); settled()
        h.tap(row("Harbour")); h.wait(0.3)
        until_("old password", 60, function() return view() ~= "connecting" end)
        h.assert(screen().reason == "The saved password did not work.", tostring(screen().reason))
        h.tap("retype"); h.wait(1.5); h.type(SECRET); h.tap("join"); h.wait(0.3)
        until_("new password", 60, function() return view() ~= "connecting" end)
        h.assert(view() == "connected", tostring(screen().reason))
        h.tap("back"); h.wait(0.5)
        h.assert(view() == "list", view())

        -- An open network joins with one tap; one that wants a user name does not.
        h.tap(row("Campus")); h.wait(0.5)
        h.assert(view() == "failed" and screen().reason:find("user name"), view())
        h.shot("11-user-name")
        h.tap("to_list"); h.wait(0.3)
        h.tap(row("Open yard")); h.wait(0.3)
        until_("open", 60, function() return view() ~= "connecting" end)
        h.assert(view() == "connected" and world.load().current == "Open yard", tostring(screen().reason))
        h.tap("back"); h.wait(0.5)

        -- A hidden network by its name, on the second field.
        h.tap("other_network"); h.wait(1)
        h.assert(view() == "other" and screen().name:keyboardVisible(), "no name field")
        h.tap("join"); h.wait(0.5)
        h.assert(view() == "other" and screen().notice, "an empty name was taken")
        h.wait(1); h.type("Back room")
        h.tap("wifi_password"); h.wait(1); h.type(SECRET)
        h.assert(screen().name:getText() == "Back room" and screen().pass:getText() == SECRET
            and not screen().name:keyboardVisible(), "two keyboards: " .. screen().name:getText())
        h.shot("12-other")
        h.tap("join"); h.wait(0.3)
        until_("hidden", 60, function() return view() ~= "connecting" end)
        h.assert(view() == "connected" and world.load().current == "Back room", tostring(screen().reason))
        h.tap("back"); h.wait(0.5)

        -- A daemon that fails: one line, and nothing half saved.
        change(function(st) st.fail.createProfile = "Refused" end)
        screen().page = 1; screen():rebuild(); h.wait(0.3)
        h.tap(row("Гэрийн сүлжээ Өргөө")); h.wait(1.5); h.type("өвөл-цас-2026"); h.tap("join"); h.wait(0.3)
        until_("refused", 60, function() return view() ~= "connecting" end)
        h.assert(screen().reason == "The network did not answer.", tostring(screen().reason))
        h.shot("13-no-answer")
        change(function(st) st.fail = {} end)
        h.tap("retype"); h.wait(1.5); h.type("өвөл-цас-2026"); h.tap("join"); h.wait(0.3)
        until_("Cyrillic", 60, function() return view() ~= "connecting" end)
        h.assert(view() == "connected", tostring(screen().reason))
        h.tap("back"); h.wait(0.5)

        -- A call that hangs is killed; the screen goes on answering meanwhile.
        local limit = wifi.limits.scan
        wifi.limits.scan = 3
        change(function(st) st.slow.scanList = 60 end)
        local began = h.time.now()
        h.tap("search_again"); h.wait(0.5)
        h.assert(screen().searching and h.time.now() - began < h.time.s(2), "the screen waits for the search")
        h.tap("wifi_off"); h.wait(0.5)
        h.assert(not screen().on, "a tap was not heard during a slow search")
        h.tap("wifi_on"); h.wait(0.3)
        until_("killed", 40, function() return not screen().searching end)
        h.assert(screen().failed_search, "a hung search is not said")
        h.shot("14-no-search")
        wifi.limits.scan = limit
        change(function(st) st.slow = {} end)

        -- Off and on.
        informed = {}
        h.tap("wifi_off"); h.wait(1.5)
        h.assert(not world.load().enabled and wifi.label() == "Off", "still on")
        h.assert(table.concat(informed, " "):find("onNetworkDisconnected"), "not told that it went")
        h.shot("15-off")
        h.tap("wifi_on"); h.wait(1.5); settled()
        h.assert(world.load().enabled and listed("Harbour"), "not on again")

        -- Put to sleep while joining.
        change(function(st) st.join_time = 20 end)
        h.tap(row("Harbour")); h.wait(1)
        h.assert(view() == "connecting", view())
        h.suspend(); h.wait(0.5); h.resume(); h.wait(3); settled()
        h.assert(top() == "wifi" and view() == "list", "after sleep: " .. tostring(view()))
        change(function(st) st.join_time = 1.5; st.connecting = nil end)

        -- The interface stays while wifid is off (not seen on a Kindle): wifid's word counts.
        router.back(screen()); h.idle()
        NetworkMgr.isWifiOn = function() return true end
        change(function(st) st.enabled, st.current = false, nil end)
        router.open("wifi"); h.wait(2)
        h.assert(not screen().on and wifi.label() == "Off", "shown as on: " .. wifi.label())
        NetworkMgr.isWifiOn = function() return world.load().enabled end
        h.tap("wifi_on"); h.wait(1.5); settled()
        h.assert(screen().on and listed("Harbour"), "not on again after wifid's off")

        -- Back while joining a new network leaves nothing saved.
        change(function(st) st.join_time = 20; st.current = nil
            for i = #st.saved, 1, -1 do if st.saved[i].essid == "Harbour" then table.remove(st.saved, i) end end end)
        h.tap("search_again"); h.wait(0.5); settled()
        h.tap(row("Harbour")); h.wait(1.5); h.type(SECRET); h.tap("join"); h.wait(1.5)
        h.assert(view() == "connecting", view())
        h.tap("back"); h.wait(4)
        for _, p in ipairs(world.load().saved) do h.assert(p.essid ~= "Harbour", "a half-made profile stayed") end
        change(function(st) st.join_time = 1.5; st.connecting = nil end)

        -- wifid that does not leave the network it is on: said as that, and nothing is thrown away.
        local function profile(name)
            for _, p in ipairs(world.load().saved) do if p.essid == name then return p end end
        end
        local function try_harbour()
            h.tap(row("Harbour")); h.wait(1.5); h.type(SECRET); h.tap("join"); h.wait(0.3)
            until_("join", 60, function() return view() ~= "connecting" end)
        end
        change(function(st) st.sticky, st.current = true, "Open yard" end)
        h.tap("search_again"); h.wait(0.5); settled()
        try_harbour()
        h.assert(screen().reason:find("earlier network stays"), tostring(screen().reason))
        h.assert(profile("Harbour") and world.load().current == "Open yard", "thrown away, or left")
        h.shot("21-stayed")
        change(function(st) st.sticky, st.current = nil, nil
            for i = #st.saved, 1, -1 do if st.saved[i].essid == "Harbour" then table.remove(st.saved, i) end end end)
        h.tap("to_list"); h.wait(0.3)
        -- Still trying when the time is up: not called a wrong password, and kept.
        change(function(st) st.join_time = 90 end)
        h.tap("search_again"); h.wait(0.5); settled()
        try_harbour()
        h.assert(screen().reason == "The network did not answer.", tostring(screen().reason))
        h.assert(profile("Harbour"), "a slow network's password was thrown away")
        change(function(st) st.join_time, st.connecting = 1.5, nil end)
        h.tap("to_list"); h.wait(0.3)

        -- A name that is not UTF-8 is drawn, and joined by its own bytes.
        h.tap("search_again"); h.wait(0.5); settled()
        local odd, shown = "Caf\233 net", "Caf\239\191\189 net"
        h.assert(listed(odd), "the odd name is gone")
        for _ = 1, 4 do
            if row(shown) then break end
            h.tap("page_next"); h.wait(0.5)
        end
        h.tap(row(shown)); h.wait(0.3)
        until_("odd name", 60, function() return view() ~= "connecting" end)
        h.assert(view() == "connected" and world.load().current == odd, tostring(screen().reason))
        h.shot("22-odd-name")
        h.tap("back"); h.wait(0.5)
        screen().page = 1; screen():rebuild(); h.wait(0.3)

        -- KOReader's own ways to its list lead here, and show nothing of theirs.
        router.back(screen()); h.idle()
        local ran = 0
        change(function(st) st.current = nil end)
        NetworkMgr:toggleWifiOn(function() ran = ran + 1 end, true, true); h.wait(1)
        h.assert(top() == "wifi" and ran == 0 and not NetworkMgr.pending_connection, "long press: " .. h.stack())
        no_stock()
        settled()
        h.tap(row("Open yard")); h.wait(0.3)
        until_("for the caller", 60, function() return view() == "connected" end)
        h.wait(0.5)
        h.assert(ran == 1, "whoever asked for a network was not called: " .. ran)
        router.back(screen()); h.idle()
        for _, way in ipairs({ "promptWifi", "promptWifiOn" }) do
            NetworkMgr[way](NetworkMgr); h.wait(1)
            h.assert(top() == "wifi", way .. ": " .. h.stack())
            no_stock()
            router.back(screen()); h.idle()
        end
        NetworkMgr:promptWifiOff(); h.wait(0.5)
        NetworkMgr:turnOnWifiAndWaitForConnection(function() ran = ran + 1 end); h.wait(0.5)
        h.assert(ran == 2 and top() ~= "wifi", "connected already: " .. ran)
        no_stock()

        -- The quick panel names the network and leads to the screen.
        local Device = require("device")
        local toggle = Device.hasWifiToggle
        Device.hasWifiToggle = function() return true end
        change(function(st) st.current = "Harbour" end)
        router.tab("home"); h.idle()
        router.open("quick_panel"); h.wait(1.5)
        h.assert(h.find("quick_wifi").kandle_label == "Harbour", "the panel does not name the network")
        h.shot("16-panel")
        h.tap("quick_wifi"); h.wait(1.5)
        h.assert(not world.load().enabled, "the panel's key did not turn it off")
        h.shot("17-panel-off")
        h.tap("quick_wifi"); h.wait(1.5)
        h.assert(world.load().enabled, "nor on")
        change(function(st) st.current = "Harbour" end)
        h.hold("quick_wifi"); h.wait(0.5)
        h.assert(top() == "wifi" and screen().from == "Home", "from the panel: " .. h.stack())
        h.tap("back"); h.idle()
        h.assert(top() == "home", h.stack())
        Device.hasWifiToggle = toggle

        -- Add books: the network by name, over to Wi-Fi with the server stopped, and back to a new one.
        local server = { starts = 0, stops = 0 }
        package.loaded["kandle/receive"] = {
            start = function()
                server.starts = server.starts + 1
                local address = (server.starts == 1 and "192.0.2.17" or "198.51.100.4") .. ":8080"
                return { url = "http://" .. address .. "/abc/", address = address, code = "4827" }
            end,
            stop = function() server.stops = server.stops + 1 end,
            state = function() return { items = {}, connected = false } end,
        }
        router.tab("library"); h.idle()
        router.open("add_books"); h.wait(3)
        h.assert(view() == "ready", view())
        h.assert(screen().parts.network.what == "Network: Harbour", screen().parts.network.what)
        h.shot("18-add-books")
        local receiver = screen()
        h.tap("network"); h.wait(0.5)
        h.assert(top() == "wifi" and screen().from == "Add books" and server.stops == 1, "change: " .. h.stack())
        h.wait(6.5) -- past the time Add books gives up in without Wi-Fi: it must not be watching
        h.assert(server.starts == 1, "the server ran under the Wi-Fi screen")
        settled()
        h.tap(row("Open yard")); h.wait(0.3)
        until_("switched", 60, function() return view() == "connected" end)
        h.tap("done"); h.wait(2.5)
        h.assert(screen() == receiver and view() == "ready" and server.starts == 2, "back: " .. h.stack())
        h.assert(receiver.server.address == "198.51.100.4:8080", "the old address stays")
        h.assert(receiver.parts.network.what == "Network: Open yard", receiver.parts.network.what)
        h.tap("back"); h.idle()

        -- Software update the same.
        local update = require("kandle/update")
        local can, start, stop, pending = update.can, update.start, update.stop, update.pending
        local starts, stops = 0, 0
        update.can = function() return true end
        update.pending = function() end
        update.start = function()
            starts = starts + 1
            return { url = "http://192.0.2.17:8780/abc/", address = "192.0.2." .. starts .. ":8780", code = "1234" }
        end
        update.stop = function() stops = stops + 1 end
        router.open("update_computer"); h.wait(3)
        h.assert(view() == "waiting" and h.find("network"), "waiting: " .. tostring(view()))
        h.shot("19-software-update")
        h.tap("network"); h.wait(1)
        h.assert(top() == "wifi" and stops == 1, "change: " .. h.stack())
        h.tap("back"); h.wait(2.5)
        h.assert(top() == "update_computer" and view() == "waiting" and starts == 2, "back: " .. h.stack())
        -- Turned off over there: said here, with the way to it, and not turned on again behind their back.
        h.tap("network"); h.wait(1)
        h.tap("wifi_off"); h.wait(1.5)
        h.tap("back"); h.wait(2.5)
        h.assert(view() == "offline" and not world.load().enabled, "after Off: " .. view())
        h.shot("20-update-off")
        h.tap("back"); h.idle()
        update.can, update.start, update.stop, update.pending = can, start, stop, pending

        -- Our process cannot load the libraries: Wi-Fi still turns off and on, KOReader's own way.
        local asked = {}
        NetworkMgr.turnOffWifi = function() asked[#asked + 1] = "off" end
        NetworkMgr.restoreWifiAsync = function() asked[#asked + 1] = "on" end
        ffi.C.setenv("KANDLE_LIPC", "/dev-kandle/tests/lipc_broken", 1)
        for _, on in ipairs({ false, true }) do
            local done
            wifi.power(on, function(ok) done = ok end)
            until_("power without the libraries", 20, function() return done ~= nil end)
            h.assert(done, "not done")
        end
        h.assert(table.concat(asked, " ") == "off on", "no way back: " .. table.concat(asked, " "))
        ffi.C.setenv("KANDLE_LIPC", FAKE, 1)

        -- The panel over a book: no cut line, and there and back to the page.
        Device.hasWifiToggle = function() return true end
        change(function(st) st.enabled, st.current = true, "Harbour" end)
        router.tab("library"); h.idle()
        h.tap("book_1"); h.wait(3); h.idle(40)
        h.assert(h.reader(), "no book: " .. h.stack())
        local page = h.reader():getCurrentPage()
        router.open("quick_panel"); h.wait(1.5)
        h.assert(h.find("quick_wifi").kandle_label == "Harbour", "no network over a book")
        h.shot("23-panel-over-book")
        h.hold("quick_wifi"); h.wait(1)
        h.assert(top() == "wifi", h.stack())
        h.tap("back"); h.wait(1)
        h.assert(h.reader() and h.reader():getCurrentPage() == page and not top(), "not back to the page: " .. h.stack())
        h.shot("24-back-to-page")
        Device.hasWifiToggle = toggle
    end,
}
