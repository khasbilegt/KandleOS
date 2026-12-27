-- portable: yes
-- Wi-Fi's after-cares, against the stand-ins of pp_wifi: what stays saved after a join that did not work or
-- was left, a radio that wifid says is off, the double tap, the two password fields. --timeout 300.
local ffi = require("ffi")
pcall(ffi.cdef, "int setenv(const char *, const char *, int);")
local FAKE = "/dev-kandle/tests/lipc_fake"
ffi.C.setenv("KANDLE_LIPC", FAKE, 1)
ffi.C.setenv("KANDLE_LIPC_STATE", "/tmp/kandle-lipc.lua", 1)
local world = dofile(FAKE .. "/world.lua")

local SECRET = "plum-wagon-42"
world.save{
    enabled = true, join_time = 1.5, slow = {}, fail = {}, calls = {}, current = "Library corner",
    -- Some firmware takes a profile's number only; a failed join goes back to the earlier network.
    delete_by_number = true, returns = true,
    networks = {
        { essid = "Harbour", signal = 5, key_mgmt = "WPA2-PSK", password = SECRET },
        { essid = "Library corner", signal = 4, key_mgmt = "WPA2-PSK", password = "books-and-tea" },
        { essid = "Mill lane", signal = 3, key_mgmt = "WPA2-PSK", password = SECRET },
    },
    saved = { { essid = "Library corner", netid = 7, psk = "books-and-tea", secured = "yes" },
              { essid = "Mill lane", netid = 8, psk = SECRET, secured = "yes" } },
}
local function change(fn)
    local s = world.load()
    fn(s)
    world.save(s)
end

