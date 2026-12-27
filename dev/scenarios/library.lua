-- books: all
-- The Library: none, one or many books (--books empty | moby | all), metadata updating only its cells,
-- the touch answer, pages, and back to Home after a book.
return {
    setup = function(h)
        local UIManager = require("ui/uimanager")
        local setDirty = UIManager.setDirty
        h.whole, h.cells = 0, 0
        UIManager.setDirty = function(self, widget, mode, region, ...)
            if type(widget) == "table" and widget.kandle_screen == "library" and mode then
                if region then h.cells = h.cells + 1 else h.whole = h.whole + 1 end
            end
            return setDirty(self, widget, mode, region, ...)
        end
    end,
    run = function(h)
        local router = require("kandle/router")
        local library = require("kandle/library")
        local function top() return router.current() and router.current().kandle_screen end

        h.wait(1)
        router.tab("library")
        h.wait(3)
        h.idle(40)
        h.assert(top() == "library", "not in the Library: " .. h.stack())
        h.assert(not library.busy(), "still extracting")
        h.log("whole repaints", h.whole, "cell updates", h.cells)
        h.assert(h.whole == 1, "whole screen repainted " .. h.whole .. " times")
        if #library.books() > 0 then
            -- A book's details arriving redraws its cell and nothing else.
            local screen, book = router.current(), library.books()[1]
            local before = h.cells -- the page's own details came one by one
            screen:arrived({ { path = book.path } })
            h.assert(h.cells == before + 1 and h.whole == 1, "one cell for one book: " .. h.cells - before .. ", " .. h.whole)
        end
        local n = #library.books()
        h.shot("library")
        if n == 0 then
            h.assert(not h.find("book_1"), "a cell with no books")
            h.assert(h.find("add_books"), "no way to add books")
            router.tab("home"); h.idle()
            h.assert(h.find("add_books") and not h.find("resume") and not h.find("filter"), "Home with no books")
            h.shot("home-empty")
            return
        end
        h.assert((h.find("book_2") ~= nil) == (n > 1), "wrong number of cells")
        local units = require("kandle/units")
        h.assert(h.find("filter").dimen.x == units.u(504), "Filter is not at the right edge")
        h.assert(h.find("search").dimen.w == units.u(384), "the search bar does not fill the row")
        h.assert(h.find("filter") and h.find("add_books") and not h.find("resume"), "wrong keys")
        h.assert(not router.current().filtering, "the Filter key marked with no filter")

        if n > 6 then
            h.tap("page_prev"); h.idle()
            h.assert(router.current().page == 1, "turned before the first page")
            h.tap("page_next"); h.idle(40)
            h.assert(router.current().page == 2, "no second page")
            h.shot("page2")
            h.swipe("east"); h.idle()
            h.assert(router.current().page == 1, "swipe did not turn back")
        else
            h.assert(not h.find("page_next"), "a pager for one page")
        end

        local refreshes = h.watchRefreshes()
        local first = h.find("book_1").kandle_label
        h.tap("book_1")
        h.wait(2); h.idle()
        h.assert(refreshes[1] and refreshes[1].mode == "ui" and not refreshes[1].whole, "no touch answer first")
        h.assert(h.reader(), "book did not open: " .. h.stack())
        h.assert(not router.current(), "Library left under the book: " .. h.stack())
        h.reader():onHome()
        h.wait(2); h.idle(40)
        h.assert(not h.reader() and top() == "home", "not back on Home: " .. h.stack())
        router.tab("library"); h.idle()
        h.assert(h.find("book_1").kandle_label == first, "the book read is not first")
        h.assert(not h.find("resume"), "Resume after reading")
        h.shot("after-book")
    end,
}
