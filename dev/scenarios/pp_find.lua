-- books: dune mongol fieldnotes
-- Search and Bookmarks over a book, under the supervisor's environment: search, cancel, pages, go to a
-- hit, nothing found, a Mongolian book; list, hold, remove and go to bookmarks, highlights and notes.
local ffi = require("ffi")
pcall(ffi.cdef, "int setenv(const char *, const char *, int);")

return {
    setup = function(h)
        ffi.C.setenv("KANDLEOS_SUPERVISED", "1", 1)
        ffi.C.setenv("KANDLEOS_RUN_DIR", "/out", 1)
        h.seed("dune", { percent = 0.4, ago = 60 })
        h.seed("mongol", { percent = 0.1, ago = 600 })
    end,
    run = function(h)
        local UIManager = require("ui/uimanager")
        local Event = require("ui/event")
        local Screen = require("device").screen
        local router = require("kandle/router")
        local W, H = Screen:getWidth(), Screen:getHeight()
        local function screen() return router.current() and router.current().kandle_screen end
        local function open(key)
            h.tap(W / 2, math.floor(H * 0.05)); h.idle()
            h.tap("reader_" .. key); h.idle()
        end
        -- Not through the Library's cells: that screen is somebody else's.
        local function enter(name)
            require("kandle/library").open(h.books_dir .. "/" .. name .. ".epub"); h.idle(40)
            return h.assert(h.reader(), "did not open: " .. h.stack())
        end
        local function submit(text)
            local field = router.current().field
            field:setText(text)
            field.input.enter_callback()
        end
        local function searched()
            for _ = 1, 100 do
                if not router.current().busy then break end
                h.wait(0.3)
            end
            h.idle()
            return router.current()
        end

        h.wait(4); h.idle(40)
        local reader = enter("dune")
        reader:handleEvent(Event:new("GotoPercent", 40)); h.idle()

        open("search")
        h.assert(screen() == "reader_search", "not our search: " .. h.stack())
        h.assert(router.current().field:keyboardVisible(), "no keyboard on an empty search")
        h.shot("1-search-empty")

        submit("sand")
        h.tap("search_cancel"); h.idle()
        h.assert(not router.current().busy and not router.current().results, "Cancel left it searching")
        h.shot("2-search-cancelled")

        submit("shade")
        h.shot("3-searching")
        local search = searched()
        h.assert(search.results and #search.results > 4, "shade: " .. tostring(search.results and #search.results))
        h.log("shade results", #search.results)
        h.shot("4-results")
        h.tap("page_next"); h.idle()
        h.assert(search.page == 2 and h.find("search_hit_5"), "no second page")
        h.shot("5-results-2")

        local item = search.results[5]
        h.tap("search_hit_5"); h.idle()
        h.assert(screen() == nil, "search stayed: " .. h.stack())
        h.assert(reader:getCurrentPage() == reader.document:getPageFromXPointer(item.start), "wrong page")
        h.shot("6-at-hit")
        h.wait(5); h.idle()
        h.shot("7-mark-gone")

        open("search")
        search = router.current()
        h.assert(search.query == "shade" and search.results and search.page == 2, "the search was not kept")
        h.tap("search_clear"); h.idle()
        h.assert(not search.results and search.field:getText() == "", "Clear left something")
        submit("qzxqzx"); searched()
        h.shot("8-no-results")
        submit("the"); searched()
        h.log("the", #search.results)
        h.shot("9-many")
        h.tap("back"); h.idle()
        h.assert(screen() == nil and h.reader() == reader, "Back: " .. h.stack())

        -- KOReader's own entry points arrive at ours.
        reader:handleEvent(Event:new("ShowFulltextSearchInput", "Arrakis")); h.idle(40)
        h.assert(screen() == "reader_search", "stock search opened: " .. h.stack())
        searched()
        h.shot("10-from-event")
        h.tap("back"); h.idle()

        -- Bookmarks: none, then two pages of them, a highlight and a note.
        open("bookmarks")
        h.assert(screen() == "reader_bookmarks", "not our bookmarks: " .. h.stack())
        h.shot("11-no-bookmarks")
        h.tap("back"); h.idle()
        for _, percent in ipairs({ 2, 41, 43, 60 }) do
            reader:handleEvent(Event:new("GotoPercent", percent)); h.idle()
            reader.bookmark:onToggleBookmark(); h.idle()
        end
        reader:handleEvent(Event:new("GotoPercent", 50)); h.idle()
        local function save(note)
            local found = reader.document:getTextFromPositions({ x = W * 0.2, y = H * 0.3 },
                { x = W * 0.7, y = H * 0.4 }, true)
            reader.highlight.selected_text = found
            reader.highlight.selected_text.drawer = "underscore"
            reader.highlight.selected_text.note = note
            reader.highlight:saveHighlight()
            reader.highlight.selected_text = nil
        end
        save(nil)
        reader:handleEvent(Event:new("GotoPercent", 52)); h.idle()
        save("The calm inside, and the sand all round it.")
        h.idle()
        open("bookmarks")
        local list = router.current()
        h.assert(h.find("bookmark_2").h == 132, "a bookmarked page of text shows none")
        h.shot("12-bookmarks")
        h.tap("page_next"); h.idle()
        h.shot("13-bookmarks-2")
        h.swipe("east"); h.idle()
        h.hold("bookmark_1"); h.idle()
        h.assert(screen() == "reader_bookmark_remove", "no question: " .. h.stack())
        h.shot("14-remove")
        local ck = h.find("remove_cancel").dimen
        h.assert(math.abs(H - ck.y - ck.h - require("kandle/units").u(require("kandle/ui/sheet").KEY_GAP)) <= 2,
                 "not KEY_GAP under the keys: " .. (H - ck.y - ck.h))
        h.assert(h.find("remove_yes").dimen.x < h.find("remove_cancel").dimen.x, "Cancel is not the right key")
        h.tap("remove_cancel"); h.idle()
        h.assert(#reader.annotation.annotations == 6, "Cancel removed something")
        h.hold("bookmark_1"); h.idle()
        h.tap("remove_yes"); h.idle()
        h.assert(#reader.annotation.annotations == 5 and screen() == "reader_bookmarks", "not removed: " .. h.stack())
        local note = list:list()[4]
        h.assert(note.note, "the note is not fourth")
        h.hold("bookmark_4"); h.idle()
        h.shot("15-remove-note")
        h.tap("remove_yes"); h.idle()
        h.assert(#reader.annotation.annotations == 4, "note not removed")
        for _, item in ipairs(reader.annotation.annotations) do h.assert(item ~= note, "the wrong one went") end
        local target = list:list()[2]
        h.tap("bookmark_2"); h.idle()
        h.assert(screen() == nil, "stayed: " .. h.stack())
        h.assert(reader:getCurrentPage() == reader.document:getPageFromXPointer(target.page), "wrong page")
        h.shot("16-at-bookmark")

        -- A page with no text (the cover) gives its chapter and page, nothing else.
        reader:handleEvent(Event:new("GotoPage", 1)); h.idle()
        reader.bookmark:onToggleBookmark(); h.idle()
        open("bookmarks")
        h.assert(h.find("bookmark_1").h == 66, "a page without text takes " .. tostring(h.find("bookmark_1").h))
        h.shot("16b-bookmark-without-text")
        h.tap("back"); h.idle()
        reader.bookmark:onToggleBookmark(); h.idle()

        h.tap(W / 2, math.floor(H * 0.05)); h.idle()
        h.tap("reader_leave"); h.idle(40)
        reader = enter("mongol")
        reader.bookmark:onToggleBookmark(); h.idle()
        open("bookmarks")
        h.shot("17-mongol-bookmarks")
        h.tap("back"); h.idle()
        open("search")
        submit("тэнгэрээс"); searched()
        h.shot("18-mongol-search")
        h.tap("back"); h.idle()

        -- A PDF is searched by its own engine.
        h.tap(W / 2, math.floor(H * 0.05)); h.idle()
        h.tap("reader_leave"); h.idle(40)
        require("kandle/library").open(h.books_dir .. "/fieldnotes.pdf"); h.idle(40)
        reader = h.assert(h.reader(), "no PDF: " .. h.stack())
        open("search")
        submit("tide"); local pdf = searched()
        h.assert(pdf.results and #pdf.results == 12, "PDF results: " .. tostring(pdf.results and #pdf.results))
        h.shot("19-pdf-search")
        h.tap("search_hit_3"); h.idle()
        h.assert(screen() == nil and reader:getCurrentPage() == 3, "PDF hit: " .. h.stack())
        h.shot("20-pdf-at-hit")
        h.wait(5); h.idle()
        reader.bookmark:onToggleBookmark(); h.idle()
        open("bookmarks")
        h.shot("21-pdf-bookmarks")
        h.tap("back"); h.idle()
        h.assert(not io.open("/out/kandleos.action", "r"), "something asked the supervisor")
    end,
}
