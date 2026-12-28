-- books: all
-- The Library's filter sheet and search, books that cannot be opened, types, and Cyrillic.
local function write(path, bytes)
    local f = assert(io.open(path, "wb"))
    f:write(bytes)
    f:close()
end

return {
    setup = function(h)
        h.seed("dune", { percent = 0.40, ago = 60 })
        h.seed("mongol", { percent = 0.75, ago = 3600 })
        h.seed("kubernetes", { percent = 1, ago = 7200, status = "complete" })
        -- Amazon's copy protection, in both of its forms, and a report of Amazon's own programs.
        local mobi = string.rep("\0", 60) .. "BOOKMOBI" .. string.rep("\0", 10) .. "\0\0\0\82" .. string.rep("\0", 4)
            .. string.rep("\0", 12) .. "\0\2" .. string.rep("\0", 200)
        write(h.books_dir .. "/Locked novel bought in the shop.azw3", mobi)
        write(h.books_dir .. "/Another locked one.azw", "\234DRMION\238" .. string.rep("\0", 200))
        write(h.books_dir .. "/indexer_crash_1700000000.txt", "report")
    end,
    run = function(h)
        local UIManager = require("ui/uimanager")
        local router = require("kandle/router")
        local function top() return router.current() and router.current().kandle_screen end
        local boxes, show = {}, UIManager.show
        UIManager.show = function(self, widget, ...)
            if widget.text and not widget.invisible and not widget.kandle_screen then boxes[#boxes + 1] = widget.text end
            return show(self, widget, ...)
        end
        h.wait(1)
        router.tab("library"); h.wait(3); h.idle(60)
        h.shot("library")
        h.assert(not h.find("resume"), "a Resume key")

        local library = require("kandle/library")
        local function open_filter()
            h.tap("filter"); h.idle()
            h.assert(top() == "library_filter", "no filter sheet: " .. h.stack())
        end
        --- Picks in the sheet, then Done.
        local function pick(...)
            open_filter()
            for _, id in ipairs({ ... }) do h.tap(id); h.idle() end
            h.tap("filter_done"); h.idle(40)
            h.assert(top() == "library", "sheet not closed: " .. h.stack())
        end

        -- The newest files are the locked ones: they are not first, what was read is.
        open_filter()
        h.assert(h.find("filter_clear") == nil and h.find("filter_reset").disabled, "Reset with nothing to reset")
        h.shot("filter")
        local refreshes = h.watchRefreshes()
        h.tap("sort_title"); h.idle()
        h.assert(top() == "library_filter", "a choice closed the sheet")
        for _, r in ipairs(refreshes) do h.assert(not r.whole, "a whole refresh for one choice") end
        h.assert(not h.find("filter_reset").disabled, "Reset still off")
        h.tap("filter_done"); h.idle(40)
        h.shot("by-title")
        h.assert(not router.current().filtering, "an order is not a filter")
        local locked = h.find("Another locked one")
        h.assert(locked, "the protected book is not shown")
        h.assert(not h.find("indexer crash 1700000000"), "a crash report is shown")
        h.tap("Another locked one"); h.wait(1.5); h.idle()
        h.assert(not h.reader() and top() == "library" and not router.current().opening, "tried to open it: " .. h.stack())
        h.tap("page_next"); h.idle(40)
        h.shot("by-title-2")
        pick("sort_author")
        h.assert(router.current().page == 1, "page kept after another order")
        h.shot("by-author")

        pick("show_finished")
        h.assert(h.find("book_1") and not h.find("book_2"), "not only the finished one")
        h.assert(router.current().filtering, "the Filter key not marked")
        h.shot("finished")
        pick("show_reading")
        h.assert(h.find("book_2") and not h.find("book_3"), "not the two being read")
        pick("show_new")
        h.assert(not h.find("Another locked one"), "a book that cannot open among the new")
        pick("show_all")

        -- Types: by the file's name, only those that are here.
        open_filter()
        for _, id in ipairs({ "all", "epub", "pdf", "azw", "azw3" }) do h.assert(h.find("type_" .. id), "no type " .. id) end
        h.assert(not h.find("type_mobi"), "a type that is not on the Kindle")
        h.tap("type_pdf"); h.idle()
        -- A tap outside closes the sheet, and the choice counts.
        h.tap(20, 20); h.idle(40)
        h.assert(top() == "library" and router.current().filtering, "tap outside: " .. h.stack())
        h.assert(h.find("book_1") and not h.find("book_2"), "not only the PDF")
        h.shot("pdf-only")
        pick("show_finished")
        h.assert(not h.find("book_1") and h.find("filter_clear"), "no way back from an empty result")
        h.shot("nothing")
        h.tap("filter_clear"); h.idle(40)
        h.assert(h.find("book_2") and not router.current().filtering, "not all books again")
        h.assert(library.chosen("sort").id == "author", "the order was lost")
        open_filter(); h.tap("filter_reset"); h.idle()
        h.assert(h.find("filter_reset").disabled and library.chosen("sort").id == "recent", "not reset")
        h.tap("filter_done"); h.idle(40)

        h.tap("search"); h.wait(1); h.idle()
        local lib = router.current()
        h.assert(top() == "library" and lib.searching and lib:typing(), "no field to type in: " .. h.stack())
        h.assert(h.find("book_2") and not h.find("filter"), "the books went before anything was typed")
        h.shot("search-empty")
        h.type("МОН"); h.idle()
        h.shot("search-mon")
        h.log("query", router.current().query, router.current().field:getText())
        h.assert(h.find("found_2") and not h.find("found_3"), "Cyrillic search in another case")
        h.tap("clear"); h.idle()
        h.assert(not h.find("found_1") and h.find("filter") and h.find("book_2"), "not all the books after clearing")
        h.assert(not lib:typing(), "the keyboard stayed")
        h.tap("search"); h.idle()
        h.assert(lib.field:getText() == "", "old words in the field")
        h.type("e"); h.idle()
        h.shot("search-e")
        h.type("\n"); h.wait(1); h.idle()
        h.assert(lib.searching and not lib:typing() and h.find("found_4"), "Done does not make room for more")
        h.shot("search-e-all")
        h.tap("query"); h.idle(); h.type("qqq"); h.idle()
        h.shot("search-none")
        for _ = 1, 400 do if not library.busy() then break end h.wait(0.3) end -- the real ones have come
        h.idle()
        -- What new books are about comes one by one: the results are drawn again only when they change.
        local units = require("kandle/units")
        local function comes(book)
            local refreshes = h.watchRefreshes()
            lib:arrived({ book }); h.idle()
            return refreshes
        end
        local other = library.books()[1]
        h.assert(#comes(other) == 0, "no results, drawn again for a book that does not match")
        local title = other.title
        other.title = lib.query:upper()
        h.assert(#comes(other) > 0 and h.find("found_1"), "a title that matches now is not shown")
        other.title = title
        h.assert(#comes(other) > 0 and not h.find("found_1"), "a title that matches no more is still shown")
        h.tap("clear"); h.idle(); h.tap("search"); h.idle(); h.type("dune"); h.idle()
        local hit, miss
        for _, book in ipairs(library.books()) do
            if lib.visible[book.path] then hit = book else miss = book end
        end
        h.assert(#comes(miss) == 0, "results drawn again for another book")
        local cell = comes(hit)
        h.assert(#cell == 1 and cell[1].region.w < units.u(200), "more than the book's own cell drawn again")
        h.tap("clear"); h.idle(); h.tap("search"); h.idle(); h.type("qqq"); h.idle()
        -- Done with nothing typed, and the tab one is on, both lead back to all the books.
        h.tap("clear"); h.idle(); h.tap("search"); h.idle(); h.type("\n"); h.wait(1); h.idle()
        h.assert(not lib.searching and h.find("filter"), "Done with nothing typed keeps the search")
        h.tap("search"); h.idle(); h.type("dune"); h.type("\n"); h.wait(1); h.idle()
        h.tap("tab_library"); h.idle()
        h.assert(not lib.searching and h.find("book_2"), "the tab does not lead back")
        h.tap("search"); h.idle(); h.type("dune"); h.idle()
        -- The panel takes the keyboard away: the results use the room.
        h.tap("status_bar"); h.wait(1); h.idle()
        h.assert(top() == "quick_panel", h.stack())
        h.tap("status_bar"); h.idle()
        h.assert(top() == "library" and lib.searching and not lib:typing() and h.find("found_1"), "search lost to the panel")
        h.tap("found_1"); h.wait(3); h.idle()
        h.assert(h.reader(), "search result did not open: " .. h.stack())
        h.reader():onHome(); h.wait(2); h.idle(40)

        router.tab("library"); h.idle()
        -- Many types: more rows, a taller sheet, everything still on the screen.
        local made = {}
        for _, name in ipairs({ "a.mobi", "b.txt", "c.cbz", "d.cbr", "e.fb2.zip", "f.djvu", "g.rtf", "h.docx" }) do
            made[#made + 1] = h.books_dir .. "/" .. name
            write(made[#made], "x")
        end
        library.refresh(); router.current():rebuild(); h.idle(60)
        open_filter()
        for _, id in ipairs({ "fb2", "mobi", "djvu", "docx" }) do h.assert(h.find("type_" .. id), "no type " .. id) end
        h.shot("filter-many")
        h.tap("type_fb2"); h.idle(); h.tap("filter_done"); h.idle(60)
        h.assert(h.find("book_1") and not h.find("book_2"), "not only the FB2: " .. h.stack())
        -- The chosen type leaves the Kindle: all types again.
        for _, path in ipairs(made) do os.remove(path) end
        library.refresh()
        h.assert(library.chosenType() == "all", "a type that is gone still filters")
        -- One type only: nothing to choose.
        for _, book in ipairs(library.books()) do
            if not book.file:match("%.epub$") then os.remove(book.path) end
        end
        library.refresh(); router.current():rebuild(); h.idle(60)
        open_filter()
        h.assert(not h.find("type_all") and not h.find("type_epub"), "a choice of one type")
        h.shot("filter-one-type")
        h.tap("filter_done"); h.idle()
        h.assert(#boxes == 0, "a box: " .. table.concat(boxes, " | "))
    end,
}
