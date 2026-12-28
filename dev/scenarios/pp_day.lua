-- books: dune kubernetes mongol fieldnotes crime damaged
-- portable: yes
-- A long day with the device, by taps and swipes under the supervisor's environment: Home, reading, the
-- quick panel, the controls, Contents, Type, Search, a selection, a highlight, a note, a word explained
-- (a stand-in for the AI), a bookmark,
-- sleep, the Library's filter and search, broken files, Settings, another theme, other books, leaving.
-- A picture at every step; nothing of KOReader's may be on the screen's stack at any of them.
local ffi = require("ffi")
pcall(ffi.cdef, "int setenv(const char *, const char *, int);")

return {
    setup = function(h)
        ffi.C.setenv("KANDLEOS_SUPERVISED", "1", 1)
        ffi.C.setenv("KANDLEOS_RUN_DIR", "/out", 1)
        os.remove("/out/kandleos.action")
        local Device = require("device")
        local function yes() return true end
        Device.hasFrontlight, Device.hasNaturalLight, Device.hasWifiToggle = yes, yes, yes
        Device.hasKeyboard = function() return false end
        G_reader_settings:saveSetting("virtual_keyboard_enabled", true)
        h.seed("dune", { percent = 0.4, ago = 60 })
        h.seed("kubernetes", { percent = 0.1, ago = 3600 })
        h.seed("fieldnotes", { percent = 1, ago = 7200, status = "complete" })
        local f = assert(io.open(h.books_dir .. "/junk.pdf", "wb"))
        f:write(string.rep("x", 3000))
        f:close()
        local exit = os.exit
        os.exit = function(code, close) -- luacheck: ignore
            local a = io.open("/out/kandleos.action", "r")
            local action = a and a:read("*l")
            local r = io.open("/out/result.txt", "r")
            if r and r:read("*l") == "ok" and not (code == 0 and action == "stock") then
                r = assert(io.open("/out/result.txt", "w"))
                r:write(("left with code %s, action %s\n"):format(tostring(code), tostring(action)))
                r:close()
            end
            exit(code, close)
        end
    end,
    run = function(h)
        local UIManager = require("ui/uimanager")
        local Event = require("ui/event")
        local Device = require("device")
        local Screen = Device.screen
        local router = require("kandle/router")
        local theme = require("kandle/theme")
        local W, H = Screen:getWidth(), Screen:getHeight()
        local pd = Device:getPowerDevice()
        pd.fl_min, pd.fl_max, pd.fl_intensity, pd.hw_intensity = 0, 24, 14, 14
        pd.fl_warmth_max, pd.warmth_scale = 24, 100 / 24
        pd.getCapacity = function() return 76 end
        pd.isCharging = function() return false end
        require("ui/network/manager").isWifiOn = function() return true end

        local function screen() return router.current() and router.current().kandle_screen end
        local function strip_of(w, depth)
            if type(w) ~= "table" or depth > 4 then return end
            if w.kandle_strip then return w end
            return strip_of(w[1], depth + 1)
        end
        --- No window that is not ours, the page, or one a patch has dressed.
        local function clean(what)
            local reader = package.loaded["apps/reader/readerui"].instance
            local files = package.loaded["apps/filemanager/filemanager"].instance
            for _, window in ipairs(UIManager._window_stack) do
                local w = window.widget
                if not (w.kandle_screen or w.kandle_dressed or w == reader or w == files or strip_of(w, 0)) then
                    error(what .. ": a stock window: " .. tostring(w.name or w.id or w.title or w.text or w), 2)
                end
            end
        end
        local step = 0
        local function shot(name)
            step = step + 1
            clean(name)
            h.shot(("%02d-%s"):format(step, name))
        end
        local function at(name, what)
            h.assert(screen() == name, (what or "expected " .. tostring(name)) .. ": " .. h.stack())
        end
        local function tap(id, wait) h.tap(id); if wait then h.wait(wait) end; h.idle(40) end
        local function controls()
            h.tap(W / 2, math.floor(H * 0.95)); h.idle()
            at("reader_controls", "no controls")
        end
        local function reading(what)
            local reader = h.assert(h.reader(), what .. ": no book: " .. h.stack())
            at(nil, what)
            return reader
        end
        local function home()
            controls()
            tap("reader_leave")
            h.assert(not h.reader(), "not closed: " .. h.stack())
            at("home")
        end
        --- A box of `word` on the page shown.
        local function centre(reader, word)
            for _, item in ipairs(reader.document:findAllText(word, true, 1, 2000, false, 0x10FF) or {}) do
                if reader.document:getPageFromXPointer(item.start) == reader:getCurrentPage() then
                    local b = reader.document:getScreenBoxesFromPositions(item.start, item["end"], true)
                    if b and b[1] then return math.floor(b[1].x + b[1].w / 2), math.floor(b[1].y + b[1].h / 2) end
                end
            end
            error("not on the page: " .. word, 2)
        end
        local function gesture(kind, x, y)
            h.gesture(kind, x, y)
        end

        -- Start, open from Home, read.
        h.wait(4); h.idle(40)
        at("home", "did not start at Home")
        shot("home-first")
        tap("continue", 1)
        local reader = reading("Continue reading")
        reader:handleEvent(Event:new("GotoPercent", 40)); h.idle()
        local page = reader:getCurrentPage()
        h.tap(W - 100, H / 2); h.idle()
        h.assert(reader:getCurrentPage() > page, "a tap did not turn the page")
        h.swipe("east"); h.idle()
        h.assert(reader:getCurrentPage() == page, "a swipe did not turn back")
        shot("reading")

        -- Quick panel from the very top.
        h.swipe("south", W / 2, 30); h.idle()
        at("quick_panel")
        shot("quick-in-book")
        tap("light_up")
        h.assert(pd:frontlightIntensity() == 15, "light: " .. pd:frontlightIntensity())
        tap("status_bar")
        reading("Close the panel")

        controls()
        shot("controls")
        tap("reader_contents")
        at("reader_contents")
        shot("contents")
        local chapter
        for i = 1, 200 do
            if h.find("contents_" .. i) then chapter = i end
        end
        tap("contents_" .. h.assert(chapter, "no chapter row"))
        reading("a chapter")
        shot("at-chapter")
        controls()
        h.assert(h.find("reader_return"), "no way back after going to a chapter")
        shot("controls-back")
        tap("reader_return")
        h.tap(W / 2, H / 2); h.idle()
        router.closeSheets()
        reading("back from the chapter")

        controls()
        tap("reader_type")
        at("reader_type")
        shot("type")
        tap("type_size_4")
        shot("type-larger")
        tap("type_size_3")
        tap("type_done")
        reading("Type done")

        -- Search, typed on the keyboard's own field.
        controls()
        tap("reader_search")
        at("reader_search")
        shot("search-empty")
        h.type("hidden sietch")
        shot("search-typed")
        h.type("\n")
        for _ = 1, 100 do
            if not router.current().busy then break end
            h.wait(0.3)
        end
        h.idle()
        h.assert(h.find("search_hit_1"), "nothing found: " .. h.stack())
        shot("search-results")
        tap("search_hit_1")
        reader = reading("a hit")
        h.wait(5); h.idle()
        -- After a change of type KOReader may have reloaded the book by now: a new reader.
        reader = reading("after the hit")
        shot("at-hit")

        -- A phrase: the bar, Highlight, then a note on it.
        local function select_phrase()
            local x1, y1 = centre(reader, "restless")
            local x2, y2 = centre(reader, "sietch")
            gesture("hold", x1, y1)
            gesture("hold_pan", x2, y2)
            gesture("hold_release", x2, y2)
            h.idle()
        end
        select_phrase()
        at("selection_bar", "no selection bar")
        shot("select")
        tap("select_highlight")
        h.assert(#reader.annotation.annotations == 1, "not highlighted")
        shot("highlighted")
        h.tap(centre(reader, "sietch")); h.idle()
        at("selection_bar", "no bar on the highlight")
        shot("on-highlight")
        tap("highlight_note")
        at("reader_note")
        shot("note-empty")
        h.type("The calm inside, and the sand all round it.")
        shot("note-typed")
        h.type("\n"); h.idle() -- the keyboard's Save
        h.assert(reader.annotation.annotations[1].note, "no note saved")
        shot("noted")

        -- A word held and explained.
        local asked
        package.loaded["kandle/ai"] = {
            ready = function() return true end,
            name = function() return "Claude" end,
            ask = function(o) asked = o; return { cancel = function() end } end,
        }
        h.hold(centre(reader, "hidden")); h.idle(40)
        at("selection_bar", "no pill on a word")
        shot("word")
        tap("select_explain")
        at("reader_ai")
        h.assert(asked and asked.text == "hidden", "not asked")
        shot("asking")
        asked.on_done({ ok = true, text = "Here it means \226\128\156kept out of sight\226\128\157." }); h.idle()
        shot("explained")
        tap("ai_close")
        reading("the answer closed")

        controls()
        tap("reader_bookmark")
        shot("controls-marked")
        h.tap(W / 2, H / 2); h.idle()
        reading("the bookmark")
        shot("page-marked")
        controls()
        tap("reader_bookmarks")
        at("reader_bookmarks")
        shot("bookmarks")
        h.hold("bookmark_1"); h.idle()
        at("reader_bookmark_remove", "no question")
        shot("bookmark-remove")
        tap("remove_cancel")
        tap("back")
        reading("Back from Bookmarks")

        -- Sleep and wake.
        page = reader:getCurrentPage()
        h.suspend()
        step = step + 1
        h.shot(("%02d-asleep"):format(step)) -- not shot(): the lockscreen is KOReader's screensaver window
        h.resume(); h.idle()
        h.assert(h.reader() and reader:getCurrentPage() == page, "not on the same page")
        shot("awake")
        home()
        shot("home-after")

        -- The Library: order, filter, search.
        tap("tab_library", 2)
        at("library")
        shot("library")
        tap("filter")
        at("library_filter")
        shot("filter")
        tap("sort_title")
        tap("filter_done", 2)
        at("library")
        shot("library-by-title")
        tap("filter"); tap("sort_author"); tap("filter_done", 2)
        shot("library-by-author")
        tap("filter"); tap("show_reading"); tap("filter_done")
        shot("library-reading")
        tap("filter"); tap("show_finished"); tap("filter_done")
        shot("library-finished")
        tap("filter"); tap("filter_reset"); tap("filter_done")
        at("library")
        tap("search")
        at("library")
        shot("library-search")
        h.type("мэлв")
        shot("library-search-none")
        tap("clear"); tap("search")
        h.type("melv")
        shot("library-search-found")
        tap("clear"); tap("search")
        h.type("damaged")
        -- A file the engine cannot read is known from its details: listed, marked, nothing to tap.
        shot("library-search-damaged")
        h.assert(h.find("found_1") and not h.find("found_1").on_tap, "a damaged book can be tapped")
        h.tap("found_1"); h.idle()
        h.assert(not h.reader(), "a damaged book opened")

        -- A file that is no PDF at all says so only when tapped.
        tap("clear"); tap("search")
        h.type("junk")
        tap("found_1", 0.5)
        h.assert(not h.reader(), "junk opened")
        shot("junk")
        h.wait(4); h.idle()
        if screen() ~= "library" then tap("tab_library", 2) end
        at("library")
        shot("library-after-broken")

        -- Settings, Sleep after, another theme.
        tap("status_bar"); tap("quick_settings")
        at("settings")
        shot("settings")
        tap("sleep_after")
        at("sleep_after")
        shot("sleep-after")
        tap("sleep_600")
        shot("sleep-after-picked")
        tap("back")
        shot("settings-after-sleep")
        local first = theme.current().id
        local other = first == "night" and "paper" or "night"
        tap("theme")
        at("theme")
        shot("themes")
        tap("theme_" .. other)
        h.assert(theme.current().id == other, "theme not changed")
        shot("themes-" .. other)
        tap("back")
        shot("settings-" .. other)
        tap("back")
        if screen() ~= "home" then tap("tab_home") end
        shot("home-" .. other)
        tap("continue", 1)
        reader = reading("under the other theme")
        shot("reading-" .. other)
        controls()
        shot("controls-" .. other)
        tap("reader_leave")
        tap("status_bar"); tap("quick_settings")
        tap("theme")
        tap("theme_" .. first)
        h.assert(theme.current().id == first, "theme not restored")
        tap("back"); tap("back")

        -- Other books: Mongolian text, then a PDF.
        tap("tab_library", 2)
        local function open_book(title)
            tap("search")
            h.type(title)
            h.assert(h.find("found_1"), "not found: " .. title)
            tap("found_1", 2)
            return reading(title)
        end
        reader = open_book("Монгол")
        shot("mongolian")
        controls()
        shot("mongolian-controls")
        tap("reader_contents")
        shot("mongolian-contents")
        tap("contents_back")
        home()
        shot("home-mongolian")
        tap("tab_library", 2)
        reader = open_book("Field")
        shot("pdf")
        controls()
        shot("pdf-controls")
        tap("reader_leave")
        tap("tab_home")

        -- Leaving.
        tap("status_bar"); tap("quick_settings")
        tap("leave")
        at("leave")
        shot("restart-or-off")
        tap("stock")
        at("power")
        shot("leave-confirm")
        h.assert(not io.open("/out/kandleos.action", "r"), "left without asking")
        h.wait(1)
        h.quits(function() h.tap("yes") end)
    end,
}