return {
    run = function(h)
        local NetworkMgr = require("ui/network/manager")
        local UIManager = require("ui/uimanager")
        NetworkMgr.isWifiOn = function() return world.load().enabled end
        NetworkMgr.isConnected = function() local s = world.load(); return s.enabled and s.current ~= nil end
        local router = require("kandle/router")
        local wifi = require("kandle/wifi")
        local function screen() return router.current() end
        local function view() return screen().view end
        local function until_(what, seconds, fn)
            for _ = 1, seconds * 10 do
                if fn() then return h.wait(0.3) end
                h.wait(0.1)
            end
            error("waited in vain: " .. what .. " (" .. tostring(screen() and screen().view) .. " "
                .. tostring(screen() and screen().reason) .. ")")
        end
        local function settled() until_("search", 30, function() return not screen().searching end) end
        local function row(name)
            for i = 1, 7 do
                local widget = h.find("net_" .. i)
                if widget and widget.kandle_label == name then return "net_" .. i end
            end
            error("no row for " .. name)
        end
        local function profile(name)
            for _, p in ipairs(world.load().saved) do if p.essid == name then return p end end
        end
        local function join(password)
            h.wait(1.5); h.type(password); h.tap("join"); h.wait(0.3)
            until_("join", 60, function() return view() ~= "connecting" end)
        end

        h.idle(40)
        local input, held = require("device").input, 0
        local inhibit = input.inhibitInputUntil
        input.inhibitInputUntil = function(self, seconds)
            if seconds == 0.4 then held = held + 1 end
            return inhibit(self, seconds)
        end
        router.open("wifi"); h.wait(0.5); settled()

        -- A view that changes inside the screen holds input, as a new screen does.
        local before = held
        h.tap("more_" .. row("Mill lane")); h.wait(0.5)
        h.assert(view() == "saved" and held > before, "not held after Options: " .. view())
        h.tap("back"); h.wait(0.5)

        -- Each password field keeps its own words.
        local function hint() return screen().pass.input.hint or "" end
        h.tap("other_network"); h.wait(1)
        h.assert(hint():find("open network"), "other: " .. hint())
        h.tap("back"); h.wait(0.5); settled()
        h.tap(row("Harbour")); h.wait(1)
        h.assert(view() == "password" and not hint():find("open network"), "password: " .. hint())
        h.shot("1-password-after-other")

        -- A typo in a new network's password, wifid going back to the earlier one: nothing is left saved.
        join("wrong-guess-1")
        h.assert(view() == "failed" and screen().reason:find("earlier network stays"), tostring(screen().reason))
        h.assert(not profile("Harbour"), "the wrong password stayed saved")
        h.assert(h.find("retype"), "no way to type it again")
        h.shot("2-stayed")
        h.tap("to_list"); h.wait(0.5); settled()

        -- A typo while entering a saved network's password again: the old one stays.
        for _, returns in ipairs({ true, false }) do
            change(function(st) st.returns = returns end)
            h.tap("more_" .. row("Mill lane")); h.wait(0.8)
            h.tap("new_password"); h.wait(0.5)
            join("wrong-guess-2")
            h.assert(view() == "failed", view())
            local kept = profile("Mill lane")
            h.assert(kept and kept.psk == SECRET, "the saved password is lost: " .. tostring(kept and kept.psk))
            h.tap("to_list"); h.wait(0.5); settled()
            change(function(st) st.current = "Library corner" end)
            h.tap("search_again"); h.wait(0.5); settled()
        end

        -- A daemon that does not tell saved passwords: the wrong one is not left as saved.
        change(function(st) st.hides_psk, st.returns = true, true end)
        h.tap("more_" .. row("Mill lane")); h.wait(0.8)
        h.tap("new_password"); h.wait(0.5)
        join("wrong-guess-3")
        h.assert(view() == "failed" and not profile("Mill lane"), "a password that did not work stayed saved")
        h.tap("to_list"); h.wait(0.5); settled()
        change(function(st) st.hides_psk = nil end)

        -- Back while joining a new network, on firmware that takes the number only.
        change(function(st) st.join_time = 20 end)
        h.tap(row("Harbour")); h.wait(1.5); h.type(SECRET); h.tap("join"); h.wait(2)
        h.assert(view() == "connecting", view())
        h.tap("back"); h.wait(4)
        h.assert(not profile("Harbour"), "a half-made profile stayed")
        settled()

        -- Left while entering a saved network's password again, by Back and by sleep: the old one stays.
        local function reenter()
            change(function(st) st.join_time, st.connecting, st.current = 20, nil, "Library corner" end)
            h.tap("search_again"); h.wait(0.5); settled()
            h.tap("more_" .. row("Mill lane")); h.wait(0.8)
            h.tap("new_password"); h.wait(1.5); h.type("wrong-guess-1"); h.tap("join"); h.wait(3)
            h.assert(view() == "connecting" and profile("Mill lane").psk ~= SECRET, "not under way: " .. view())
        end
        local function still(what)
            local kept = profile("Mill lane")
            h.assert(kept and kept.psk == SECRET, what .. ": the saved password is lost")
        end
        change(function(st) -- the check before this one left the network without its profile
            st.saved[#st.saved + 1] = { essid = "Mill lane", netid = 8, psk = SECRET, secured = "yes" }
        end)
        reenter(); h.tap("back"); h.wait(3); still("Back"); settled()
        reenter()
        UIManager:broadcastEvent(require("ui/event"):new("Suspend")); h.wait(3); still("Sleep")
        UIManager:broadcastEvent(require("ui/event"):new("Resume")); h.wait(1); settled()
        -- And asleep while joining a new one: nothing half-made stays.
        h.tap(row("Harbour")); h.wait(1.5); h.type(SECRET); h.tap("join"); h.wait(2)
        UIManager:broadcastEvent(require("ui/event"):new("Suspend")); h.wait(3)
        h.assert(not profile("Harbour"), "a half-made profile stayed over a sleep")
        UIManager:broadcastEvent(require("ui/event"):new("Resume")); h.wait(1); settled()

        change(function(st) st.join_time, st.connecting = 1.5, nil end)
        input.inhibitInputUntil = inhibit

        -- The interface stays while wifid is off, with no Wi-Fi screen up: what we turned off is off.
        router.back(screen()); h.idle()
        NetworkMgr.isWifiOn = function() return true end
        change(function(st) st.enabled, st.current = false, nil end)
        local receivers = require("kandle/update_wifi")
        wifi.refresh()
        until_("heard off", 20, function() return not wifi.on() end)
        for turn = 1, 2 do
            local taken = receivers.take()
            h.assert(taken.was_on == false, "taken for on, turn " .. turn)
            until_("on for a receiver", 30, function() return world.load().enabled end)
            h.wait(1)
            taken:release()
            until_("off after it", 30, function() return not world.load().enabled end)
            h.wait(6) -- past the time the interface is allowed to linger
            h.assert(not wifi.on(), "off is forgotten, turn " .. turn)
        end
        change(function(st) st.enabled, st.current = false, nil end)
        router.open("wifi"); h.wait(2)
        h.assert(not screen().on, "shown as on")
        h.wait(30)
        h.assert(not screen().on and wifi.label() == "Off" and not wifi.on(), "on again by itself")
        local link = require("kandle/update_wifi").take()
        h.assert(link.was_on == false, "taken for on")
        until_("turned on for a receiver", 30, function() return world.load().enabled end)
        link:release()
        until_("and off again", 30, function() return not world.load().enabled end)
        -- Turned on elsewhere: heard of by itself.
        h.wait(8)
        change(function(st) st.enabled = true end)
        until_("noticed", 40, function() return screen().on end)

        -- Going to sleep, off is asked for without waiting.
        link = require("kandle/update_wifi").take()
        link.was_on = false
        change(function(st) st.slow.enable = 3 end)
        local began = h.time.now()
        link:release(true)
        h.assert(h.time.now() - began < h.time.s(1), "the sleep waited for wifid")
        until_("off behind the sleep", 30, function() return not world.load().enabled end)
    end,
}
