-- books: dune
-- portable: yes
-- Software update with the real server, child and installer, two made-up slots, a throwaway key and a
-- stand-in for Wi-Fi: every state, the update sent over loopback, leaving and sleep in the middle, the
-- switch asked for, and what last() tells afterwards.
local net = { on = false, connected = false, turned_on = 0, turned_off = 0, chosen = 0 }

return {
    setup = function(h) h.seed("dune", { percent = 0.4, ago = 60 }) end,
    run = function(h)
        local ffi = require("ffi")
        local lfs = require("libs/libkoreader-lfs")
        local socket = require("socket")
        local share = require("pluginshare")
        local NetworkMgr = require("ui/network/manager")
        NetworkMgr.isWifiOn = function() return net.on end
        NetworkMgr.isConnected = function() return net.connected end
        NetworkMgr.restoreWifiAsync = function() net.turned_on = net.turned_on + 1; net.on = true end
        NetworkMgr.disableWifi = function() net.turned_off = net.turned_off + 1; net.on, net.connected = false, false end

        local router = require("kandle/router")
        -- The Wi-Fi screen has its own scenario (pp_wifi): here only that it is asked for.
        local Stub = require("kandle/ui/screen"):extend{ build = function() end }
        router.register("wifi", function() net.chosen = net.chosen + 1; return Stub:new{} end)
        local update = require("kandle/update")
        local system = require("kandle/system")
        local receive = require("kandle/receive")
        local make = dofile("/dev-kandle/tests/update_package.lua")
        local real_start = receive.start
        local no_address = false
        receive.start = function(o)
            if no_address then return nil, "Connect to Wi-Fi first.", true end
            o.ip = "127.0.0.1"
            return real_start(o)
        end

        local top = "/root/kandle"
        local running, other, state = top .. "/a", top .. "/b", top .. "/state"
        local function engine(size) return ("engine "):rep(math.ceil(size / 7)):sub(1, size) end
        local function lay(files)
            for _, file in ipairs(files) do make.write(running .. "/" .. file.path, file.data) end
        end
        local small = engine(200000)
        lay(make.release("0.1.0", 100, small))
        make.write(state .. "/slot", "a\n")
        local key, stranger = make.key(), make.key()
        package.loaded["kandle/update_key"] = key.public64

        local function screen() return router.current() end
        local function name() return screen() and screen().kandle_screen end
        local function view() return screen().view end
        local function held() return share.pause_auto_suspend == true end
        local function until_(what, seconds, fn)
            for _ = 1, seconds * 20 do
                if fn() then return end
                h.wait(0.05)
            end
            error("waited in vain: " .. what .. " (" .. tostring(screen() and screen().view) .. " "
                .. tostring(screen() and screen().reason) .. ")")
        end
        local function open()
            router.open("update_computer"); h.wait(0.5)
            h.assert(name() == "update_computer", "did not open: " .. h.stack())
        end
        local function left(what)
            h.assert(name() ~= "update_computer", what .. ": " .. h.stack())
            h.assert(not held(), what .. ": still kept awake")
            h.assert(not net.on, what .. ": Wi-Fi left on")
        end
        local function port() return tonumber(screen().server.address:match(":(%d+)$")) end
        local function connect(p)
            local client = socket.connect("127.0.0.1", p)
            if client then client:settimeout(0) end
            return client
        end
        --- Sends `data` (all of it, or `upto` bytes) as the computer would, between turns of the UI.
        local function send(data, upto, client)
            local at = screen().server
            local token = at.url:match("/(%x+)$")
            local request = client and data or
                ("POST /%s/upload?name=kandleos-0.2.0-200.kandle HTTP/1.1\r\nHost: %s\r\nContent-Length: %d\r\n\r\n")
                    :format(token, at.address, #data) .. data:sub(1, upto or #data)
            client = client or h.assert(connect(port()), "cannot connect")
            local sent = 0
            while sent < #request do
                local last, err, partial = client:send(request, sent + 1, math.min(#request, sent + 512 * 1024))
                h.assert(last or err == "timeout", err)
                sent = last or partial
                h.wait(0.02)
            end
            return client
        end
        local function package_of(files, k) return make.package(k or key, "0.2.0", 200, files) end
        local function nothing_left(what)
            h.assert(not lfs.attributes(other .. ".new"), what .. ": half a slot left")
            h.assert(not lfs.attributes(require("datastorage"):getDataDir() .. "/kandleos-update-inbox/update.kandle"), what .. ": package left")
        end

        h.idle(40)
        h.assert(router.registered("update_computer"), "not registered")

        -- Where the slot is, as on a Kindle: from the plugin's own folder, before anything is told otherwise.
        local env = require("kandle/env")
        local plugin_root = env.root
        h.assert(update.installed().version == "development", "installed() outside a slot")
        local none, why = update.start{}
        h.assert(not none and why, "started outside a slot")
        h.assert(("/mnt/us/kandleos/a/koreader/plugins/kandleos.koplugin")
            :match("^(.*)/koreader/plugins/kandleos%.koplugin$") == "/mnt/us/kandleos/a", "the Kindle's path")
        make.write("/root/kindle/a/release", "9.9.9\n9\n")
        make.write("/root/kindle/a/koreader/plugins/kandleos.koplugin/main.lua", "")
        env.root = "/root/kindle/a/koreader/./plugins/kandleos.koplugin"
        h.assert(update.installed().version == "9.9.9" and update.installed().build == 9, "installed() in a slot")
        env.root = plugin_root
        update.configure{ slot = running, state = state }

        -- Not started by KandleOS: nothing to switch with.
        net.on, net.connected = true, true
        open(); until_("refusal", 5, function() return view() == "failed" end)
        h.shot("0-cannot")
        h.assert(not h.find("retry"), "a key that can never help")
        h.tap("back"); h.wait(0.5)
        h.assert(name() ~= "update_computer", "did not leave")

        ffi.cdef("int setenv(const char *, const char *, int);")
        ffi.C.setenv("KANDLEOS_SUPERVISED", "1", 1)
        make.write(state .. "/trial", "b\n")
        -- Refused before Wi-Fi is asked for.
        net.on, net.connected = false, false
        open()
        h.assert(view() == "failed" and net.turned_on == 0, "Wi-Fi for an update that cannot be: " .. view())
        h.shot("0-trial")
        h.tap("retry"); h.wait(0.3)
        h.assert(view() == "failed" and net.turned_on == 0, "retry while on trial: " .. view())
        h.tap("back"); h.wait(0.5)
        os.remove(state .. "/trial")

        -- Wi-Fi off: turned on, nothing in reach, then a network.
        net.on, net.connected = false, false
        open()
        h.assert(view() == "wifi" and net.turned_on == 1, "Wi-Fi was not turned on: " .. view())
        h.shot("1-wifi")
        screen().waited = 100
        until_("offline", 3, function() return view() == "offline" end)
        h.shot("2-offline")
        h.tap("choose_network"); h.wait(0.5)
        h.assert(net.chosen == 1 and name() == "wifi", "not to the Wi-Fi screen: " .. h.stack())
        router.back(); h.wait(0.3)
        h.assert(name() == "update_computer", "not back: " .. h.stack())
        net.connected = true
        until_("waiting", 3, function() return view() == "waiting" end)
        h.assert(held(), "may fall asleep")
        h.wait(0.5)
        h.shot("3-waiting")

        -- Connected, but no IPv4 address: the networks are offered, and it goes on once there is one.
        h.tap("back"); h.wait(0.5)
        no_address = true
        net.on, net.connected = true, true
        open()
        h.wait(1.5)
        h.assert(view() == "wifi", "without an address: " .. view())
        screen().waited = 100
        until_("offline without an address", 3, function() return view() == "offline" end)
        no_address = false
        until_("waiting with an address", 3, function() return view() == "waiting" end)

        -- A package from someone else.
        local first_url = screen().server.url
        send(package_of(make.release("0.2.0", 200, small), stranger))
        until_("bad signature", 10, function() return view() == "failed" end)
        h.assert(screen().reason:find("trusted"), screen().reason)
        h.assert(not held() and not net.on, "not quiet after a failure")
        nothing_left("bad signature")
        h.assert(not lfs.attributes(other), "something was written")
        h.shot("4-failed")
        h.tap("retry"); h.wait(0.3)
        net.connected = true
        until_("waiting again", 4, function() return view() == "waiting" end)
        h.assert(screen().server.url ~= first_url, "no new server")

        -- A file that is no update: the sender hears why, then the screen says it.
        local odd = h.assert(connect(port()), "cannot connect")
        local at = screen().server
        send(("POST %s/upload?name=a.epub HTTP/1.1\r\nHost: %s\r\nContent-Length: 4\r\n\r\nbook")
            :format("/" .. at.url:match("/(%x+)$"), at.address), nil, odd)
        until_("refused file", 10, function() return view() == "failed" end)
        h.assert(screen().reason:find("not a KandleOS update"), screen().reason)
        h.assert((odd:receive("*l") or ""):find("415"), "the sender was not told")
        odd:close()
        h.tap("retry"); h.wait(0.3)
        net.connected = true
        until_("waiting once more", 4, function() return view() == "waiting" end)

        -- Sleep while it arrives.
        local data = package_of(make.release("0.2.0", 200, small))
        local p = port()
        send(data, 100)
        until_("receiving", 5, function() return view() == "progress" end)
        h.shot("5-receiving")
        h.suspend()
        h.assert(not connect(p), "port still open in sleep")
        h.assert(not held() and not net.on, "not quiet in sleep")
        nothing_left("sleep while receiving")
        h.resume(); h.wait(0.5)
        left("after sleep")

        -- Leave while it is being unpacked.
        local big = engine(60 * 1024 * 1024)
        lay(make.release("0.1.0", 100, big))
        data = package_of(make.release("0.2.0", 200, big))
        net.on, net.connected = true, true
        open(); until_("waiting", 4, function() return view() == "waiting" end)
        send(data)
        until_("unpacking", 20, function() return lfs.attributes(other .. ".new") ~= nil end)
        h.shot("6-unpacking")
        h.tap("back"); h.wait(0.5)
        h.assert(name() ~= "update_computer" and not held(), "did not leave")
        h.wait(1.5)
        nothing_left("left while unpacking")
        h.assert(not lfs.attributes(other .. "/ready"), "switched to it anyway")
        h.assert(update.state().phase == "ended", "state " .. update.state().phase)

        -- All the way. The screen stays alive while the child works.
        net.on, net.connected = false, false
        open(); net.connected = true
        until_("waiting", 4, function() return view() == "waiting" end)
        local refreshes = h.watchRefreshes()
        local client = send(data, 100)
        until_("receiving", 5, function() return view() == "progress" end)
        for i = #refreshes, 1, -1 do refreshes[i] = nil end
        send(data:sub(101, #data - 1000), nil, client)
        h.wait(2)
        h.assert(#refreshes > 0, "the progress never changed")
        for _, r in ipairs(refreshes) do h.assert(not r.whole, "a whole refresh for one line") end
        send(data:sub(#data - 999), nil, client)
        local seen, longest, last = {}, 0, socket.gettime()
        local page, hears = screen(), screen().changed
        page.changed = function(self, news)
            if seen[#seen] ~= news.phase then seen[#seen + 1] = news.phase end
            return hears(self, news)
        end
        until_("ready", 120, function()
            local now = socket.gettime()
            longest, last = math.max(longest, now - last), now
            return view() == "ready"
        end)
        h.log("phases", table.concat(seen, " "), "longest wait", ("%.2f"):format(longest))
        h.assert(table.concat(seen, " "):find("copying"), "no copying seen")
        h.assert(longest < 1, "the screen stood still")
        h.assert(not held() and not net.on, "not quiet when ready")
        h.assert(update.state().version == "0.2.0" and update.pending() == "0.2.0", "not pending")
        h.assert(lfs.attributes(other .. "/ready") and make.read(other .. "/release") == "0.2.0\n200\n", "other slot")
        h.assert(make.read(running .. "/release") == "0.1.0\n100\n", "the running slot changed")
        nothing_left("ready")
        h.wait(0.5)
        h.shot("7-ready")
        h.suspend(); h.resume(); h.wait(0.5)
        h.assert(name() == "update_computer" and view() == "ready", "ready did not survive sleep: " .. h.stack())

        -- Later, and back again: no Wi-Fi needed.
        h.tap("later"); h.wait(0.5)
        h.assert(name() ~= "update_computer", "did not leave")
        local turned_on = net.turned_on
        open()
        h.assert(view() == "ready" and net.turned_on == turned_on, "not offered again: " .. view())

        -- A newer one may be sent instead; leaving before it has come keeps the one that is ready.
        h.tap("send_another"); h.wait(0.3)
        net.connected = true
        until_("waiting for another", 4, function() return view() == "waiting" end)
        h.tap("back"); h.wait(0.5)
        left("send another, then back")
        open()
        h.assert(view() == "ready" and update.pending() == "0.2.0", "the ready one is gone: " .. view())

        -- Restart now: the word for session.sh, then the end.
        local quit, quits = system.quit, 0
        system.quit = function() quits = quits + 1 end
        os.remove("/var/tmp/kandleos.action")
        h.tap("restart_now"); h.wait(0.5)
        system.quit = quit
        h.assert(quits == 1 and make.read("/var/tmp/kandleos.action") == "update\n", "no restart asked for")
        os.remove("/var/tmp/kandleos.action")
        -- No switch yet: if the power goes now, it is still there to restart into.
        h.assert(update.pending() == "0.2.0", "hidden before it was ever switched to")
        h.tap("back"); h.wait(0.5)

        -- What the next start hears.
        local function fresh(slot)
            package.loaded["kandle/update"] = nil
            local module = require("kandle/update")
            module.configure{ slot = slot, state = state }
            return module
        end
        local note = require("datastorage"):getDataDir() .. "/kandleos-update"
        local kept = make.read(note)
        local after = fresh(running)
        h.assert(after.last() == nil, "returned, though never switched to")
        h.assert(after.pending() == "0.2.0", "not offered after a switch that never came")
        -- session.sh's mark.
        make.write(other .. "/switched", "")
        h.assert(not after.pending(), "offered twice")
        make.write(note, kept)
        after = fresh(running)
        h.assert(after.last() == "returned" and after.last() == nil, "returned is told once")
        h.assert(fresh(running).last() == nil, "told at a second start")
        make.write(note, kept)
        make.write(state .. "/trial", "a\n")
        after = fresh(other)
        h.assert(after.installed().version == "0.2.0" and after.installed().build == 200, "installed()")
        h.assert(after.last() == "installed", "installed")
        h.assert(fresh(other).last() == nil, "told twice while on trial")
        h.assert(fresh(running).last() == "returned", "a release that gave way on its first start")
        h.assert(fresh(top).installed().version == "development", "no release file")
    end,
}
