-- books: moby
-- portable: yes
-- Settings, Theme, Restart or turn off, AI, Web search, the key page and the languages, to compare with
-- design/png/ai (13-ai-saved: AiSettings; 13b-web-on: AiWebSearch).
-- The key arrives over HTTP on loopback, typed as from the address page; dev/receive_test.py has the sealed one.
return {
    run = function(h)
        local socket = require("socket")
        local NetworkMgr = require("ui/network/manager")
        local online = true
        NetworkMgr.isWifiOn = function() return true end
        NetworkMgr.isConnected = function() return online end
        NetworkMgr.restoreWifiAsync, NetworkMgr.disableWifi = function() end, function() end
        local system, requests, cannot = require("kandle/system"), {}, {}
        system.can = function(action) return not cannot[action] end
        system.request = function(action) requests[#requests + 1] = action end
        local router, theme = require("kandle/router"), require("kandle/theme")
        require("kandle/wifi")
        local store = require("kandle/ai/store")
        local receive = require("kandle/receive")
        local start, last = receive.start, nil
        receive.start = function(o)
            o.ip = "127.0.0.1"
            local server, why = start(o)
            last = server
            return server, why
        end
        local KEY = "sk-fake-test-" .. ("Qz7"):rep(20)
        store.removeKey()

        local function screen() return router.current() and router.current().kandle_screen end
        local function until_(what, seconds, fn)
            for _ = 1, seconds * 10 do
                if fn() then return h.wait(0.3) end
                h.wait(0.1)
            end
            error("waited in vain: " .. what .. " (" .. h.stack() .. ")")
        end
        local function send(path, body)
            local port = tonumber(last.address:match(":(%d+)$"))
            local client = assert(socket.connect("127.0.0.1", port))
            client:settimeout(0)
            client:send(("POST %s HTTP/1.1\r\nHost: %s\r\nContent-Length: %d\r\n\r\n%s")
                :format(path, last.address, #body, body))
            local answer = ""
            for _ = 1, 50 do
                local data, err, partial = client:receive("*a")
                answer = answer .. (data or partial or "")
                if data or err == "closed" then break end
                h.wait(0.1)
            end
            client:close()
            return answer
        end
        --- As a phone at the typed address: the code, then the key.
        local function post(key)
            local home = assert(send("/code", "code=" .. last.code):match("Location: (/%x+)"))
            return tonumber(send(home .. "/key", "key=" .. key):match("^HTTP/1.1 (%d+)"))
        end

        -- The Wi-Fi screen is registered only where Wi-Fi can be switched: a stand-in elsewhere.
        if not router.registered("wifi") then
            package.loaded["kandle/wifi"].label = function() return "Harbour" end
            router.register("wifi", function() return require("kandle/ui/sheet"):new{} end)
        end

        h.idle(40)
        h.settings()
        local below = 0
        for _, id in ipairs({ "theme", "wifi", "add_books", "lock_style", "ai", "sleep_after", "time_zone",
                              "software_update", "leave" }) do
            local row = h.assert(h.find(id), "no row " .. id)
            h.assert(row.dimen.y > below, id .. " is out of order")
            below = row.dimen.y
        end
        h.shot("01-settings")
        local function told_in_settings()
            local said = {}
            local text = require("kandle/ui/text")
            local new = text.new
            text.new = function(class, o) said[#said + 1] = o.text; return new(class, o) end
            router.current():rebuild(); h.idle()
            text.new = new
            return "|" .. table.concat(said, "|") .. "|"
        end
        h.assert(told_in_settings():find("|No key|", 1, true), "the AI row without a key")

        h.tap("leave"); h.idle()
        h.assert(screen() == "leave" and h.find("reboot") and h.find("off") and h.find("stock"), h.stack())
        h.shot("02-leave")
        h.tap("cancel"); h.idle()
        h.assert(screen() == "settings", h.stack())
        for _, action in ipairs({ "reboot", "off", "stock" }) do
            h.tap("leave"); h.idle()
            h.tap(action); h.idle()
            h.assert(screen() == "power" and #requests == 0, "no question: " .. h.stack())
            h.shot("03-confirm-" .. action)
            h.tap("cancel"); h.idle()
            h.assert(screen() == "settings", h.stack())
        end
        cannot.reboot, cannot.off = true, true
        h.tap("leave"); h.idle()
        h.assert(h.find("stock") and not h.find("reboot") and not h.find("off"), "keys that cannot act")
        h.shot("04-leave-one")
        h.tap("cancel"); h.idle()
        cannot.stock = true
        router.current():rebuild(); h.idle()
        h.assert(not h.find("leave"), "a row with no way out behind it")
        cannot = {}
        router.current():rebuild(); h.idle()

        h.tap("theme"); h.idle()
        h.assert(screen() == "theme", h.stack())
        h.shot("05-theme")
        for _, id in ipairs({ "large", "modern", "night", "paper" }) do
            h.tap("theme_" .. id); h.idle()
            h.assert(theme.current().id == id and screen() == "theme", id .. ": " .. h.stack())
            h.shot("06-theme-" .. id)
        end
        h.tap("back"); h.idle()

        h.tap("ai"); h.idle()
        h.assert(screen() == "ai", h.stack())
        h.shot("07-ai-none")
        h.tap("ai_translate"); h.idle()
        h.assert(screen() == "ai_language", h.stack())
        h.shot("08-translate-into")
        h.tap("language_6"); h.idle()
        h.assert(screen() == "ai" and store.translateInto() == store.LANGUAGES[6], store.translateInto())
        h.shot("09-ai-korean")
        h.tap("ai_answer"); h.idle()
        h.shot("10-answer-in")
        h.tap("back"); h.idle()

        -- done: once, with whether anything changed.
        local told = {}
        local function done(value) told[#told + 1] = tostring(value) end
        for _, case in ipairs({ { "language_6", "false" }, { "back", "false" }, { "language_1", "true" } }) do
            router.open("ai_language", { which = "translate", back = "AI", done = done }); h.idle()
            h.tap(case[1]); h.idle()
            h.assert(screen() == "ai" and told[#told] == case[2], case[1] .. ": " .. tostring(told[#told]))
        end
        h.assert(#told == 3, "done more than once")

        h.tap("ai_key"); until_("server", 30, function() return router.current().server end)
        h.assert(not h.find("remove_key"), "a key to remove where there is none")
        h.shot("11-key")
        h.assert(post("short") == 422 and screen() == "ai_key" and not store.key(), "a short key")
        h.assert(post(KEY) == 200, "the key was not taken")
        until_("saved", 10, function() return router.current().view == "done" end)
        h.assert(store.key() == KEY and not router.current().server and not h.find("remove_key"), "after the key")
        h.shot("12-key-saved")
        h.tap("done"); h.idle()
        h.assert(screen() == "ai", h.stack())
        h.shot("13-ai-saved")

        -- What the AI page and Web search say, as drawn.
        local function said()
            local words = {}
            local text = require("kandle/ui/text")
            local new = text.new
            text.new = function(class, o) words[#words + 1] = o.text; return new(class, o) end
            router.current():rebuild(); h.idle()
            text.new = new
            return "|" .. table.concat(words, "|") .. "|"
        end
        local sent = said()
        h.assert(sent:find("|The text you selected, a few sentences around it, the book\226\128\153s title and author, and what "
            .. "you ask. To answer from the book, also short passages from pages you have read. Nothing is sent before you "
            .. "tap Explain, Translate or Ask.|", 1, true), "what is sent: " .. sent)
        h.assert(sent:find("|On|Web search|", 1, true), "Web search is not on: " .. sent)
        h.assert(h.find("ai_web").dimen.y > h.find("ai_answer").dimen.y, "Web search is not after Answer in")
        h.tap("ai_web"); h.idle()
        h.assert(screen() == "ai_web" and h.find("web_on") and h.find("web_off") and h.find("AI"), h.stack())
        h.assert(store.webSearch(), "not on to begin with")
        h.shot("13b-web-on")
        h.tap("web_off"); h.idle()
        h.assert(screen() == "ai_web" and not store.webSearch() and G_reader_settings:isFalse("kandleos_ai_web"),
                 "off is not stored")
        h.shot("13c-web-off")
        h.tap("back"); h.idle()
        h.assert(screen() == "ai" and said():find("|Off|Web search|", 1, true), "the row, off: " .. h.stack())
        h.shot("13d-ai-web-off")
        h.tap("ai_web"); h.idle()
        h.tap("web_on"); h.idle()
        h.assert(store.webSearch(), "not on again")
        h.tap("back"); h.idle()
        h.assert(screen() == "ai" and said():find("|On|Web search|", 1, true), "the row, on")
        -- Off: nothing but the switch and the key, which can still be removed. Kept over a visit elsewhere.
        h.tap("ai_off"); h.idle()
        h.assert(not store.enabled() and h.find("ai_key") and not h.find("ai_translate") and not h.find("ai_answer")
                 and not h.find("ai_web"), "off")
        h.shot("13-off")
        h.tap("back"); h.idle()
        h.assert(screen() == "settings" and told_in_settings():find("|Off|", 1, true), "the AI row, off")
        h.tap("ai"); h.idle()
        h.assert(not h.find("ai_translate"), "on again by itself")
        store.removeKey(); router.current():rebuild(); h.idle()
        h.assert(not h.find("ai_key"), "a key row with nothing to remove")
        h.shot("13-off-no-key")
        h.assert(store.saveKey(KEY)); h.tap("ai_on"); h.idle()
        h.assert(store.enabled() and h.find("ai_key") and h.find("ai_translate"), "on")

        h.tap("ai_key"); until_("server", 30, function() return router.current().server end)
        h.shot("14-key-with-one")
        h.tap("remove_key"); h.idle()
        h.assert(screen() == "ai_key_remove" and store.key(), h.stack())
        h.shot("15-remove")
        h.tap("cancel"); h.idle()
        h.assert(screen() == "ai_key" and store.key(), "cancel removed it")
        h.tap("remove_key"); h.idle()
        h.tap("yes"); h.idle()
        h.assert(screen() == "ai" and not store.key(), h.stack())

        -- done(saved) from the key screen: left by Back, and by Done after a key.
        router.open("ai_key", { back = "Back", done = done }); until_("server", 30, function() return router.current().server end)
        h.tap("back"); h.idle()
        h.assert(told[#told] == "false" and #told == 4, "back: " .. table.concat(told, ","))
        router.open("ai_key", { back = "Back", done = done }); until_("server", 30, function() return router.current().server end)
        h.assert(post(KEY) == 200, "the key was not taken")
        until_("saved", 10, function() return router.current().view == "done" end)
        h.tap("back"); h.idle()
        h.assert(told[#told] == "true" and #told == 5, "saved: " .. table.concat(told, ","))

        -- No network: the way to one, as Add books.
        online = false
        router.open("ai_key", { back = "AI" }); h.wait(22)
        h.assert(router.current().view == "offline" and h.find("choose_network"), router.current().view)
        h.shot("16-key-offline")
        h.tap("choose_network"); h.wait(0.5)
        h.assert(screen() == "wifi", h.stack())
        h.tap("back"); h.wait(0.5)
        h.tap("back"); h.idle()
        online = true

        -- Every screen of mine under Night and Large.
        for _, id in ipairs({ "night", "large", "modern" }) do
            theme.set(id); h.idle()
            router.clear(); router.tab("settings"); h.idle()
            h.shot("17-" .. id .. "-settings")
            h.tap("leave"); h.idle(); h.shot("18-" .. id .. "-leave"); h.tap("cancel"); h.idle()
            h.tap("ai"); h.idle(); h.shot("19-" .. id .. "-ai")
            h.tap("ai_web"); h.idle(); h.shot("19b-" .. id .. "-web")
            h.tap("back"); h.idle()
            h.tap("ai_key"); until_("server", 30, function() return router.current().server end)
            h.shot("20-" .. id .. "-key")
            h.tap("back"); h.idle()
            h.tap("ai_answer"); h.idle(); h.shot("21-" .. id .. "-answer-in")
            h.tap("back"); h.idle()
        end
        theme.set("paper"); h.idle()
        store.removeKey()

        -- Over a book turned to landscape: upright before either screen is laid out.
        local Device = require("device")
        require("kandle/library").open(h.book("moby")); h.wait(2); h.idle(40)
        for _, case in ipairs({ { "ai_key", { back = "Back" } }, { "ai_language", { which = "answer", back = "Back" } } }) do
            h.reader():handleEvent(require("ui/event"):new("SetRotationMode", Device.screen.DEVICE_ROTATED_CLOCKWISE))
            h.idle(40)
            h.assert(Device.screen:getWidth() > Device.screen:getHeight(), "the book did not turn")
            h.assert(router.open(case[1], case[2]), "did not open " .. case[1]); h.wait(2); h.idle(40)
            h.assert(Device.screen:getWidth() < Device.screen:getHeight(), case[1] .. " in landscape")
            h.shot("22-over-book-" .. case[1])
            h.tap("back"); h.idle(40)
            h.assert(h.reader() and not router.current(), "not back at the book: " .. h.stack())
        end
    end,
}
