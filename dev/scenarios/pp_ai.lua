-- books: dune fieldnotes mongol
-- portable: yes
-- Explain, Translate and Ask over a book, against a stand-in for the AI layer: every state with a picture,
-- the sheet's place, what would be sent, cancelling at each point, notes, refreshes; what an answer looked
-- up (the waiting lines, the foot and its key, the pages and sources sheets, a source for the phone).
-- KANDLE_CASE: "place" (positions, a page end, words, PDF), "talk" (language, Ask, long answers, notes),
-- "fail" (messages, cancel), "wide" (a book in landscape), "lookup" (waiting lines, feet, the pages used),
-- "sources" (sources, one source, closing them, landscape). None: all six, with --timeout 900.
-- Try also --theme night, large and modern.
local ffi = require("ffi")
pcall(ffi.cdef, "int setenv(const char *, const char *, int);")

local LONG = "The passage turns the desert inward. A sietch, a Fremen settlement cut into the rock, stands for a small "
    .. "calm place inside a person. Around it lies everything we only half understand, as the open sand lies around "
    .. "the cliff.\nThe warning is simple: remember the way, because nothing outside will remember it for you."
local WORD = "A sietch is a Fremen settlement: a cave community cut into the rock, where people live out of the heat and "
    .. "keep their water. Here it is a picture for the calm place inside a person."
local MN = "Энэ амаргүй цөл хоргодох хадан хясааг хүрээлдэг шиг аянчин бүрийн дотор ус, намуухан яриагаар дүүрэн "
    .. "ганц нууц суурин оршдог ч түүнийг хагас дутуу ойлгосон амьдралын бүх салхи шуурга хүрээлж байдаг."
local PAGES = (LONG .. "\n"):rep(4) .. "The end."

