-- books: moby fieldnotes
-- portable: yes
-- The KOReader half of dev/ai_flow_test.py; it does nothing alone. The real screens, kandle/ai, kandle/receive
-- and key store: only Wi-Fi is stood in for, and kandle/ai is pointed at the test's own server. The two
-- halves take turns through files in /out.
return {
    setup = function(h) h.seed("moby", { percent = 0.4, ago = 60 }) end,
    run = function(h)
        local UIManager = require("ui/uimanager")
        local Event = require("ui/event")
        local Geom = require("ui/geometry")
        local Screen = require("device").screen
        local lfs = require("libs/libkoreader-lfs")
        local json = require("rapidjson")
        local router = require("kandle/router")
        local receive = require("kandle/receive")

        local net = { on = false }
        local NetworkMgr = require("ui/network/manager")
        NetworkMgr.isWifiOn = function() return net.on end
        NetworkMgr.isConnected = function() return net.on end
        NetworkMgr.restoreWifiAsync = function() net.on = true end
        NetworkMgr.disableWifi = function() net.on = false end

        local info
        local start = receive.start
        receive.start = function(o) -- passed on as it is; we only read what the screen was told
            local a, b, c = start(o)
            info = a
            return a, b, c
        end

        local function say(name, value)
            local f = assert(io.open(h.out .. "/" .. name .. ".tmp", "w"))
            f:write(json.encode(value or {}))
            f:close()
            os.rename(h.out .. "/" .. name .. ".tmp", h.out .. "/" .. name)
        end
        local function hear(name)
            for _ = 1, 600 do
                if lfs.attributes(h.out .. "/" .. name) then return end
                h.wait(0.1)
            end
            error("the other side never said " .. name)
        end
        --- The other side gets ready (what its server will say next) before the tap that asks.
        local function ready(step)
            say("want-" .. step)
            hear("go-" .. step)
        end

        hear("port")
        hear("questions") -- a file, not the environment: the test looks there for what must not be
        local q1, q2, q3, q4, q5 = io.open(h.out .. "/questions"):read("*l", "*l", "*l", "*l", "*l")
        local port = tonumber(io.open(h.out .. "/port"):read("*a"))
        require("kandle/ai").configure{ host = "api.test", port = port, cafile = h.out .. "/ca.pem", retry_wait = 0.2 }
        local store = require("kandle/ai/store")

        local function screen() return router.current() and router.current().kandle_screen end
        local function at(name, what) h.assert(screen() == name, (what or "expected " .. name) .. ": " .. h.stack()) end
        local function tap(id) h.tap(id); h.idle(40) end
        local function settled(what)
            for _ = 1, 150 do
                local sheet = router.current()
                if screen() == "reader_ai" and sheet.view ~= "wait" and not sheet.streaming then return sheet end
                h.wait(0.1)
            end
            error(what .. ": no answer: " .. h.stack(), 2)
        end

        h.wait(3); h.idle(40)
        require("kandle/library").open(h.book("moby")); h.idle(40)
        local reader = h.assert(h.reader(), "no book: " .. h.stack())
        local found = reader.document:findAllText("insular Tahiti", true, 1, 5, false, 0x00FF)
        h.assert(found and found[1], "no sample passage")
        reader:handleEvent(Event:new("GotoXPointer", found[1].start)); h.idle()

        local function gesture(kind, x, y)
            UIManager:sendEvent(Event:new("Gesture", { ges = kind, time = require("ui/time").now(),
                pos = Geom:new{ x = math.floor(x), y = math.floor(y), w = 0, h = 0 } }))
            UIManager:forceRePaint()
            h.wait(0.4)
        end
        local function select_words()
            local boxes = reader.document:getScreenBoxesFromPositions(found[1].start, found[1]["end"], true)
            local first, last = boxes[1], boxes[#boxes]
            gesture("hold", first.x + 10, first.y + first.h / 2)
            gesture("hold_pan", last.x + last.w - 10, last.y + last.h / 2)
            gesture("hold_release", last.x + last.w - 10, last.y + last.h / 2)
            h.idle()
            at("selection_bar", "no pill")
        end
        local function away() router.closeSheets(); h.idle() end

        --- What has been read and what has not, as text, for the other side to hold against every request.
        local function put(name, text)
            local f = assert(io.open(h.out .. "/" .. name, "w"))
            f:write(text)
            f:close()
        end
        --- Asks, waits for the answer and returns its sheet.
        local function ask(step, question)
            tap("select_ask")
            at("reader_ask")
            ready(step)
            h.type(question)
            h.type("\n"); h.idle()
            local sheet = settled(step)
            h.assert(sheet.view == "answer", step .. ": " .. tostring(sheet.reason))
            return sheet
        end
        --- From the answer to the list of places, and by its first row to the page.
        local function to_place(step, sheet, page_now)
            h.assert(sheet.places and #sheet.places >= (step == "book" and 2 or 1), step .. ": places: " .. tostring(sheet.places and #sheet.places))
            h.assert(h.find("ai_used"), step .. ": no key to the pages")
            say("got-" .. step, { text = sheet.text })
            h.shot(step)
            tap("ai_used")
            at("reader_ai_places")
            h.shot(step .. "-places")
            local place = router.current().params.places[1]
            tap("ai_place_1")
            h.assert(screen() == nil and page_now() == place.page,
                step .. ": not at page " .. tostring(place.page) .. " but " .. page_now() .. " " .. h.stack())
            h.shot(step .. "-at-place")
            h.wait(4.5); h.idle()
        end

        --- On the key screen: the phone sends a key, and the screen says it is saved.
        local function phone(step)
            at("ai_key")
            for _ = 1, 100 do
                if info and router.current().view == "ready" then break end
                h.wait(0.2)
            end
            h.assert(info and router.current().view == "ready" and net.on, "not ready: " .. router.current().view)
            h.shot(step)
            say("info-" .. step, { url = info.url, address = info.address })
            info = nil
            hear("sent-" .. step)
            for _ = 1, 100 do
                if router.current().view == "done" then break end
                h.wait(0.2)
            end
            h.assert(router.current().view == "done", "not saved: " .. router.current().view)
            h.assert(lfs.attributes(store.path(), "permissions") == "rw-------",
                "mode " .. tostring(lfs.attributes(store.path(), "permissions")))
        end

        -- No key and no Wi-Fi: the key comes from the phone, and the question is then asked by itself.
        select_words()
        tap("select_explain")
        h.assert(settled("no key").reason == "no_key", "not the no-key message")
        h.shot("01-no-key")
        tap("ai_add_key")
        ready("first")
        phone("first")
        tap("done")
        local sheet = settled("after the first key")
        h.assert(sheet.view == "answer", "no answer after the key: " .. tostring(sheet.reason))
        h.assert(net.on, "Wi-Fi went off under the question")
        say("got-first", { text = sheet.text })
        h.shot("02-explain")
        away()

        select_words()
        ready("translate")
        tap("select_translate")
        say("got-translate", { text = settled("translate").text })
        h.shot("03-translate")
        away()

        select_words()
        tap("select_ask")
        at("reader_ask")
        ready("ask")
        h.type(q1)
        h.type("\n"); h.idle()
        say("got-ask", { text = settled("ask").text })
        h.shot("04-answer")
        tap("ai_ask")
        at("reader_ask")
        ready("more")
        h.type(q2)
        h.type("\n"); h.idle()
        local text = settled("ask more").text
        say("got-more", { text = text })
        h.shot("05-more")
        tap("ai_save")
        local notes = reader.annotation.annotations
        h.assert(screen() == nil and #notes == 1, "not saved: " .. h.stack())
        h.assert(notes[1].note == q2 .. "\n\n" .. text, "the note: " .. tostring(notes[1].note))
        h.assert(notes[1].text:find("insular Tahiti", 1, true), "the words: " .. notes[1].text)
        h.shot("06-noted")

        -- Cancel while the server says nothing.
        select_words()
        ready("cancel")
        h.tap("select_explain") -- not tap(): the loop is not idle while a question is out
        hear("asked-cancel")
        at("reader_ai")
        h.shot("07-asking")
        tap("ai_cancel")
        at("selection_bar", "Cancel did not go back")
        say("cancelled")
        hear("checked-cancel")
        away()

        -- A key the service does not take.
        select_words()
        ready("refused")
        tap("select_explain")
        h.assert(settled("wrong key").reason == "bad_key", "not the key message")
        h.shot("08-bad-key")
        tap("ai_change_key")
        ready("second")
        phone("second")
        tap("done")
        sheet = settled("after the second key")
        h.assert(sheet.view == "answer", "not asked again: " .. tostring(sheet.reason))
        say("got-second", { text = sheet.text })
        away()

        -- Answered from the book: the real search, in the real child.
        local document = reader.document
        local function page_now() return reader.document:getCurrentPage() end
        h.assert(reader.view.view_mode == "page", "not in page view")
        -- Where the screen ends, taken without the plugin's own measure of it.
        local edge = document:getPageXPointer(page_now() + document:getVisiblePageCount())
        local earlier, later = 0, 0
        for _, hit in ipairs(document:findAllText("Queequeg", true, 0, 2000, false, 0x00FF)) do
            if document:compareXPointers(hit["end"], edge) == 1 then earlier = earlier + 1 else later = later + 1 end
        end
        h.assert(earlier > 0 and later > 0, "the word is not on both sides: " .. earlier .. " " .. later)
        put("read-book", document:getTextFromXPointers(document:getPageXPointer(1), edge))
        put("unread-book", document:getTextFromXPointers(edge, document:getPageXPointer(document:getPageCount())))
        h.log("hits of the word before and after the screen", earlier, later)
        store.setWebSearch(false)
        select_words()
        sheet = ask("book", q3)
        h.assert(sheet.used.book and not sheet.used.web and #sheet.sources == 0, "used")
        to_place("book", sheet, page_now)
        reader:handleEvent(Event:new("GotoXPointer", found[1].start)); h.idle()

        -- Answered from the web: its sources, one of them for the phone, and back.
        store.setWebSearch(true)
        select_words()
        sheet = ask("web", q4)
        h.assert(sheet.used.web and #sheet.sources == 2 and #sheet.places == 0, "web: used")
        say("got-web", { text = sheet.text })
        h.shot("web")
        tap("ai_used")
        at("reader_ai_sources")
        h.shot("web-sources")
        tap("ai_source_1")
        at("reader_ai_source")
        h.shot("web-source")
        tap("ai_back")
        at("reader_ai_sources")
        tap("ai_back")
        at("reader_ai")
        h.assert(router.current().text == sheet.text, "not the same answer")
        tap("ai_close")
        h.assert(screen() == nil and not reader.highlight.selected_text, "the selection stayed: " .. h.stack())

        -- A PDF: its places have boxes, and cross the pipe as well.
        store.setWebSearch(false)
        reader:onHome(); h.idle(40)
        require("kandle/library").open(h.book("fieldnotes")); h.idle(40)
        reader = h.assert(h.reader(), "no PDF: " .. h.stack())
        reader:handleEvent(Event:new("GotoPage", 3)); h.idle()
        local read, unread = {}, {}
        for page = 1, reader.document:getPageCount() do
            for _, line in ipairs(reader.document:getPageTextBoxes(page)) do
                for _, word in ipairs(line) do
                    local into = page <= 3 and read or unread
                    into[#into + 1] = word.word
                end
            end
        end
        h.assert(#unread > 0, "nothing after page 3")
        put("read-pdf", table.concat(read, " "))
        put("unread-pdf", table.concat(unread, " "))
        local line = reader.document:getPageTextBoxes(3)[2]
        local function middle(box)
            local shown = reader.view:pageToScreenTransform(3,
                Geom:new{ x = box.x0, y = box.y0, w = box.x1 - box.x0, h = box.y1 - box.y0 })
            return shown.x + shown.w / 2, shown.y + shown.h / 2
        end
        local x1, y1 = middle(line[2])
        local x2, y2 = middle(line[3])
        gesture("hold", x1, y1)
        gesture("hold_pan", x2, y2)
        gesture("hold_release", x2, y2)
        h.idle()
        at("selection_bar", "no pill over the PDF")
        sheet = ask("pdf", q5)
        to_place("pdf", sheet, function() return reader:getCurrentPage() end)
        h.assert(reader:getCurrentPage() <= 3, "a place beyond the page")
        reader:onHome(); h.idle(40)
        store.setWebSearch(true)
        require("kandle/library").open(h.book("moby")); h.idle(40)
        reader = h.assert(h.reader(), "no book again: " .. h.stack())
        reader:handleEvent(Event:new("GotoXPointer", found[1].start)); h.idle()

        -- Switched off, with a key and Wi-Fi: not offered, and asked all the same it sends nothing.
        store.setEnabled(false)
        select_words()
        h.assert(h.find("select_highlight") and h.find("select_note"), "no Highlight or Note")
        h.assert(not (h.find("select_explain") or h.find("select_translate") or h.find("select_ask")), "AI offered")
        local off
        require("kandle/ai").ask{ kind = "explain", text = "words", on_done = function(result) off = result end }
        h.wait(3)
        h.assert(off and not off.ok and off.reason == "no_answer", "an answer while off")
        away()
        say("off")
        hear("checked-off")
        store.setEnabled(true)

        -- From Settings no question waits: Wi-Fi goes back to off, and the key can be removed.
        net.on = false
        h.reader():onHome(); h.idle(40)
        h.assert(router.open("ai", {}), "no AI screen"); h.idle()
        tap("ai_key")
        phone("third")
        h.shot("09-saved")
        tap("done")
        at("ai")
        h.assert(not net.on, "Wi-Fi stayed on after Settings")
        tap("ai_key")
        tap("remove_key")
        tap("yes")
        at("ai")
        h.assert(not store.key() and not lfs.attributes(store.path()), "the key is still there")
        say("done")
        hear("checked-done")
    end,
}
