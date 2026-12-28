-- books: dune fieldnotes
-- portable: yes
-- Selecting at the first try: the marks that touch the words come with them, and a selection goes on over the
-- page's end, by the first drag, by a handle and back again. Run it also with --size 1264x1680 and --theme night.
return {
    setup = function(h)
        G_reader_settings:saveSetting("cre_partial_rerendering", false)
        h.seed("dune", { percent = 0.4, ago = 60 })
    end,
    run = function(h)
        local UIManager = require("ui/uimanager")
        local Event = require("ui/event")
        local Geom = require("ui/geometry")
        local Screen = require("device").screen
        local router = require("kandle/router")
        local time = require("ui/time")
        local W, H = Screen:getWidth(), Screen:getHeight()
        local function screen() return router.current() and router.current().kandle_screen end

        h.wait(4); h.idle(40)
        require("kandle/library").open(h.books_dir .. "/dune.epub"); h.idle(40)
        local reader = h.assert(h.reader(), "did not open: " .. h.stack())
        local doc = reader.document
        local function go(xp) reader:handleEvent(Event:new("GotoXPointer", xp)); h.idle() end
        local function gesture(ges, x, y, fields, wait)
            local ev = { ges = ges, time = time.now(), pos = Geom:new{ x = math.floor(x), y = math.floor(y), w = 0, h = 0 } }
            for k, v in pairs(fields or {}) do ev[k] = v end
            UIManager:sendEvent(Event:new("Gesture", ev))
            h.wait(wait or 0.3)
        end
        local function selected() return reader.highlight.selected_text end
        local function words() return selected() and selected().text end
        local function flat(s) return (s:gsub("%s+", " ")) end
        local function boxes(a, b) return doc:getScreenBoxesFromPositions(a, b, true) end
        local function away() h.tap(W / 2, H * 0.5); h.idle(); if screen() then h.tap(W / 2, 4); h.idle() end
            h.assert(screen() == nil and not selected(), "not away: " .. h.stack()) end
        local function middle(b, share) return b.x + b.w * (share or 0.5), b.y + b.h / 2 end
        --- What is drawn: grey behind the box.
        local function grey(b)
            local c = Screen.bb:getPixel(math.floor(b.x + 1), math.floor(b.y + b.h - 4)):getColor8().a
            return c > 0x20 and c < 0xF0
        end

        --- All that is selected and on the screen is drawn so, but for what the bar and the large words cover.
        local function shown(what)
            UIManager:forceRePaint()
            local view = router.current()
            local over = view and (view.handles and view.handles.ground or view.ground)
            local n = 0
            for _, b in ipairs(selected().sboxes) do
                if b.y >= 0 and b.y + b.h <= H and b.w > 60 and not (over and b.y < over.y + over.h and b.y + b.h > over.y) then
                    n = n + 1
                    local far = Geom:new{ x = b.x + b.w - 30, y = b.y, w = 1, h = b.h }
                    h.assert(grey(Geom:new{ x = b.x + 20, y = b.y, w = 1, h = b.h }) and grey(far),
                             ("%s: the line at %d is not shown selected"):format(what, b.y))
                end
            end
            h.assert(n > 0, what .. ": nothing selected on the screen")
        end
        local function bar(what)
            h.idle()
            h.assert(screen() == "selection_bar", what .. ": no bar: " .. h.stack())
            if reader.rolling then shown(what) end
        end

        -- From inside the first word of a paragraph to inside its last: the marks at both ends too.
        local function paragraph(first, last, want_first, want_last, name)
            local f = h.assert(doc:findAllText(first, true, 1, 1, false, 0x00FF), "not in the book: " .. first)[1]
            go(f.start)
            local l = h.assert(doc:findAllText(last, true, 1, 1, false, 0x00FF), "not in the book: " .. last)[1]
            local a, b = boxes(f.start, f["end"])[1], boxes(l.start, l["end"])
            b = h.assert(b[#b], last .. " is not on the page of " .. first)
            for _, back in ipairs({ false, true }) do
                local x1, y1 = a.x + 6, a.y + a.h / 2
                local x2, y2 = b.x + b.w - 8, b.y + b.h / 2
                if back then x1, y1, x2, y2 = x2, y2, x1, y1 end
                gesture("hold", x1, y1); gesture("hold_pan", W / 2, (y1 + y2) / 2 + 3); gesture("hold_pan", x2, y2)
                local before = words()
                h.assert(before:sub(1, #want_first) == want_first and before:sub(-#want_last) == want_last,
                         ("%s: %q ... %q"):format(name, before:sub(1, 30), before:sub(-30)))
                -- A finger that trembles changes nothing.
                h.idle()
                local refreshes = h.watchRefreshes()
                gesture("hold_pan", x2 + 1, y2); gesture("hold_pan", x2, y2)
                for _, r in ipairs(refreshes) do h.log("refresh", r.mode, r.region and r.region.x, r.region and r.region.y, r.region and r.region.w, r.region and r.region.h) end
                h.assert(#refreshes == 0, name .. ": " .. #refreshes .. " refreshes for nothing")
                gesture("hold_release", x2, y2)
                bar(name)
                h.assert(words() == before, name .. ": other words after the lift: " .. words())
                h.shot(name .. (back and "-back" or ""))
                local ends = router.current().handles.ends
                h.assert(ends.edge("start") and ends.edge("stop"), name .. ": no handles")
                away()
            end
        end
        paragraph("Consider all this", "second set of footprints", "Consider all", "footprints.", "1-paragraph")

        -- A sentence in quotes, found in the book itself.
        local quoted
        for _, one in ipairs(doc:findAllText("“", true, 1, 300, false, 0x00FF) or {}) do
            local text, at, to = "", one.start, nil
            for _i = 1, 90 do
                to = doc:getNextVisibleChar(at)
                local char = to and doc:getTextFromXPointers(at, to)
                if not char then break end
                text, at = text .. char, to
                if char == "”" then break end
            end
            if text:match("^“%a[%a ,]+ %a+[%.!%?]”$") then quoted = { one.start, at, text }; break end
        end
        h.assert(quoted, "no short quoted sentence")
        go(quoted[1])
        local q = boxes(quoted[1], quoted[2])
        local x1, y1 = q[1].x + 24, q[1].y + q[1].h / 2
        local x2, y2 = q[#q].x + q[#q].w - 34, q[#q].y + q[#q].h / 2
        gesture("hold", x1, y1); gesture("hold_pan", x2, y2); gesture("hold_release", x2, y2)
        bar("quoted")
        h.assert(flat(words()) == flat(quoted[3]), ("quoted: %q, not %q"):format(words(), quoted[3]))
        h.shot("2-quoted")
        away()

        -- One held word stays a word.
        local t = doc:findAllText("hidden sietch", true, 1, 1, false, 0x00FF)[1]
        go(t.start)
        local tb = boxes(t.start, t["end"])[1]
        gesture("hold", tb.x + tb.w - 10, tb.y + tb.h / 2); gesture("hold_release", tb.x + tb.w - 10, tb.y + tb.h / 2)
        bar("held")
        h.assert(words() == "sietch", "a held word: " .. words())
        away()

        -- Over the page's end. A full page with text after it, in one chapter.
        local home = doc:getPageFromXPointer(t.start) - 1
        reader:handleEvent(Event:new("GotoPage", home)); h.idle()
        local top = doc:getXPointer()
        local function lines() return require("kandle/ui/page_lines").get(reader) end
        local l = lines()
        h.assert(#l > 10, "not a full page")
        -- Beyond the end of a line is that line's last word, not the first of the next.
        gesture("hold", l[4].left + 20, (l[4].top + l[4].bottom) / 2)
        gesture("hold_pan", l[6].right - 8, (l[6].top + l[6].bottom) / 2)
        local inside = words()
        gesture("hold_pan", W - 3, (l[6].top + l[6].bottom) / 2)
        h.assert(words() == inside, "beyond the line: " .. words():sub(-40))
        gesture("hold_release", W - 3, (l[6].top + l[6].bottom) / 2); bar("beyond the line"); away()
        local start_line, last_line = l[#l - 3], l[#l]
        local function mid(line) return (line.top + line.bottom) / 2 end
        gesture("hold", W * 0.3, mid(start_line))
        local from = selected().pos0
        gesture("hold_pan", W * 0.6, mid(last_line))
        -- Into the corner and out again at once: the page's last words, and the page stays.
        gesture("hold_pan", W - 30, mid(last_line), nil, 0.2)
        local page_end = selected().pos1
        h.assert(reader.view.view_mode == "page", "the page moved at once")
        shown("page end")
        h.shot("3-page-end")
        -- The last word may be divided: it is taken whole, so it is its start that is on this page.
        h.assert(doc:getPageFromXPointer(doc:getPrevVisibleWordStart(page_end)) == home, "beyond the page: " .. words():sub(-60) .. " " .. page_end)
        gesture("hold_pan", W * 0.6, mid(last_line), nil, 0.9)
        h.assert(reader.view.view_mode == "page", "the page moved without a finger in the corner")
        -- Staying there moves on, and takes no word the finger did not go to.
        gesture("hold_pan", W - 30, mid(last_line), nil, 1); h.idle()
        h.assert(reader.view.view_mode == "scroll", "the page did not move")
        h.assert(selected().pos0 == from and selected().pos1 == page_end, "other words after the move: " .. words())
        gesture("hold_pan", W - 28, mid(last_line) + 2); h.idle()
        h.assert(selected().pos1 == page_end, "a trembling finger took more")
        shown("moved")
        h.shot("3-moved")
        local e = boxes(selected().pos0, selected().pos1)
        h.assert(grey(e[#e]) and e[#e].y < H * 0.75, "the words are not shown selected")
        -- On, into the second page.
        gesture("hold_pan", W * 0.5, H * 0.85); h.idle()
        h.assert(doc:getPageFromXPointer(selected().pos1) == home + 1, "not on the next page")
        h.assert(selected().pos0 == from, "the start moved: " .. words():sub(1, 40))
        local whole = words()
        shown("second page")
        h.assert(flat(whole) == flat(doc:getTextFromXPointers(from, selected().pos1)), "a piece is missing")
        h.shot("4-second-page")
        -- A second time, so that the start is off the screen.
        gesture("hold_pan", W - 30, H * 0.95, nil, 1); gesture("hold_pan", W * 0.5, H * 0.8); h.idle()
        gesture("hold_pan", W - 30, H * 0.95, nil, 1); gesture("hold_pan", W * 0.5, H * 0.8); h.idle()
        h.assert(selected().pos0 == from and #words() > #whole, "not further")
        gesture("hold_release", W * 0.5, H * 0.8)
        bar("two pages")
        local ends = router.current().handles.ends
        h.shot("5-start-away")
        h.assert(ends.edge("stop") and not ends.edge("start"), "the start is still on the screen")

        -- Back to the start with a swipe, to correct it there.
        local before = words()
        for _ = 1, 3 do
            if ends.edge("start") then break end
            gesture("swipe", W / 2, H * 0.3, { direction = "south", distance = 300, end_pos = Geom:new{ x = W / 2, y = H * 0.7, w = 0, h = 0 } })
            h.idle()
        end
        bar("swiped back")
        h.assert(ends.edge("start") and words() == before, "no start after a swipe")
        h.shot("6-swiped-back")
        local function handle(side)
            local edge = h.assert(ends.edge(side), "no " .. side)
            return edge.x, side == "start" and edge.y or edge.y + edge.h, edge
        end
        local hx, hy, edge = handle("start")
        gesture("touch", hx, hy); gesture("pan", hx + 20, hy); gesture("pan", W * 0.6, hy); gesture("pan_release", W * 0.6, hy)
        bar("start corrected")
        h.assert(#words() < #before and before:sub(-40) == words():sub(-40), "the start: " .. words():sub(1, 40))
        h.shot("7-start-corrected")

        -- What is highlighted is what was selected, and the reader is back on the page.
        local want = require("util").cleanupSelectedText(words())
        h.tap("select_highlight"); h.idle(40)
        local list = reader.annotation.annotations
        h.assert(#list == 1 and list[1].text == want, "highlighted: " .. tostring(list[1] and list[1].text))
        h.assert(reader.view.view_mode == "page" and reader:getCurrentPage() == home, "not back on the page")
        h.assert(doc:compareXPointers(top, doc:getXPointer()) == 0, "another part of the page")
        h.shot("8-highlighted")
        reader:handleEvent(Event:new("GotoViewRel", 1)); h.idle()
        h.shot("9-highlighted-next")
        reader.highlight:deleteHighlight(1); h.idle()

        -- A handle over the page's end, there and back.
        reader:handleEvent(Event:new("GotoPage", home)); h.idle()
        gesture("hold", W * 0.3, mid(start_line)); gesture("hold_pan", W * 0.6, mid(l[#l - 2])); gesture("hold_release", W * 0.6, mid(l[#l - 2]))
        bar("handle")
        ends = router.current().handles.ends
        from = selected().pos0
        hx, hy, edge = handle("stop")
        gesture("touch", hx, hy); gesture("pan", hx + 20, hy); gesture("pan", W * 0.6, H * 0.9)
        gesture("pan", W - 25, H * 0.93, nil, 1.2); h.idle()
        h.assert(reader.view.view_mode == "scroll" and router.current().handles.dragging, "a handle did not move the page")
        local stop = selected().pos1
        shown("handle moved")
        h.shot("10-handle-moved")
        gesture("pan", W - 24, H * 0.93); h.assert(selected().pos1 == stop, "a trembling handle")
        gesture("pan", W * 0.5, H * 0.8); h.idle()
        h.shot("11-handle-second-page")
        gesture("pan_release", W * 0.5, H * 0.8)
        bar("handle lifted")
        h.assert(selected().pos0 == from and doc:getPageFromXPointer(selected().pos1) == home + 1, "the handle's end")
        h.shot("12-handle-done")
        -- Lifted in the corner, right after the page moved: no word more.
        hx, hy = handle("stop")
        gesture("touch", hx, hy); gesture("pan", W * 0.6, H * 0.8); gesture("pan", W - 25, H * 0.93, nil, 1.2)
        stop = selected().pos1
        gesture("pan_release", W - 25, H * 0.93); bar("lifted in the corner")
        h.assert(selected().pos1 == stop, "a lift in the corner took more")
        away()
        h.assert(reader.view.view_mode == "page" and reader:getCurrentPage() == home, "away: not back on the page")

        -- Backwards over the page's start.
        reader:handleEvent(Event:new("GotoPage", home)); h.idle()
        l = lines()
        gesture("hold", W * 0.6, mid(l[3])); local last = selected().pos1
        gesture("hold_pan", W * 0.5, mid(l[2])); gesture("hold_pan", 20, H * 0.05, nil, 1); gesture("hold_pan", W * 0.5, H * 0.2)
        h.idle()
        gesture("hold_release", W * 0.5, H * 0.2); bar("backwards")
        h.assert(doc:compareXPointers(last, selected().pos1) >= 0 and doc:getPageFromXPointer(selected().pos0) == home - 1,
                 "backwards: " .. words():sub(1, 40))
        h.shot("13-backwards")
        away()
        h.assert(reader:getCurrentPage() == home, "backwards: not back on the page")

        -- Asleep or closed with a finger in the corner: nothing moves afterwards.
        gesture("hold", W * 0.3, mid(l[#l - 3])); gesture("hold_pan", W * 0.6, mid(l[#l - 2])); gesture("hold_pan", W - 30, H * 0.93, nil, 0.1)
        reader.highlight:clear(); h.wait(1)
        h.assert(reader.view.view_mode == "page", "the page moved after all")

        -- After sleep the words are still held, and still drawn so: also with the book moved.
        gesture("hold", W * 0.3, mid(l[#l - 3])); gesture("hold_pan", W * 0.6, mid(l[#l - 2]))
        gesture("hold_release", W * 0.6, mid(l[#l - 2])); bar("before sleep")
        before = words()
        h.suspend(); h.wait(2); h.resume(); h.wait(2)
        bar("after sleep")
        h.assert(words() == before, "other words after sleep")
        h.shot("14-after-sleep")
        away()

        -- The end of the book: a swipe on, and a finger that stays in the corner, move nothing, and the finger
        -- there still selects. The book's start: the same the other way.
        local function at_end(page, direction, x, y)
            reader:handleEvent(Event:new("GotoPage", page)); h.idle()
            l = lines()
            local at, first = doc:getCurrentPos(), l[math.min(3, #l)]
            gesture("hold", W * 0.4, mid(first)); gesture("hold_pan", W * 0.6, mid(first)); gesture("hold_release", W * 0.6, mid(first))
            bar("page " .. page)
            gesture("swipe", W / 2, H * 0.5, { direction = direction, distance = 300,
                end_pos = Geom:new{ x = W / 2, y = H * (direction == "north" and 0.2 or 0.8), w = 0, h = 0 } })
            bar("swipe on page " .. page)
            h.assert(doc:getCurrentPos() == at and reader.view.view_mode == "page",
                     ("page %d: moved from %s to %s"):format(page, at, doc:getCurrentPos()))
            -- A handle.
            local side = direction == "north" and "stop" or "start"
            local edge = router.current().handles.ends.edge(side)
            local ey = side == "start" and edge.y or edge.y + edge.h
            gesture("touch", edge.x, ey); gesture("pan", W * 0.5, H * 0.5); gesture("pan", x, y, nil, 1)
            h.assert(doc:getCurrentPos() == at, "a handle moved the end of the book")
            h.assert(not router.current().handles.parked, "the handle in the corner moves its end no more")
            gesture("pan_release", x, y); bar("handle on page " .. page)
            away()
            -- The first drag.
            gesture("hold", W * 0.4, mid(l[math.min(8, #l)])); gesture("hold_pan", W * 0.5, H * 0.5); gesture("hold_pan", x, y, nil, 1)
            h.assert(doc:getCurrentPos() == at, "the first drag moved the end of the book")
            h.assert(not reader.highlight.kandle_moved, "the finger in the corner selects no more")
            gesture("hold_release", x, y); bar("first drag on page " .. page)
            away()
        end
        at_end(doc:getPageCount(), "north", W - 30, H - 30)

        -- A PDF's words have their marks already.
        reader:onHome(); h.idle(40)
        require("kandle/library").open(h.books_dir .. "/fieldnotes.pdf"); h.idle(40)
        reader = h.assert(h.reader(), "no PDF: " .. h.stack())
        local line = reader.document:getTextBoxes(1)[2]
        local function place(word)
            local r = reader.view:pageToScreenTransform(1, Geom:new{ x = word.x0, y = word.y0, w = word.x1 - word.x0, h = word.y1 - word.y0 })
            return r.x + r.w / 2, r.y + r.h / 2
        end
        x1, y1 = place(line[1]); x2, y2 = place(line[#line])
        gesture("hold", x1, y1); gesture("hold_pan", x2, y2); gesture("hold_release", x2, y2)
        bar("PDF")
        h.assert(words() == "The tide tables were kept by hand.", "PDF: " .. words())
        h.shot("15-pdf")
    end,
}