local function stand_ins(h)
    local ai = { asked = {}, has_key = true }
    function ai.ready() return ai.has_key end
    function ai.name() return "Claude" end
    function ai.ask(o)
        local job = { cancelled = false }
        function job:cancel() self.cancelled = true end
        o.job = job
        ai.asked[#ai.asked + 1] = o
        return job
    end
    local store = { LANGUAGES = { "Монгол", "English", "Русский", "中文", "日本語", "한국어", "Deutsch" },
                    into = "Монгол", answer = "English" }
    function store.translateInto() return store.into end
    function store.setTranslateInto(name) store.into = name end
    function store.answerIn() return store.answer end
    function store.setAnswerIn(name) store.answer = name end
    function store.key() return ai.has_key and "stand-in" or nil end
    function store.enabled() return not ai.off end
    package.loaded["kandle/ai"], package.loaded["kandle/ai/store"] = ai, store
    -- The places an answer used are made up here, so the way to a page is only noted (dev/ai_flow_test.py
    -- goes to real ones).
    local search = require("kandle/book_search")
    search.gone = {}
    function search.go(item)
        search.gone[#search.gone + 1] = item
        require("kandle/router").clear()
    end
    return ai, store, search
end

return {
    setup = function(h)
        ffi.C.setenv("KANDLEOS_SUPERVISED", "1", 1)
        ffi.C.setenv("KANDLEOS_RUN_DIR", "/out", 1)
        h.seed("dune", { percent = 0.4, ago = 60 })
    end,
    run = function(h)
        local UIManager = require("ui/uimanager")
        local Event = require("ui/event")
        local Geom = require("ui/geometry")
        local Screen = require("device").screen
        local router = require("kandle/router")
        local units = require("kandle/units")
        local page_lines = require("kandle/ui/page_lines")
        local textutil = require("kandle/textutil")
        local passage = require("kandle/passage")
        local W, H = Screen:getWidth(), Screen:getHeight()
        local case = os.getenv("KANDLE_CASE")
        local function wanted(name) return not case or case == name end
        local ai, store, search = stand_ins(h)

        local radio = require("kandle/wifi")
        local net = { on = true, up = true, powered = 0 }
        radio.on = function() return net.on end
        radio.connected = function() return net.on and net.up end
        radio.chose = function() end
        radio.power = function(on) net.on, net.powered = on, net.powered + 1 end

        -- Stand-ins for the screens that others make.
        local Screen_ = require("kandle/ui/screen")
        local visited
        for _, route in ipairs({ "wifi", "ai_key" }) do
            local Stub = Screen_:extend{}
            function Stub:build(canvas)
                canvas:add(48, 96, require("kandle/ui/text"):new{ text = "stand-in: " .. route })
            end
            router.register(route, function(params)
                visited = { route = route, params = params }
                return Stub:new{}
            end)
        end

        local function screen() return router.current() and router.current().kandle_screen end
        local step = 0
        --- No window that is not ours, the page, or one a patch has dressed.
        local function clean(what)
            local book = package.loaded["apps/reader/readerui"].instance
            local files = package.loaded["apps/filemanager/filemanager"].instance
            for _, window in ipairs(UIManager._window_stack) do
                local w = window.widget
                local ours = w.kandle_screen or w.kandle_dressed or w == book or w == files or w.KEYS
                h.assert(ours, what .. ": a stock window: " .. tostring(w.name or w.id or w.title or w.text or w))
            end
        end
        local function shot(name)
            step = step + 1
            clean(name)
            h.shot(("%02d-%s"):format(step, name))
        end
        local function at(name, what) h.assert(screen() == name, (what or "expected " .. tostring(name)) .. ": " .. h.stack()) end
        local function tap(id) h.tap(id); h.idle(40) end
        local function standby() return UIManager._prevent_standby_count or 0 end

        h.wait(4); h.idle(40)
        local reader
        local function open_book(name)
            if h.reader() then h.reader():onHome(); h.idle(40) end
            require("kandle/library").open(h.book(name)); h.idle(40)
            reader = h.assert(h.reader(), "did not open: " .. h.stack())
        end
        open_book("dune")
        local found = reader.document:findAllText("hidden sietch", true, 1, 5, false, 0x00FF)
        h.assert(found and found[1], "no sample passage")
        local found_passage = found[1].start
        reader:handleEvent(Event:new("GotoXPointer", found[1].start)); h.idle()
        local home_page = reader:getCurrentPage()
        --- The page before is full: selections at its top, middle and foot.
        local function turn(to)
            home_page = to
            reader:handleEvent(Event:new("GotoPage", to)); h.idle()
        end
        local sample = home_page

        local function gesture(kind, x, y)
            UIManager:sendEvent(Event:new("Gesture", { ges = kind, time = require("ui/time").now(),
                pos = Geom:new{ x = math.floor(x), y = math.floor(y), w = 0, h = 0 } }))
            UIManager:forceRePaint()
            h.wait(0.4)
        end
        --- Measuring takes crengine's drawn selection away, as in the plugin: the check puts it back.
        local function lines()
            local out = page_lines.get(reader)
            local selected = reader.rolling and reader.highlight.selected_text
            if selected and selected.pos0 then reader.document:getTextFromXPointers(selected.pos0, selected.pos1, true) end
            return out
        end
        --- A selection over part of line n (negative: from the end) and the next.
        local function select_line(n)
            local l = lines()
            -- A theme with other type leaves other lines on the page.
            if n < 0 then n = math.max(1, #l + n + 1) end
            local a, b = l[n], l[n + 1] or l[n]
            gesture("hold", W * 0.3, (a.top + a.bottom) / 2)
            gesture("hold_pan", W * 0.6, (b.top + b.bottom) / 2)
            gesture("hold_release", W * 0.6, (b.top + b.bottom) / 2)
            h.idle()
            at("selection_bar", "no pill on line " .. n)
        end
        local function centre(word)
            for _, item in ipairs(reader.document:findAllText(word, true, 1, 2000, false, 0x10FF) or {}) do
                if reader.document:getPageFromXPointer(item.start) == reader:getCurrentPage() then
                    local b = reader.document:getScreenBoxesFromPositions(item.start, item["end"], true)
                    if b and b[1] then return math.floor(b[1].x + b[1].w / 2), math.floor(b[1].y + b[1].h / 2) end
                end
            end
            error("not on the page: " .. word, 2)
        end
        local function job() return ai.asked[#ai.asked] end
        local function say(text) job().on_text(text); h.idle() end
        local function answer(result) job().on_done(result); h.idle() end
        local function ok(text, cut) answer({ ok = true, text = text, cut = cut or false }) end
        local function away()
            router.closeSheets(); h.idle()
            h.assert(screen() == nil and not reader.highlight.selected_text, "not let go: " .. h.stack())
            h.assert(standby() == 0, "standby still held: " .. standby())
        end
        --- The sheet's ground is between two lines, and its keys stand KEY_GAP above its end.
        local function placed(what, id)
            local sheet = router.current()
            local area = sheet.areas[1].dimen
            local edge = sheet.dock == "top" and area.y + area.h or area.y
            for _, l in ipairs(lines()) do
                h.assert(edge <= l.top + 3 or edge >= l.bottom - 3, what .. ": the edge cuts a line at " .. edge)
            end
            if id == false then return end -- the small sheet has no last row
            local key = h.find(id or "ai_close")
            h.assert(key, what .. ": no " .. (id or "ai_close"))
            local ending = sheet.dock == "top" and area.y + area.h or H
            local close = key.dimen
            h.assert(close.y >= area.y and close.y + close.h <= area.y + area.h, what .. ": the keys are off the sheet")
            h.assert(reader:getCurrentPage() == home_page or not reader.rolling, what .. ": the page moved")
            local gap = ending - (key.dimen.y + key.dimen.h)
            h.assert(math.abs(gap - units.u(28)) <= 2, ("%s: %d under the keys"):format(what, gap))
            h.assert(reader:getCurrentPage() == home_page or not reader.rolling, what .. ": the page moved")
        end
        local function clear_of_selection(what)
            local area = router.current().areas[1].dimen
            local boxes = reader.highlight.selected_text.sboxes
            for _, b in ipairs(boxes) do
                h.assert(b.y >= area.y + area.h - 2 or b.y + b.h <= area.y + 2, what .. ": the sheet covers the words")
            end
        end

        --- The words are still grey on the screen.
        local function marked(what)
            if require("kandle/theme").current().id == "night" or not reader.rolling then return end
            UIManager:forceRePaint()
            local b = h.assert(reader.highlight.selected_text, what .. ": no selection").sboxes[1]
            local grey, n = 0, 0
            for x = b.x + 1, b.x + b.w - 2, 3 do
                for y = b.y + 2, b.y + b.h - 3, 3 do
                    local v = Screen.bb:getPixel(x, y):getColor8().a
                    n = n + 1
                    if v > 180 and v < 230 then grey = grey + 1 end
                end
            end
            h.assert(grey > n / 3, ("%s: the selection is not drawn (%d of %d)"):format(what, grey, n))
        end

        -- The cutter, by itself.
        do
            local sentence = "Нэг өгүүлбэр энд байна. "
            local long = sentence:rep(60)
            local before, after = passage.before(long), passage.after(long)
            h.assert(textutil.length(before) <= 600 and before:find("^Нэг"), "before: " .. before:sub(1, 40))
            h.assert(textutil.length(after) <= 600 and after:find("байна%.$"), "after does not end a sentence")
            local cjk = ("這是一個很長的句子。"):rep(100)
            h.assert(textutil.length(passage.before(cjk)) <= 600 and passage.before(cjk):find("^這"), "CJK before")
            h.assert(passage.after(cjk):find("。$") and textutil.length(passage.after(cjk)) <= 600, "CJK after")
            local words = ("word "):rep(300)
            h.assert(passage.after(words):find("word$") and passage.before(words):find("^word"), "a word was cut")
            h.assert(passage.before("tail of it. Then this.", true) == "Then this.", "not from a sentence")
            h.assert(passage.after(nil) == "" and passage.before("") == "", "nothing")
            -- A document that gives no text, or fails, gives two "".
            local function none() end
            for what, getter in pairs({ empty = none, failing = function() error("no text") end }) do
                local document = { configurable = {}, getPageFromXPointer = function() return 1 end,
                    getPageXPointer = none, getTextFromXPointers = none, compareXPointers = none,
                    getTextFromPositions = getter, getPageTextBoxes = getter }
                for _, rolling in ipairs({ true, false }) do
                    local one, two = passage.around({ rolling = rolling, document = document },
                        { pos0 = { page = 2 }, pos1 = { page = 2 }, pboxes = {} })
                    h.assert(one == "" and two == "", what .. " document: " .. one .. two)
                end
            end
        end

        if wanted("place") then
            turn(sample - 1)
            for _, spot in ipairs({ { "top", 2, "bottom" }, { "middle", math.floor(#lines() / 2), nil },
                                    { "bottom", -4, "top" } }) do
                select_line(spot[2])
                shot(spot[1] .. "-pill")
                h.assert(h.find("select_explain") and h.find("select_note") and not h.find("select_define"), "pill keys")
                local refreshes = h.watchRefreshes()
                tap("select_explain")
                at("reader_ai")
                -- The pill going and the sheet coming, apart on the screen.
                h.assert(#refreshes <= 2, "the small sheet took " .. #refreshes .. " refreshes")
                h.assert(standby() == 1, "not held awake")
                if spot[3] then h.assert(router.current().dock == spot[3], "docked " .. router.current().dock) end
                clear_of_selection(spot[1] .. " waiting")
                marked(spot[1] .. " waiting")
                placed(spot[1] .. " waiting", false)
                shot(spot[1] .. "-asking")
                for i = #refreshes, 1, -1 do refreshes[i] = nil end
                ok(spot[1] == "middle" and "A short answer." or LONG)
                h.assert(#refreshes == 1, "the answer took " .. #refreshes .. " refreshes")
                h.assert(standby() == 0, "still held")
                placed(spot[1])
                marked(spot[1])
                shot(spot[1] .. "-explain")
                away()
            end

            -- What would be sent: the words, before them, and after them only what is on this screen.
            select_line(math.floor(#lines() / 2))
            tap("select_explain")
            local o = job()
            h.assert(o.kind == "explain" and o.text ~= "" and o.title ~= "" and o.author ~= "", "request")
            h.assert(textutil.length(o.before) > 300 and textutil.length(o.before) <= 600, "before: " .. #o.before)
            h.assert(textutil.length(o.after) <= 600 and o.after ~= "", "after: " .. #o.after)
            local shown = reader.document:getTextFromPositions({ x = 0, y = 0 }, { x = W, y = H }, true).text
            local function flat(s) return (s:gsub("\194\173", ""):gsub("%s+", " ")) end
            h.assert(flat(shown):find(flat(o.after), 1, true), "after is not on the screen: " .. o.after:sub(-60))
            away()

            -- At the foot of the page nothing of the next one goes along.
            select_line(-2)
            tap("select_explain")
            o = job()
            h.assert(textutil.length(o.after) < 200, "after at the foot: " .. #o.after)
            away()

            -- Over several pages: not a byte past this one, also where a word is divided over the break.
            local tried = 0
            for page = sample - 1, sample + 6 do
                turn(page)
                -- A chapter's last page may hold too little to choose from.
                if #lines() < 3 then goto continue end
                select_line(-2)
                local selected = reader.highlight.selected_text
                tap("select_explain")
                local after = job().after
                local upto = reader.document:getTextFromXPointers(selected.pos1,
                    reader.document:getPageXPointer(page + 1))
                h.assert(flat(upto):gsub("^ ", ""):sub(1, #flat(after)) == flat(after),
                    "page " .. page .. " sends past itself: " .. after:sub(-60))
                away()
                tried = tried + 1
                ::continue::
            end
            h.assert(tried >= 4, "too few pages tried: " .. tried)
            turn(sample - 1)

            -- A selection dragged over the page's end.
            local l = lines()
            local last = l[#l - 1]
            gesture("hold", W * 0.3, (last.top + last.bottom) / 2)
            gesture("hold_pan", W * 0.5, last.bottom - 5)
            gesture("hold_pan", W - 40, H - 30)
            h.wait(0.8) -- a finger that stays there goes on
            gesture("hold_pan", W * 0.5, H * 0.8)
            gesture("hold_release", W * 0.5, H * 0.8)
            h.idle(40)
            at("selection_bar", "no pill after a page end")
            shot("across-pill")
            tap("select_explain")
            o = job()
            shown = reader.document:getTextFromPositions({ x = 0, y = 0 }, { x = W, y = H }, true).text
            h.assert(o.after == "" or flat(shown):find(flat(o.after), 1, true), "after passes the screen")
            shot("across-asking")
            ok(LONG)
            shot("across-explain")
            away()
            h.assert(reader:getCurrentPage() == home_page, "not back on the page")

            -- One word held: the same pill, its own heading, no dictionary.
            turn(sample)
            h.hold(centre("hidden")); h.idle()
            at("selection_bar", "a held word")
            h.assert(h.find("select_explain") and h.find("select_translate") and h.find("select_ask")
                and h.find("select_highlight") and h.find("select_note"), "five keys")
            shot("word-pill")
            -- The AI switched off: only what works without it, for a word and for a passage.
            router.closeSheets(); h.idle()
            ai.off = true
            for _, pick in ipairs({ function() h.hold(centre("hidden")); h.idle() end, function() select_line(-6) end }) do
                pick()
                at("selection_bar", "the bar with the AI off")
                h.assert(h.find("select_highlight") and h.find("select_note") and not (h.find("select_explain")
                    or h.find("select_translate") or h.find("select_ask")), "the keys with the AI off")
                shot("off-pill")
                router.closeSheets(); h.idle()
            end
            ai.off = nil
            h.hold(centre("hidden")); h.idle()
            tap("select_explain")
            h.assert(job().text == "hidden", "text: " .. job().text)
            ok(WORD)
            placed("word explained")
            marked("word explained")
            shot("word-explain")
            away()
            h.hold(centre("hidden")); h.idle()
            tap("select_translate")
            h.assert(job().kind == "translate", "kind")
            ok("арлын, арал мэт\nЭнэ өгүүлбэрт: далайгаар хүрээлэгдсэн арал шиг тусгаар.")
            shot("word-translate")
            away()

            -- A finger that stays means the same.
            local x, y = centre("hidden")
            gesture("hold", x, y)
            h.wait(3)
            gesture("hold_release", x, y)
            h.idle()
            at("selection_bar", "a long hold")
            away()

            -- A PDF: one word held, what is sent, the note on it.
            open_book("fieldnotes")
            local text_line = reader.document:getTextBoxes(1)[3]
            local word = text_line[2]
            local r = reader.view:pageToScreenTransform(1,
                Geom:new{ x = word.x0, y = word.y0, w = word.x1 - word.x0, h = word.y1 - word.y0 })
            h.hold(math.floor(r.x + r.w / 2), math.floor(r.y + r.h / 2)); h.idle()
            at("selection_bar", "a PDF word")
            shot("pdf-word-pill")
            tap("select_explain")
            o = job()
            h.assert(o.text == word.word:gsub("%p+$", "") or o.text == word.word, "PDF text: " .. o.text)
            h.assert(o.before:find("Field Notes", 1, true), "PDF before: " .. o.before)
            h.assert(o.after ~= "" and not o.after:find("page 2", 1, true), "PDF after: " .. o.after)
            shot("pdf-asking")
            ok(WORD)
            shot("pdf-explain")
            tap("ai_save")
            h.assert(screen() == nil and #reader.annotation.annotations == 1, "PDF note not saved: " .. h.stack())
            h.assert(reader.annotation.annotations[1].note == WORD, "PDF note")
            shot("pdf-noted")
            h.tap(math.floor(r.x + r.w / 2), math.floor(r.y + r.h / 2)); h.idle()
            at("reader_note_view", "no note on the PDF highlight")
            tap("note_remove"); tap("remove_yes")
            h.assert(#reader.annotation.annotations == 0, "not removed")
            open_book("dune")
            reader:handleEvent(Event:new("GotoXPointer", found[1].start)); h.idle()
        end

        if wanted("talk") then
            -- Translate, and its language.
            select_line(-6)
            tap("select_translate")
            ok(MN)
            placed("translate")
            shot("translate")
            local asked = #ai.asked
            tap("ai_language")
            at("ai_language")
            shot("language")
            tap("language_1") -- the same: back, nothing asked
            at("reader_ai")
            h.assert(#ai.asked == asked and reader.highlight.selected_text, "asked again for no change")
            tap("ai_language")
            tap("language_2")
            at("reader_ai")
            h.assert(#ai.asked == asked + 1 and job().kind == "translate" and #job().history == 0, "not translated again")
            ok("The same in English.")
            shot("translate-again")
            store.into = "Монгол"
            away()

            -- Ask: the question over the keyboard, which leaves the first lines of the page, then the answer, then more.
            select_line(5)
            tap("select_ask")
            at("reader_ask")
            h.assert(router.current().field:keyboardVisible(), "no keyboard")
            marked("ask")
            shot("ask-empty")
            h.type("\n"); h.idle()
            at("reader_ask", "an empty question was asked")
            h.type("Is a sietch a real place?")
            shot("ask-typed")
            h.assert(router.current().areas[1].dimen.h <= 0.8 * H, "the question's sheet is too tall")
            asked = #ai.asked
            local input = router.current().field.input
            input:addChars("\n"); input:addChars("\n") -- a double tap on Ask: one question
            h.wait(1); h.idle()
            at("reader_ai")
            h.assert(#ai.asked == asked + 1 and job().question == "Is a sietch a real place?", "asked "
                .. #ai.asked - asked .. " times")
            shot("ask-asking")
            ok("Only in the story. The sietch is a settlement that Frank Herbert made up for the Fremen. Here it is a "
                .. "picture for the calm part of a person, not a place the traveler plans to visit.")
            placed("answer")
            shot("answer")
            tap("ai_ask")
            at("reader_ask")
            tap("note_cancel")
            at("reader_ai", "Cancel did not go back to the answer")
            h.assert(#ai.asked == asked + 1, "asked again")
            tap("ai_ask")
            h.type("And what is the sand round it?")
            h.type("\n"); h.idle()
            o = job()
            h.assert(#o.history == 1 and o.history[1].question == "Is a sietch a real place?", "history 1")
            tap("ai_cancel")
            at("reader_ai", "Cancel after Ask more")
            h.assert(o.job.cancelled, "not cancelled")
            tap("ai_ask")
            h.type("Why a sietch? A question long enough not to fit on the one line that the heading of the sheet has.")
            h.type("\n"); h.idle()
            ok("Because it is small.")
            shot("answer-long-question")
            tap("ai_save")
            h.assert(screen() == nil and not reader.highlight.selected_text, "not closed by Save: " .. h.stack())
            local notes = reader.annotation.annotations
            h.assert(#notes == 1 and notes[1].note:match("^Why a sietch.-\n\nBecause it is small%.$"), "the note")
            shot("noted")
            reader.highlight:deleteHighlight(1); h.idle()

            -- Saved twice: one highlight. Two taps on the key, then the same words again.
            select_line(-6)
            tap("select_explain")
            ok("Once.")
            local save = h.find("ai_save").dimen
            local sx, sy = save.x + save.w / 2, save.y + save.h / 2
            gesture("tap", sx, sy); gesture("tap", sx, sy)
            h.idle()
            h.assert(#notes == 1, "saved " .. #notes)
            router.closeSheets()
            turn(home_page) -- the second tap may have been on the page, and turned it
            select_line(-6)
            at("selection_bar", "no pill over the saved words")
            tap("select_explain")
            ok("Once.")
            tap("ai_save")
            h.assert(#notes == 1, "saved again: " .. #notes)
            reader.highlight:deleteHighlight(1); h.idle()
            router.closeSheets()

            -- A long answer in pieces: the sheet opens once, at a full page, and only the pager grows.
            select_line(-6)
            tap("select_explain")
            local refreshes = h.watchRefreshes()
            say(LONG:sub(1, 120))
            h.assert(h.find("ai_cancel") and #refreshes == 0, "something was drawn for a short start")
            local function upto(n) return PAGES:sub(1, n) end
            say(upto(700))
            h.assert(h.find("page_next") and #refreshes == 1, "not opened once: " .. #refreshes)
            h.assert(h.find("ai_save") and h.find("ai_close"), "no keys")
            tap("ai_save")
            h.assert(screen() == "reader_ai" and #notes == 0, "saved half an answer")
            placed("streaming")
            shot("long-arriving")
            local first_height = router.current().dimen.h
            for i = #refreshes, 1, -1 do refreshes[i] = nil end
            say(upto(1400))
            for _, r in ipairs(refreshes) do
                h.assert(r.region and r.region.h <= units.u(52), "more than the pager refreshed: " .. r.region.h)
            end
            tap("page_next")
            shot("long-page-2")
            ok(PAGES, true)
            h.assert(router.current().dimen.h == first_height, "the sheet was resized")
            placed("long")
            shot("long-done")
            local tall = router.current()
            h.assert(tall.dimen.h <= 0.8 * H and tall.dimen.h > 0.7 * H and tall.per_page >= 12,
                ("the tallest sheet: %d of %d, %d lines"):format(tall.dimen.h, H, tall.per_page))
            while h.find("page_next") and not h.find("page_next").disabled do
                local before = router.current().page
                tap("page_next")
                if router.current().page == before then break end
            end
            h.assert(router.current().text:sub(-3) == "\226\128\166", "no ellipsis on a cut answer")
            shot("long-last-cut")
            tap("page_prev")
            tap("ai_close")
            h.assert(screen() == nil and not reader.highlight.selected_text, "Close")

            -- A whole answer shorter than what had arrived keeps the size the sheet opened at.
            select_line(-6)
            tap("select_explain")
            say(PAGES)
            local height = router.current().dimen.h
            ok("Short after all.")
            h.assert(router.current().dimen.h == height, "shrunk")
            shot("kept-size")
            away()

            -- Marks alone: shown as they are, or no answer; never an error.
            select_line(-6)
            tap("select_translate")
            ok("###")
            at("reader_ai")
            h.assert(router.current().pages[1][1].text == "###", "### not shown")
            away()
            select_line(-6)
            tap("select_explain")
            ok("#1 in the list.")
            h.assert(router.current().pages[1][1].text == "#1 in the list.", "the # went")
            away()
            select_line(-6)
            tap("select_explain")
            ok("**")
            at("reader_ai")
            h.assert(h.find("ai_again"), "nothing to draw is not said")
            away()
            select_line(-6)
            tap("select_explain")
            ok("  \n ", true)
            h.assert(h.find("ai_again") and not h.find("ai_save"), "a cut answer of spaces is shown")
            away()

            -- Cut off in mid-answer: what was read stays, at its size and page. A refusal takes it back.
            for _, reason in ipairs({ "no_answer", "no_wifi" }) do
                select_line(-6)
                tap("select_translate")
                say(PAGES:sub(1, 900))
                h.assert(h.find("ai_language").disabled, "the language key is live while arriving")
                shot("arriving-" .. reason)
                local height = router.current().dimen.h
                tap("page_next")
                answer({ ok = false, reason = reason })
                h.assert(h.find("ai_save") and not h.find("ai_save").disabled, reason .. ": the answer went")
                h.assert(not h.find("ai_language").disabled, "the language key stays greyed")
                h.assert(router.current().dimen.h == height and router.current().page == 2, reason .. ": moved")
                h.assert(router.current().text:sub(-3) == "\226\128\166", "no ellipsis")
                placed("broken off")
                shot("broken-off-" .. reason)
                away()
            end
            select_line(-6)
            tap("select_explain")
            say(PAGES:sub(1, 900))
            answer({ ok = false, reason = "refused" })
            h.assert(not h.find("ai_save") and h.find("ai_close"), "a refused answer is kept")
            away()

            -- Mongolian in pieces too.
            select_line(3)
            tap("select_translate")
            say((MN .. "\n"):rep(2))
            say((MN .. "\n"):rep(4))
            ok((MN .. "\n"):rep(4))
            placed("Mongolian, long")
            shot("mongolian-long")
            away()
            select_line(-6)
            tap("select_explain")
            ok(("這是一個很長的句子。"):rep(30))
            h.assert(router.current().dimen.h <= 0.8 * H, "too tall without a pager")
            shot("cjk")
            away()
        end

        if wanted("fail") then
            local function failing(reason, name)
                select_line(-6)
                tap("select_explain")
                answer({ ok = false, reason = reason })
                at("reader_ai")
                h.assert(standby() == 0, reason .. ": still held")
                placed(reason)
                shot(name or reason)
            end
            for _, reason in ipairs({ "no_credit", "refused", "insecure", "no_answer" }) do
                failing(reason)
                away()
            end
            failing("busy")
            local asked = #ai.asked
            tap("ai_again")
            h.assert(#ai.asked == asked + 1 and h.find("ai_cancel"), "not asked again")
            ok("Now it works.")
            away()

            -- A question that fails is headed by the action, not by the question.
            select_line(-6)
            tap("select_ask")
            h.type("Is a sietch a real place?")
            h.type("\n"); h.idle()
            at("reader_ai", "the question was not asked")
            net.on = false
            answer({ ok = false, reason = "no_wifi" })
            h.assert(h.find("ai_wifi_on"), "no message for a question")
            placed("a question, no Wi-Fi")
            shot("ask-no-wifi")
            net.on = true
            away()

            failing("bad_key")
            asked = #ai.asked
            tap("ai_change_key")
            at("ai_key")
            router.back(); h.idle()
            at("reader_ai")
            h.assert(#ai.asked == asked + 1, "not asked after the key")
            away()

            -- No key: nothing is asked; with one added, coming back asks.
            ai.has_key = false
            select_line(-6)
            asked = #ai.asked
            tap("select_explain")
            h.assert(#ai.asked == asked and h.find("ai_add_key"), "no key: asked")
            placed("no_key")
            shot("no-key")
            tap("ai_add_key")
            at("ai_key")
            router.back(); h.idle()
            at("reader_ai", "back without a key")
            h.assert(#ai.asked == asked, "asked without a key")
            tap("ai_add_key")
            ai.has_key = true
            router.back(); h.idle()
            h.assert(#ai.asked == asked + 1, "not asked with the new key")
            away()

            -- Sleep on the way to the key lets the selection go.
            ai.has_key = false
            select_line(-6)
            tap("select_explain")
            tap("ai_add_key")
            h.suspend(); h.resume(); h.idle()
            router.back(); h.idle()
            h.assert(screen() == nil and not reader.highlight.selected_text, "kept over sleep: " .. h.stack())
            ai.has_key = true

            -- Wi-Fi off, then on by the key; asks by itself once connected.
            net.on, net.up = false, false
            failing("no_wifi")
            h.assert(h.find("ai_wifi_on"), "no Turn on")
            asked = #ai.asked
            tap("ai_wifi_on")
            h.assert(net.powered == 1 and net.on and h.find("ai_cancel") and standby() == 1, "not turning on")
            h.wait(2)
            h.assert(#ai.asked == asked, "asked before connected")
            net.up = true
            h.wait(2); h.idle()
            h.assert(#ai.asked == asked + 1, "not asked once connected")
            ok("Connected now.")
            away()

            -- On, not connected: the Wi-Fi screen.
            net.up = false
            failing("no_wifi", "not-connected")
            h.assert(h.find("ai_wifi"), "no Wi-Fi key")
            asked = #ai.asked
            tap("ai_wifi")
            at("wifi")
            net.up = true
            router.back(); h.idle()
            h.assert(#ai.asked == asked + 1, "not asked after Wi-Fi")
            ok("Good.")
            away()

            -- Never connected: the wait ends.
            net.on, net.up = false, false
            failing("no_wifi")
            tap("ai_wifi_on")
            h.wait(32); h.idle()
            h.assert(h.find("ai_wifi"), "no end to the wait: " .. h.stack())
            h.assert(standby() == 0, "held after the wait: " .. standby())
            away()
            net.on, net.up = true, true

            -- Cancel: the key on the small sheet goes back to the pill; anything else lets go. No late answer.
            select_line(-6)
            tap("select_explain")
            local o = job()
            tap("ai_cancel")
            at("selection_bar", "Cancel")
            h.assert(o.job.cancelled and standby() == 0 and reader.highlight.selected_text, "Cancel")
            marked("pill again")
            o.on_done({ ok = true, text = "late" }); o.on_text("late"); h.idle()
            at("selection_bar", "a late answer")
            tap("select_ask")
            tap("note_cancel")
            at("selection_bar", "Cancel on Ask")
            router.closeSheets(); h.idle()

            local function cancelled(what, how)
                select_line(-6)
                tap("select_explain")
                local one = job()
                if what:find("^streaming") then say(PAGES) end
                how()
                h.idle(40)
                h.assert(one.job.cancelled, what .. ": job runs on")
                h.assert(standby() == 0, what .. ": standby held")
                one.on_text(PAGES); one.on_done({ ok = true, text = "late" }); h.idle()
                h.assert(screen() ~= "reader_ai", what .. ": " .. h.stack())
            end
            local function let_go(what)
                h.assert(screen() == nil and not reader.highlight.selected_text, what .. ": " .. h.stack())
            end
            local function outside()
                local area = router.current().areas[1].dimen
                h.tap(W / 2, area.y > 0 and H * 0.1 or H * 0.97)
            end
            cancelled("tap", outside); let_go("tap outside")
            cancelled("streaming-tap", outside); let_go("tap outside while arriving")
            cancelled("turned", function() router.current():onSetDimensions() end); let_go("turned")
            cancelled("sleep", function() h.suspend(); h.resume() end); let_go("sleep")
            select_line(-6)
            tap("select_ask")
            h.suspend(); h.resume(); h.idle(); let_go("sleep on Ask")
            select_line(-6)
            tap("select_ask")
            gesture("tap", W / 2, H * 0.1); gesture("tap", W / 2, H * 0.1); h.idle(); let_go("tap outside Ask")
            cancelled("closed", function() reader:onHome() end)
            h.assert(not h.reader() and screen() ~= "reader_ai", "the book did not close: " .. h.stack())
        end
        -- A book turned to landscape: fewer lines to a page, and the sheets still fit.
        if wanted("wide") then
            if not h.reader() then open_book("dune") end
            reader:handleEvent(Event:new("GotoXPointer", found[1].start)); h.idle()
            reader:handleEvent(Event:new("SetRotationMode", 1)); h.idle(40)
            local wide, high = Screen:getWidth(), Screen:getHeight()
            h.assert(wide > high, "not turned")
            local function pick()
                reader = h.reader() -- the engine may have opened the book anew after the turn
                local l = lines()
                local middle = l[math.ceil(#l / 2)]
                h.hold(wide * 0.4, math.floor((middle.top + middle.bottom) / 2)); h.idle()
                at("selection_bar", "no pill in landscape")
            end
            local function fits(what, id)
                local key = h.find(id)
                h.assert(key and key.dimen.y >= 0 and key.dimen.y + key.dimen.h <= high, what .. ": off the screen")
                shot(what)
            end
            pick(); tap("select_explain"); fits("wide-asking", "ai_cancel")
            ok(PAGES); fits("wide-answer", "ai_close"); fits("wide-pager", "page_next")
            h.assert(router.current().dimen.h <= 0.8 * high, "the turned sheet is " .. router.current().dimen.h
                .. " of " .. high)
            router.closeSheets(); h.idle()
            pick(); tap("select_translate"); answer({ ok = false, reason = "bad_key" }); fits("wide-message", "ai_close")
            router.closeSheets(); h.idle()
            -- The language is not to be chosen from a turned page: the way there would lose the translation.
            pick(); tap("select_translate"); ok(MN); fits("wide-translate", "ai_close")
            h.assert(not h.find("ai_language"), "a language key in landscape")
            router.closeSheets(); h.idle()
            pick(); tap("select_ask"); fits("wide-ask", "note_cancel")
            router.closeSheets(); h.idle()
            -- A key added from here: nothing will be asked again, so Wi-Fi is not to stay on for it.
            ai.has_key = false
            pick(); tap("select_explain"); tap("ai_add_key")
            at("ai_key")
            h.assert(visited.params.stay_online == nil, "stay_online from a turned page")
            router.back(); h.idle()
            ai.has_key = true
            -- The engine may have opened the book anew after the turn.
            h.reader():handleEvent(Event:new("SetRotationMode", 0)); h.idle(40)
        end

        -- What an answer looked up. The samples are those of the drawings.
        local STILGAR = "Stilgar leads the Fremen of Sietch Tabr. He is careful with strangers and exact about water, and "
            .. "his people follow him because he is fair. He takes Paul and Jessica in after they cross the desert."
        local DUNES = "Wind lifts grains of sand up the gentle side of a dune and drops them over the steep one. Grain by "
            .. "grain the whole dune walks downwind. Small ones can move tens of meters in a year; large ones are much "
            .. "slower."
        local function place(chapter, label, before, match, after)
            return { start = "x" .. label, ["end"] = "y" .. label, page = tonumber(label), label = label,
                     chapter = chapter, before = before, match = match, after = after }
        end
        local PLACES = {
            place("Chapter 4, The Long Shadow", "28", "", "Stilgar", " counted the water twice, wrote nothing down, "
                .. "and told them how far they would walk that night."),
            place("Chapter 10, Two Strangers", "53", "They waited on the rock until Stilgar ", "lifted his hand",
                ", and only then did anybody speak\226\128\166"),
            place("Chapter 12, Counted Water", "59", "It was said of ", "Stilgar", " that he had never raised his "
                .. "voice under a roof, and that nobody had needed him to."),
        }
        local function source(title, path, host)
            host = host or "en.wikipedia.org"
            return { title = title, host = host, url = "https://" .. host .. path }
        end
        local SOURCES = {
            source("Dune", "/wiki/Dune"), source("Barchan", "/wiki/Barchan"),
            source("Saltation (geology)", "/wiki/Saltation_(geology)"),
        }
        local function many(n, list)
            local out = {}
            for i = 1, n do out[i] = list[(i - 1) % #list + 1] end
            return out
        end
        local function found(text, used, places, sources)
            answer({ ok = true, text = text, cut = false, used = used or { book = false, web = false },
                     places = places or {}, sources = sources or {} })
        end
        local function question(words)
            select_line(-6)
            tap("select_ask")
            h.type(words)
            h.type("\n"); h.idle()
            at("reader_ai", "the question was not asked")
        end
        local function key_label()
            local k = h.find("ai_used")
            return k and k.kandle_label
        end
        local SEARCHED, PAST = "Claude. Searched the web.", "Claude. Uses nothing past this page."
        --- The sheet that is up: docked away from the words it is about, its ground, its keys, the words still
        --- marked where it leaves them to be seen (a tall sheet may cover them, as drawn in AiPlaces).
        local function sheet_ok(what, id)
            placed(what, id)
            local sheet = router.current()
            local area, boxes = sheet.areas[1].dimen, reader.highlight.selected_text.sboxes
            local middle = (boxes[1].y + boxes[#boxes].y + boxes[#boxes].h) / 2
            h.assert(sheet.dock == (middle < Screen:getHeight() / 2 and "bottom" or "top"), what .. ": docked "
                .. sheet.dock)
            if boxes[1].y >= area.y + area.h or boxes[1].y + boxes[1].h <= area.y then marked(what) end
            h.assert(router.current().dimen.h <= 0.8 * Screen:getHeight() + 1, what .. ": "
                .. router.current().dimen.h .. " of " .. Screen:getHeight())
        end
        local function on_book()
            -- Opened anew: after a turn KOReader holds standby itself while it lays the book out again.
            open_book("dune")
            reader:handleEvent(Event:new("GotoXPointer", found_passage)); h.idle()
            home_page = reader:getCurrentPage()
        end

        if wanted("lookup") then
            on_book()
            question("Who is Stilgar?")
            local o = job()
            h.assert(type(o.search) == "function" and type(o.on_status) == "function", "no search, or no on_status")
            shot("lookup-asking")
            local refreshes = h.watchRefreshes()
            o.on_status("book", false); h.idle()
            h.assert(h.find("Searching the pages you have read") and h.find("ai_cancel"), "no word of the book")
            -- The question gives way to "Ask" over the line: the whole small sheet, once.
            local first = refreshes[1] and refreshes[1].region
            h.assert(#refreshes == 1 and first.y <= router.current().dimen.y
                and first.h >= router.current().dimen.h, "the heading is not refreshed with the line")
            shot("searching-book")
            o.on_status("web", false); h.idle()
            h.assert(h.find("Searching the web"), "no word of the web")
            h.assert(#refreshes == 2 and refreshes[2].region.h <= units.u(30), "more than the line refreshed")
            placed("searching the web", false)
            shot("searching-web")
            found(STILGAR, { book = true, web = false }, PLACES)
            h.assert(key_label() == "3 pages" and h.find(PAST), "foot of the book: " .. tostring(key_label()))
            h.assert(math.abs(h.find("ai_used").dimen.h - units.u(48)) <= 1, "the key is not 48 high")
            sheet_ok("from the book")
            shot("from-book")

            tap("ai_used")
            at("reader_ai_places")
            h.assert(h.find("ai_place_3") and h.find("ai_back") and h.find("ai_close"), "rows or keys")
            sheet_ok("places")
            shot("places")
            tap("ai_back")
            at("reader_ai", "back from the places")
            h.assert(key_label() == "3 pages" and #ai.asked >= 1, "not the answer as it was")
            h.assert(job() == o, "asked again")
            sheet_ok("back from places")
            shot("from-book-again")
            tap("ai_used")
            tap("ai_place_2")
            h.assert(screen() == nil and not reader.highlight.selected_text, "not closed by a row: " .. h.stack())
            h.assert(#search.gone == 1 and search.gone[1] == PLACES[2], "did not go to the place")

            -- Every foot: what was used, and cited.
            local function foot(name, used, places, sources, words, label)
                question("Do dunes really move?")
                found(DUNES, used, places, sources)
                h.assert(h.find(words), name .. ": not " .. words)
                h.assert(key_label() == label, name .. ": " .. tostring(key_label()))
                sheet_ok(name)
                shot("foot-" .. name)
                away()
            end
            foot("web", { web = true }, {}, SOURCES, SEARCHED, "3 sources")
            foot("one-source", { web = true }, {}, { SOURCES[1] }, SEARCHED, "1 source")
            foot("both", { web = true, book = true }, { PLACES[1], PLACES[2] }, SOURCES, SEARCHED, "5 sources")
            foot("one-page", { book = true }, { PLACES[1] }, {}, PAST, "1 page")
            foot("web-uncited", { web = true }, {}, {}, SEARCHED, nil)
            foot("web-uncited-book-cited", { web = true, book = true }, { PLACES[1] }, {}, SEARCHED, "1 page")
            foot("book-uncited", { book = true }, {}, {}, PAST, nil)
            foot("nothing", {}, {}, {}, PAST, nil)

            -- A search while an answer arrives that stays: the words under it change at once.
            question("Do dunes really move?")
            o = job()
            say(PAGES:sub(1, 900))
            h.assert(h.find(PAST), "arriving, nothing searched")
            refreshes = h.watchRefreshes()
            o.on_status("web", false); h.idle()
            local under = router.current().foot_area
            h.assert(h.find(SEARCHED) and not h.find(PAST) and #refreshes == 1 and refreshes[1].region.y <= under.y
                and refreshes[1].region.y + refreshes[1].region.h >= under.y + under.h, "the old words under the answer stay")
            away()

            -- A search after text was told: taken back, and back to the small sheet.
            question("Do dunes really move?")
            o = job()
            say(PAGES:sub(1, 900))
            h.assert(h.find("page_next") and not h.find("ai_used"), "not arriving")
            o.on_status("web", true); h.idle()
            h.assert(h.find("ai_cancel") and h.find("Searching the web") and not h.find("ai_save")
                and not h.find("page_next"), "not taken back")
            placed("taken back", false)
            shot("taken-back")
            say(PAGES:sub(1, 900))
            h.assert(h.find(SEARCHED) and not h.find("ai_used"), "while arriving after the web")
            shot("arriving-after-web")
            answer({ ok = false, reason = "no_answer" })
            h.assert(h.find(SEARCHED) and not h.find("ai_used") and h.find("ai_save"), "broken off after the web")
            sheet_ok("broken off after the web")
            away()

            -- The widest foot in pages: more than nine of them, and twelve sources.
            question("Do dunes really move?")
            o = job()
            say(PAGES:rep(8))
            h.assert(not h.find("ai_used"), "a key while arriving")
            found(PAGES:rep(8), { web = true }, {}, many(12, SOURCES))
            local function apart(what)
                local k, previous, next_ = h.find("ai_used").dimen, h.find("page_prev").dimen, h.find("page_next").dimen
                h.assert(k.x + k.w < previous.x, what .. ": the key runs into the pager")
                h.assert(next_.x + next_.w <= W and k.x >= 0, what .. ": off the sheet")
                h.assert(not h.find(SEARCHED), what .. ": words beside the key")
            end
            apart("twelve sources")
            h.assert(#router.current().pages > 9 and key_label() == "12 sources", "pages or label")
            sheet_ok("twelve sources")
            shot("paged-12-sources")
            tap("page_next")
            h.assert(router.current().page == 2, "no page 2")
            apart("page 2")
            shot("paged-12-sources-2")
            tap("ai_used"); tap("ai_source_1")
            at("reader_ai_source")
            tap("ai_back")
            at("reader_ai_sources")
            tap("ai_back")
            at("reader_ai", "back twice")
            h.assert(router.current().page == 2 and key_label() == "12 sources", "not page 2 any more")
            h.assert(job() == o and standby() == 0, "asked again, or held")
            -- Ask more and back: the same, key and page.
            tap("ai_ask")
            at("reader_ask")
            tap("note_cancel")
            at("reader_ai")
            h.assert(router.current().page == 2 and key_label() == "12 sources", "lost by Ask more")
            away()

            -- A sheet that opened in pages keeps them, also when looked at again.
            question("Who is Stilgar?")
            say(PAGES)
            local height = router.current().dimen.h
            found("Short after all.", { book = true }, PLACES)
            h.assert(router.current().dimen.h == height, "shrunk")
            shot("paged-pages-key")
            tap("ai_used"); tap("ai_back")
            h.assert(router.current().dimen.h == height and key_label() == "3 pages", "not as it was")
            away()

            -- The note keeps the sources of the web, not the places of the book.
            local notes = reader.annotation.annotations
            question("Do dunes really move?")
            found(DUNES, { web = true, book = true }, PLACES, { SOURCES[1], SOURCES[2] })
            tap("ai_save")
            h.assert(#notes == 1 and notes[1].note == "Do dunes really move?\n\n" .. DUNES
                .. "\n\nSources: Dune (en.wikipedia.org), Barchan (en.wikipedia.org)", "note: " .. notes[1].note)
            reader.highlight:deleteHighlight(1); h.idle()
            question("Who is Stilgar?")
            found(STILGAR, { book = true }, PLACES)
            tap("ai_save")
            h.assert(#notes == 1 and notes[1].note == "Who is Stilgar?\n\n" .. STILGAR, "note: " .. notes[1].note)
            reader.highlight:deleteHighlight(1); h.idle()
            router.closeSheets()
        end

        if wanted("sources") then
            on_book()
            question("Do dunes really move?")
            found(DUNES, { web = true }, {}, SOURCES)
            sheet_ok("from the web")
            shot("from-web")
            tap("ai_used")
            at("reader_ai_sources")
            h.assert(h.find("ai_source_3") and not h.find("page_next"), "rows")
            sheet_ok("sources")
            shot("sources")
            tap("ai_source_1")
            at("reader_ai_source")
            h.assert(router.current().code and router.current().side == 203, "no code of 203")
            h.assert(h.find("en.wikipedia.org/wiki/Dune"), "the address without its scheme")
            sheet_ok("source")
            shot("source")
            tap("ai_back")
            at("reader_ai_sources")
            tap("ai_back")
            at("reader_ai")
            h.assert(key_label() == "3 sources" and standby() == 0, "not as it was")
            away()

            -- Addresses: long but still a code, and too long for one.
            local cyrillic = "https://mn.wikipedia.org/wiki/" .. ("%D0%BC%D0%BE%D0%BD%D0%B3%D0%BE%D0%BB_"):rep(8)
            local endless = "https://example.org/a/very/long/way/" .. ("and-further-still/"):rep(60) .. "end"
            for _, case_ in ipairs({ { "source-encoded", cyrillic, true }, { "source-too-long", endless, false } }) do
                question("Do dunes really move?")
                found(DUNES, { web = true }, {}, { { title = "A page whose title is far too long to stand on the one "
                    .. "line of a heading", host = "example.org", url = case_[2] } })
                tap("ai_used"); tap("ai_source_1")
                at("reader_ai_source")
                h.assert((router.current().code ~= nil) == case_[3], case_[1] .. ": the code")
                sheet_ok(case_[1])
                shot(case_[1])
                away()
            end

            -- Places first, then sources, over several pages; the page is kept over a source.
            question("Do dunes really move?")
            found(DUNES, { web = true, book = true }, PLACES, many(9, SOURCES))
            h.assert(key_label() == "12 sources", tostring(key_label()))
            tap("ai_used")
            h.assert(h.find("ai_place_1") and h.find("page_next"), "no places first, or no pager")
            sheet_ok("sources in pages")
            shot("sources-mixed-1")
            local tall = router.current().dimen.h
            tap("page_next")
            h.assert(router.current().dimen.h == tall and router.current().page == 2, "resized, or not turned")
            shot("sources-mixed-2")
            local first
            for i = 1, 9 do if h.find("ai_source_" .. i) then first = i; break end end
            tap("ai_source_" .. first)
            tap("ai_back")
            h.assert(router.current().page == 2, "the list's page was lost")
            tap("page_prev")
            tap("ai_place_1")
            h.assert(screen() == nil and not reader.highlight.selected_text and search.gone[#search.gone] == PLACES[1],
                "a place from the sources")

            -- Each of the three, closed every way: the selection goes, nothing comes back.
            local opened = {
                reader_ai_places = function() found(STILGAR, { book = true }, PLACES); tap("ai_used") end,
                reader_ai_sources = function() found(DUNES, { web = true }, {}, SOURCES); tap("ai_used") end,
                reader_ai_source = function()
                    found(DUNES, { web = true }, {}, SOURCES); tap("ai_used"); tap("ai_source_1")
                end,
            }
            local ways = {
                outside = function()
                    local area = router.current().areas[1].dimen
                    h.tap(W / 2, area.y > 0 and H * 0.1 or H * 0.97)
                end,
                close = function() tap("ai_close") end,
                sleep = function() h.suspend(); h.resume() end,
                turned = function() router.current():onSetDimensions() end,
            }
            for _, route in ipairs({ "reader_ai_places", "reader_ai_sources", "reader_ai_source" }) do
                for _, way in ipairs({ "outside", "close", "sleep", "turned" }) do
                    question("Again?")
                    opened[route]()
                    at(route)
                    ways[way]()
                    h.idle(40)
                    h.assert(screen() == nil and not reader.highlight.selected_text, route .. " " .. way .. ": " .. h.stack())
                    h.assert(standby() == 0, "standby held")
                end
            end

            -- A book turned to landscape.
            reader:handleEvent(Event:new("SetRotationMode", 1)); h.idle(40)
            local wide, high = Screen:getWidth(), Screen:getHeight()
            h.assert(wide > high, "not turned")
            local function pick()
                reader = h.reader()
                local l = lines()
                local middle = l[math.ceil(#l / 2)]
                h.hold(wide * 0.4, math.floor((middle.top + middle.bottom) / 2)); h.idle()
                tap("select_explain")
                at("reader_ai")
            end
            local function fits(what)
                local sheet = router.current()
                for _, id in ipairs({ "ai_back", "ai_close" }) do
                    local k = h.find(id)
                    if k then h.assert(k.dimen.y >= 0 and k.dimen.y + k.dimen.h <= high, what .. ": off the screen") end
                end
                h.assert(sheet.dimen.h <= 0.8 * high + 1, what .. ": " .. sheet.dimen.h .. " of " .. high)
                shot(what)
            end
            pick()
            found(DUNES, { web = true, book = true }, PLACES, SOURCES)
            fits("wide-from-web")
            tap("ai_used")
            fits("wide-sources")
            tap("page_next"); tap("page_next"); tap("page_next")
            fits("wide-sources-later")
            for i = 1, 3 do
                if h.find("ai_source_" .. i) then tap("ai_source_" .. i); break end
            end
            at("reader_ai_source")
            local sheet = router.current()
            h.assert(sheet.code and sheet.side >= 140, "no code on a turned screen")
            fits("wide-source")
            local row = h.find("ai_back").dimen
            h.assert(row.y >= sheet.areas[1].dimen.y and row.y + row.h <= sheet.areas[1].dimen.y
                + sheet.areas[1].dimen.h, "the keys are off the sheet")
            router.closeSheets(); h.idle()
            pick()
            found(STILGAR, { book = true }, PLACES)
            tap("ai_used")
            fits("wide-places")
            router.closeSheets(); h.idle()
            pick()
            found(DUNES, { web = true }, {}, { { title = "Endless", host = "example.org", url = endless } })
            tap("ai_used"); tap("ai_source_1")
            fits("wide-source-too-long")
            router.closeSheets(); h.idle()
            -- About the longest address that has a code: it may not shrink, and must still be all on screen.
            pick()
            found(DUNES, { web = true }, {}, { { title = "Long", host = "example.org",
                url = "https://example.org/" .. ("abcdefghi/"):rep(50) } })
            tap("ai_used"); tap("ai_source_1")
            local dense = router.current()
            h.log("dense code", tostring(dense.code ~= nil), dense.side or 0, dense.dimen.h, high)
            h.assert(dense.code, "no code for the dense address")
            for _, id in ipairs({ "ai_back", "ai_close" }) do
                local k = h.find(id).dimen
                h.assert(k.y >= dense.dimen.y and k.y + k.h <= math.min(high, dense.dimen.y + dense.dimen.h),
                    "dense: the keys are off the sheet")
            end
            h.assert(dense.dimen.h <= high, "dense: taller than the screen")
            shot("wide-source-dense")
            router.closeSheets(); h.idle()
            h.reader():handleEvent(Event:new("SetRotationMode", 0)); h.idle(40)
        end
        h.assert(not io.open("/out/kandleos.action", "r"), "something asked the supervisor")
    end,
}
