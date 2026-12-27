-- books: about nocover mongol crime
-- Covers and titles of the books on screen come before all that wait, also when these wait already.
return {
    setup = function(h)
        for i = 1, 30 do
            os.execute(("cp '%s' '%s/copy%02d.epub'"):format(h.book("about"), h.books_dir, i))
            h.seed(("copy%02d"):format(i), { ago = 60 * i })
        end
    end,
    run = function(h)
        local library = require("kandle/library")
        local order = {}
        local covers = require("kandle/covers")
        local mark = covers.markFailed
        covers.markFailed = function(key) order[#order + 1] = key return mark(key) end
        library.refresh()
        local all, by_name = library.books(), {}
        for _, book in ipairs(all) do by_name[book.file] = book end
        local function some(from, to)
            local list = {}
            for i = from, to do list[#list + 1] = by_name[("copy%02d.epub"):format(i)] end
            return list
        end
        h.wait(1); order = {}
        library.ensureMetadata(all)
        h.wait(0.5)
        local shown = some(20, 25)
        local waiting = {}
        for _, book in ipairs(shown) do
            if not book.meta_ready then waiting[book.key] = true end
        end
        local before = #order
        library.ensureMetadata(shown, true)
        h.idle(90)
        local seen = {}
        for i, key in ipairs(order) do
            h.assert(not seen[key], "a book was read twice")
            seen[key] = i
        end
        local last = 0
        for key in pairs(waiting) do
            if seen[key] and seen[key] > before then last = math.max(last, seen[key] - before) end
        end
        h.assert(last > 0 and last <= #shown, ("the books on screen came in place %d"):format(last))
        for _, book in ipairs(library.books()) do h.assert(book.meta_ready, "never read: " .. book.file) end
    end,
}
