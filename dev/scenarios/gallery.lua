-- books: dune kubernetes
-- Every kit widget that Home does not use, with taps.
return {
    run = function(h)
        local kit = require("kandle/ui/kit")
        local router = require("kandle/router")
        local theme = require("kandle/theme")
        local hits = {}
        local function hit(name) return function(v) hits[name] = v or true end end

        local Gallery = kit.screen:extend{}
        function Gallery:build(c)
            kit.screen_head(c, "Widget gallery", { back = "Home" })
            c:add(48, 88, kit.choice_bar{ id = "choice", on = 2, w = 504, on_pick = hit("choice"),
                cells = { { label = "Small" }, { label = "Medium" }, { label = "Large" } } })
            c:add(48, 160, kit.segmented{ w = 504, h = 68, size = 17, cells = {
                { id = "seg_contents", icon = "contents", label = "Contents", on_tap = hit("segmented") },
                { id = "seg_search", icon = "search", label = "Search" },
                { id = "seg_marks", icon = "marks", label = "Bookmarks" },
                { id = "seg_type", icon = "type", label = "Type" } } })
            c:add(36, 236, kit.scrubber{ id = "scrub", w = 528, fraction = 0.4, ticks = { 0.12, 0.2, 0.41, 0.66, 0.86 },
                                        on_change = hit("scrub") })
            c:add(48, 432, kit.pager{ page = 1, pages = 3, on_page = hit("pager") })
            local books = require("kandle/library").books()
            c:add(48, 492, kit.book_cell{ id = "cell_1", w = 132, book = books[1], read = 0.4 })
            c:add(234, 492, kit.book_cell{ id = "cell_2", w = 132, read = 0,
                book = { title = "Преступление и наказание", author = "Фёдор Достоевский" } })
            c:add(420, 492, kit.book_cell{ id = "cell_3", w = 132, read = 1,
                book = { title = "The Kubernetes Book", author = "Nigel Poulton" } })
            c:add(48, 760, kit.key{ id = "disabled", label = "Disabled", w = 160, disabled = true })
            c:add(392, 760, kit.key{ id = "choose", label = "All books", w = 160, h = 40, trail = "choose" })
        end
        router.register("gallery", function() return Gallery:new{} end)

        local Sheet = kit.sheet:extend{ dock = "bottom", edge = 476 }
        function Sheet:build(c)
            c:add(48, 500, kit.text:new{ text = "A sheet", family = "serif", italic = true, weight = 500, size = 30, lh = 48 })
            c:add(48, 728, kit.key{ id = "sheet_close", label = "Close", w = 504, h = 56, primary = true,
                                   on_tap = function() self:close() end })
        end
        router.register("sheet", function() return Sheet:new{} end)

        h.idle()
        h.assert(router.tab("gallery"), "gallery not built")
        h.idle()
        h.tap("choice_3")
        h.tap("seg_contents")
        h.tap("scrub")
        h.tap("page_next")
        h.shot("1-gallery")
        h.assert(hits.choice == 3, "choice")
        h.assert(hits.segmented, "taps")
        h.assert(math.abs(hits.scrub - 0.5) < 0.02, "scrub " .. tostring(hits.scrub))
        h.assert(hits.pager == 2, "pager")

        router.open("sheet")
        h.idle()
        h.shot("2-sheet")
        h.tap(600, 300)
        h.idle()
        h.assert(router.current().kandle_screen == "gallery", "tap outside did not close: " .. h.stack())
        theme.set("night")
        h.idle()
        h.shot("3-gallery-night")
        theme.set("paper")

        -- Swipe down asks for the quick panel; Back returns.
        require("kandle/hooks").set("quick_panel", function() hits.quick = true return true end)
        h.swipe("south", 618, 30)
        h.assert(hits.quick, "quick_panel hook")

        -- Reader hooks.
        for _, name in ipairs({ "reader_menu", "reader_config", "highlight_menu", "highlight_tap", "define" }) do
            require("kandle/hooks").set(name, function() hits[name] = true return true end)
        end
        require("kandle/library").open(h.book("dune"))
        h.wait(2)
        h.idle()
        local reader = h.assert(h.reader(), "no reader")
        h.tap(618, 40)
        h.tap(618, 1620)
        h.log("after taps: reader_menu", tostring(hits.reader_menu), "reader_config", tostring(hits.reader_config))
        h.swipe("south", 618, 150) -- under the strip that is the quick panel's
        reader.highlight:onShowHighlightMenu(1)
        reader.highlight:showHighlightNoteOrDialog(1)
        reader.dictionary:showDict("sand", {}, nil, nil, nil)
        for _, name in ipairs({ "reader_menu", "reader_config", "highlight_menu", "highlight_tap", "define" }) do
            h.assert(hits[name], "hook not reached: " .. name)
        end
    end,
}
