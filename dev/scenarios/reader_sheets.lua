-- books: dune fieldnotes spiritual mongol
-- portable: yes
-- Our Contents and Type over an EPUB and a PDF, opened from the reader controls under the supervisor's
-- environment: go to a chapter, nested, long, hundreds and none; each text setting, kept for the book.
local ffi = require("ffi")
pcall(ffi.cdef, "int setenv(const char *, const char *, int);")

return {
    setup = function(h)
        ffi.C.setenv("KANDLEOS_SUPERVISED", "1", 1)
        ffi.C.setenv("KANDLEOS_RUN_DIR", "/out", 1)
        h.seed("dune", { percent = 0.4, ago = 60 })
        h.seed("fieldnotes", { percent = 0.1, ago = 600 })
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
            h.assert(screen() == "reader_" .. key, key .. " did not open: " .. h.stack())
        end
        local function enter(name, pattern)
            require("kandle/library").open(h.book(name)); h.wait(1); h.idle(40)
            local reader = h.assert(h.reader(), "did not open: " .. h.stack())
            h.assert(reader.document.file:match(pattern), "wrong book " .. reader.document.file)
            return reader
        end
        local function leave()
            h.tap(W / 2, math.floor(H * 0.05)); h.idle()
            h.tap("reader_leave"); h.idle(40)
            h.assert(not h.reader() and screen() == router.START, "not at the start screen: " .. h.stack())
        end
        -- No ground of an open sheet may end inside a line of the page.
        local function whole_lines(when)
            h.idle()
            local lines = require("kandle/ui/page_lines").get(h.reader())
            for _, area in ipairs(router.current().areas) do
                local y = area.dock == "top" and area.dimen.h or area.dimen.y
                for _, l in ipairs(lines) do
                    h.assert(y <= l.top + 3 or y >= l.bottom - 3,
                             ("%s: the %s ground at %d cuts the line %d-%d"):format(when, area.dock, y, l.top, l.bottom))
                end
            end
            h.log(when, "lines", #lines)
            return #lines
        end
        local function no_stock(when)
            h.assert(not h.stack():find("text:") and not h.stack():find("?", 1, true), when .. ": " .. h.stack())
        end
        local function rows()
            local n, first, last = 0, nil, nil
            for i = 1, 400 do
                if h.find("contents_" .. i) then n, first, last = n + 1, first or i, i end
            end
            return n, first, last
        end

        h.wait(4); h.idle(40)
        local reader = enter("dune", "%.epub$")
        reader:handleEvent(Event:new("GotoPercent", 40)); h.idle()

        -- Contents: opens on the current chapter's page; a tap goes there.
        open("contents")
        local contents = router.current()
        local toc = reader.toc.toc
        local current = h.assert(contents.current, "no current chapter")
        h.log("chapters", #toc, "current", current, "page", contents.page, "of", contents.pages)
        h.assert(h.find("contents_" .. current), "the current chapter is not on the page shown")
        h.shot("1-contents")
        h.tap("page_next"); h.idle()
        local _, first = rows()
        h.assert(first == contents.starts[contents.page] and not h.find("contents_" .. current), "next page: " .. tostring(first))
        h.swipe("east"); h.idle()
        h.assert(h.find("contents_" .. current), "swipe back did not return")
        local target = current + 1
        h.assert(h.find("contents_" .. target) or h.find("page_next"), "no next chapter")
        if not h.find("contents_" .. target) then h.tap("page_next"); h.idle() end
        local want = toc[target].page
        local start = reader:getCurrentPage()
        h.tap("contents_" .. target); h.idle()
        h.assert(screen() == nil, "Contents stayed: " .. h.stack())
        h.assert(reader:getCurrentPage() == want, ("went to %d, not %d"):format(reader:getCurrentPage(), want))
        open("contents")
        h.assert(router.current().current == target, "the mark did not move: " .. tostring(router.current().current))
        local page = reader:getCurrentPage()
        h.tap("contents_back"); h.idle()
        h.assert(screen() == nil and reader:getCurrentPage() == page, "Back: " .. h.stack())
        -- The same chapter twice more: "back" still leaves the page in one tap.
        for _ = 1, 2 do
            open("contents")
            h.tap("contents_" .. target); h.idle()
        end
        h.tap(W / 2, math.floor(H * 0.05)); h.idle()
        h.tap("reader_return"); h.idle()
        h.assert(reader:getCurrentPage() == start, ("back went to %d, not %d"):format(reader:getCurrentPage(), start))

        -- Hundreds of nested entries with long titles, then none. Same fields as KOReader's.
        local real, many = reader.toc.toc, {}
        local pages = reader.document:getPageCount()
        local long = "Of the Less Unreliable Maps of the Desert, and the True Accounts of Its Crossings, "
            .. "in Boots; in Bread; in Engines; in Clocks; in Letters; in Mountains; in Stars"
        for i = 1, 320 do
            local p = 1 + math.floor((i - 1) * (pages - 1) / 320)
            many[i] = { page = p, depth = (i - 1) % 6 + 1, xpointer = reader.document:getPageXPointer(p),
                title = i % 5 == 2 and long or i % 11 == 0 and "" or i % 7 == 0 and ("Antidisestablishmentarian"):rep(5)
                    or "Entry " .. i }
        end
        reader.toc.toc = many
        reader:handleEvent(Event:new("GotoPage", many[200].page)); h.idle()
        local t0 = os.clock()
        open("contents")
        h.log(("320 entries opened in %.2f s CPU"):format(os.clock() - t0))
        contents = router.current()
        h.log("synthetic current", contents.current, "page", contents.page, "of", contents.pages)
        h.assert(contents.pages > 30 and h.find("contents_" .. contents.current), "wrong page for 320 entries")
        h.shot("2-contents-nested")
        for _ = 1, 60 do
            if contents.page == contents.pages then break end
            h.swipe("west")
        end
        h.idle()
        h.assert(rows() == 320 - contents.starts[contents.pages] + 1 and h.find("contents_320"), "last page: " .. rows())
        h.shot("3-contents-last")
        local function blank(when)
            local before = reader:getCurrentPage()
            h.tap(W / 2, H - math.floor(W * 74 / 600)); h.idle()
            h.assert(screen() == "reader_contents" and reader:getCurrentPage() == before, when .. ": " .. h.stack())
        end
        blank("a tap below the last row")
        h.tap("contents_320"); h.idle()
        h.assert(screen() == nil and reader:getCurrentPage() == many[320].page, "did not go to the last entry")
        reader.toc.toc = {}
        open("contents")
        h.assert(rows() == 0 and not h.find("page_next"), "rows in an empty contents")
        h.shot("4-contents-empty")
        blank("a tap on the empty list")
        h.tap("contents_back"); h.idle()
        h.assert(h.reader() == reader and screen() == nil, "Back from empty: " .. h.stack())
        reader.toc.toc = real

        -- Type: each change keeps the sheet up, reaches the setting and reflows the page.
        reader:handleEvent(Event:new("GotoPercent", 40)); h.idle()
        local set = reader.document.configurable
        local function chapter() return reader.toc:getTocIndexByPage(reader.document:getXPointer()) end
        local here = chapter()
        local function state()
            local m = reader.document:getPageMargins()
            return ("%s size %g lines %g margins %d/%d; page %d of %d; left %d"):format(reader.font.font_face,
                set.font_size, set.line_spacing, set.h_page_margins[1], set.h_page_margins[2], reader:getCurrentPage(),
                reader.document:getPageCount(), m.left)
        end
        h.log("before", state())
        h.shot("5-page-before")
        h.assert(set.font_size == 21 and set.line_spacing == 100 and set.h_page_margins[1] == 48
                 and reader.font.font_face == "Piazzolla", "not the defaults Type marks: " .. state())
        open("type")
        h.assert(whole_lines("type, as opened") > 5, "no lines measured")
        h.shot("6-type")
        local function change(id, check, shot)
            h.tap(id); h.idle(40)
            h.assert(screen() == "reader_type" and h.reader() == reader, id .. " closed the sheet: " .. h.stack())
            h.assert(check(), id .. ": " .. state())
            no_stock("after " .. id)
            whole_lines(id)
            h.log(id, state())
            if shot then h.shot(shot) end
        end
        local normal = reader.document:getPageCount()
        change("type_size_5", function() return set.font_size == 27 end, "7-type-largest")
        change("type_size_1", function() return set.font_size == 17 end, "8-type-smallest")
        change("type_size_3", function() return set.font_size == 21 end)
        -- KOReader sets a long book anew part by part, so each step is held against the one before it.
        normal = reader.document:getPageCount()
        change("type_spacing_3", function() return set.line_spacing == 120 end, "9-type-open")
        h.assert(reader.document:getPageCount() > normal, "Open spacing changed nothing: " .. state())
        change("type_spacing_1", function() return set.line_spacing == 90 end, "10-type-tight")
        h.assert(reader.document:getPageCount() < normal, "Tight spacing changed nothing: " .. state())
        local left = reader.document:getPageMargins().left
        change("type_margins_3", function()
            return set.h_page_margins[1] == 70 and reader.document:getPageMargins().left > left
        end, "11-type-wide")
        change("type_margins_1", function()
            return set.h_page_margins[1] == 24 and reader.document:getPageMargins().left < left
        end)
        change("type_font_2", function() return reader.font.font_face == "Commissioner" end, "11b-type-commissioner")
        -- "Book's own", as for a book with fonts of its own.
        router.current():close(); h.idle()
        reader.document.getEmbeddedFontList = function() return { Own = false } end
        open("type")
        change("type_font_3", function() return set.embedded_fonts == 1 and reader.font.font_face == "Piazzolla" end,
               "11c-type-own")
        change("type_font_2", function() return set.embedded_fonts == 0 and reader.font.font_face == "Commissioner" end)
        reader.document.getEmbeddedFontList = nil
        change("type_size_4", function() return set.font_size == 24 end)
        h.tap("type_done"); h.idle()
        h.assert(screen() == nil, "Done: " .. h.stack())
        h.shot("12-page-after")

        -- Another theme leaves what was chosen here alone.
        local theme = require("kandle/theme")
        for _, id in ipairs({ "large", "paper" }) do
            theme.set(id); h.wait(1); h.idle(40)
            h.assert(set.font_size == 24 and set.h_page_margins[1] == 24 and reader.font.font_face == "Commissioner",
                     "theme " .. id .. ": " .. state())
        end

        -- KOReader renders a big book in part first and reloads it once idle. Contents before that:
        local estimate = reader.document:getPageCount()
        open("contents")
        h.log("before the reload: chapter", here, "->", chapter(), "marked", router.current().current)
        h.shot("13-contents-before-reload")
        local next_one = router.current().current + 1
        if not h.find("contents_" .. next_one) then h.tap("page_next"); h.idle() end
        h.tap("contents_" .. next_one); h.idle(40)
        h.log("tapped", next_one, "now in", chapter(), "page", reader:getCurrentPage(),
              "listed", reader.toc.toc[next_one].page)
        for _ = 1, 40 do
            if h.reader() and h.reader() ~= reader then break end
            h.wait(1)
        end
        h.idle(40)
        local reloaded = h.assert(h.reader(), "the book went away: " .. h.stack())
        h.assert(reloaded ~= reader, "KOReader did not reload the book")
        h.log("reloaded: pages", estimate, "->", reloaded.document:getPageCount())
        h.assert(screen() == nil and not h.find("contents_back"), "something of ours stayed: " .. h.stack())
        reader, set = reloaded, reloaded.document.configurable
        h.assert(set.font_size == 24 and set.line_spacing == 90 and set.h_page_margins[1] == 24, "reload: " .. state())
        open("contents")
        h.shot("14-contents-new-size")
        h.tap("contents_back"); h.idle()

        -- Kept for the book: out and in again.
        leave()
        reader = enter("dune", "%.epub$")
        set = reader.document.configurable
        h.log("reopened", state())
        h.assert(set.font_size == 24 and set.line_spacing == 90 and set.h_page_margins[1] == 24
                 and reader.font.font_face == "Commissioner", "not kept: " .. state())
        h.assert(reader.document:getPageMargins().left < left, "margins not applied: " .. state())
        for _, key in ipairs({ "font_size", "line_spacing", "h_page_margins" }) do
            h.assert(not G_reader_settings:has("copt_" .. key), key .. " became a default for every book")
        end
        leave()

        -- The PDF: Contents (it has none) and one line in Type.
        reader = enter("fieldnotes", "%.pdf$")
        open("contents")
        h.shot("15-pdf-contents")
        h.tap("contents_back"); h.idle()
        open("type")
        h.assert(h.find("type_done") and not h.find("type_size_1") and not h.find("type_margins_1"),
                 "text settings offered in a PDF")
        h.shot("16-pdf-type")
        h.tap("type_done"); h.idle()
        h.assert(screen() == nil and h.reader() == reader, "Done: " .. h.stack())
        open("type")
        h.tap(W / 2, math.floor(H * 0.2)); h.idle()
        h.assert(screen() == nil, "a tap on the page did not close: " .. h.stack())
        leave()
        -- Cyrillic and Mongolian titles and chapters.
        for _, name in ipairs({ "spiritual", "mongol" }) do
            require("kandle/library").open(h.book(name)); h.wait(1); h.idle(40)
            reader = h.assert(h.reader(), name .. " did not open: " .. h.stack())
            reader:handleEvent(Event:new("GotoPercent", 40)); h.idle()
            h.tap(W / 2, math.floor(H * 0.05)); h.idle()
            whole_lines(name .. " controls")
            h.shot("17-" .. name .. "-controls")
            h.tap("reader_contents"); h.idle()
            h.shot("18-" .. name .. "-contents")
            h.tap("contents_back"); h.idle()
            leave()
        end
        h.assert(not io.open("/out/kandleos.action", "r"), "something asked the supervisor")
    end,
}
