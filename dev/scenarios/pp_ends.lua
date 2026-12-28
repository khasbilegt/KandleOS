-- books: dune fieldnotes
-- Correcting a selection (canvas: Text selection, A): the first drag takes whole words, the handles move an end
-- letter by letter in an EPUB and word by word in a PDF. Fingers are fed to KOReader's own gesture detector, so
-- its thresholds count. Run it also with --size 1264x1680 and --theme night. Compare 1-first, 2-drag and 4-both
-- with design/png/select/SelDrag1, SelDrag2 and SelDrag3.
return {
    setup = function(h)
        G_reader_settings:saveSetting("cre_partial_rerendering", false)
        h.seed("dune", { percent = 0.4, ago = 60 })
    end,
    run = function(h)
        local UIManager = require("ui/uimanager")
        local Event = require("ui/event")
        local Geom = require("ui/geometry")
        local Device = require("device")
        local Screen = Device.screen
        local router = require("kandle/router")
        local time = require("ui/time")
        local W, H = Screen:getWidth(), Screen:getHeight()
        local function screen() return router.current() and router.current().kandle_screen end
        local detector = Device.input.gesture_detector
        local own = detector.PAN_THRESHOLD

        h.wait(4); h.idle(40)
        require("kandle/library").open(h.books_dir .. "/dune.epub"); h.idle(40)
        local reader = h.assert(h.reader(), "did not open: " .. h.stack())
        local found = reader.document:findAllText("hidden sietch", true, 1, 5, false, 0x00FF)
        reader:handleEvent(Event:new("GotoXPointer", found[1].start)); h.idle()

        --- First and last box of whole words on the page, less so many letters at the front and at the back.
        local function box(words, front, back)
            for _, item in ipairs(reader.document:findAllText(words, true, 1, 2000, false, 0x10FF) or {}) do
                if reader.document:getPageFromXPointer(item.start) == reader:getCurrentPage() then
                    local from, to = item.start, item["end"]
                    for _i = 1, front or 0 do from = reader.document:getNextVisibleChar(from) end
                    for _i = 1, back or 0 do to = reader.document:getPrevVisibleChar(to) end
                    local b = reader.document:getScreenBoxesFromPositions(from, to, true)
                    if b and b[1] then return b[1], b[#b] end
                end
            end
            error("not on the page: " .. words, 2)
        end
        --- One report of the touch screen. id -1: the finger is lifted.
        --- KOReader keeps one table for a finger and changes it: its detector counts on that.
        local clock, report = time.now(), { slot = 0 }
        local function feed(x, y, id)
            clock = math.max(time.now(), clock + time.ms(10))
            report.id, report.x, report.y, report.timev = id or 1, math.floor(x), math.floor(y), clock
            for _, ges in ipairs(detector:feedEvent({ report }) or {}) do
                UIManager:sendEvent(Event:new("Gesture", ges))
            end
        end
        --- A finger down, over the points, up. wait: how long at each.
        local function finger(points, wait, keep_down)
            for _, p in ipairs(points) do
                feed(p[1], p[2])
                h.wait(wait or 0.15)
            end
            if keep_down then return end
            local last = points[#points]
            feed(last[1], last[2], -1)
            h.wait(0.3); h.idle()
        end
        local function gesture(ges, x, y)
            UIManager:sendEvent(Event:new("Gesture", { ges = ges, time = time.now(), pos = Geom:new{ x = x, y = y, w = 0, h = 0 } }))
            h.wait(0.4)
        end
        local function select(x1, y1, x2, y2)
            gesture("hold", x1, y1); gesture("hold_pan", x2, y2); gesture("hold_release", x2, y2); h.idle()
            h.assert(screen() == "selection_bar", "no bar: " .. h.stack())
        end
        local function words() return reader.highlight.selected_text and reader.highlight.selected_text.text end
        local function is(want, what) h.assert(words() == want, ("%s: %q, not %q"):format(what, tostring(words()), want)) end
        local function handle(side)
            local bar = router.current()
            local edge = h.assert(bar.handles.ends.edge(side), "no handle: " .. side)
            return edge.x, side == "start" and edge.y or edge.y + edge.h, edge
        end
        --- Drags a handle to where that end of a text would be.
        local function drag(side, x, y, wait, keep_down)
            local hx, hy, edge = handle(side)
            local dx, dy = hx - edge.x, hy - (edge.y + edge.h / 2)
            finger({ { hx, hy }, { (hx + x + dx) / 2, (hy + y + dy) / 2 }, { x + dx, y + dy } }, wait, keep_down)
            return x + dx, y + dy
        end
        local function to(side, text, wait, keep_down, front, back)
            local first, last = box(text, front, back)
            local b = side == "start" and first or last
            return drag(side, side == "start" and b.x or b.x + b.w, b.y + b.h / 2, wait, keep_down)
        end
        local function away() h.tap(W / 2, H - 20); h.idle() end
        --- What is drawn as selected, from the screen itself: grey behind the text at x, y.
        local function grey(b)
            local c = Screen.bb:getPixel(math.floor(b.x + 1), math.floor(b.y + b.h - 4)):getColor8().a
            return c > 0x20 and c < 0xF0
        end

        -- The first drag, from inside one word to inside another: both whole.
        local a, b = box("restless"), box("sietch")
        select(a.x + a.w * 0.7, a.y + a.h / 2, b.x + b.w * 0.3, b.y + b.h / 2)
        h.assert(words():match("^restless") and words():match("sietch,?$"), "not whole words: " .. words())
        h.shot("1-first")
        h.assert(router.current().handles, "no handles")

        -- An end forwards, held still: the bar is away, the words are large and clear of the line.
        local x, y = to("stop", "all the weather", 0.2, true)
        h.assert(words():match("all the weather$"), "the end did not follow: " .. words())
        local bar = router.current()
        h.assert(bar.handles.dragging and bar.handles.ground, "not dragging")
        local edge = bar.handles.ends.edge("stop")
        h.assert(bar.handles.ground.y + bar.handles.ground.h <= edge.y or bar.handles.ground.y >= edge.y + edge.h, "the large words cover the line")
        h.idle(); h.shot("2-drag")
        -- A step refreshes the lines that change and the large words, not the page.
        local refreshes = h.watchRefreshes()
        feed(x - 60, y); h.wait(0.4)
        h.assert(#refreshes >= 1 and #refreshes <= 2, "a step took " .. #refreshes .. " refreshes")
        for _, one in ipairs(refreshes) do
            h.assert(one.region and one.region.h < H * 0.15, "a step refreshed " .. (one.region and one.region.h or "all"))
        end
        feed(x, y); h.wait(0.3)
        h.assert(detector.PAN_THRESHOLD < own, "still 5 mm")
        -- Four letters back with the same finger: ther.
        local _, last = box("all the weather", 0, 4)
        finger({ { last.x + last.w, y } }, 0.3)
        h.assert(words():match("all the wea$"), "not letter by letter: " .. words())
        h.assert(detector.PAN_THRESHOLD == own, "the threshold stayed")
        h.assert(screen() == "selection_bar" and h.find("select_note") and not router.current().handles.dragging, "no bar after: " .. h.stack())
        h.shot("3-letters")

        to("stop", "life half understood."); to("start", "For as this")
        is("For as this restless desert surrounds the sheltered cliff, so in every traveler there lies one hidden sietch, full of water and "
            .. "quiet voices, but encircled by all the weather of a life half understood.", "both ends")
        h.shot("4-both")
        h.assert(grey((box("sheltered"))) and not grey((box("footprints"))), "the page does not show what is selected")

        -- One letter: less than KOReader takes for a move.
        local hx, hy = handle("start")
        local first = box("For as this"); local one = box("For as this", 1)
        h.assert(one.x - first.x < own, "a letter wider than the threshold")
        finger({ { hx, hy }, { hx + (one.x - first.x) / 2, hy }, { hx + one.x - first.x, hy } })
        h.assert(words():match("^or as this"), "one letter: " .. words():sub(1, 20))
        h.shot("5-one-letter")
        to("start", "For as this")

        -- Fast, so that KOReader calls it a swipe; and one that goes there and back.
        to("stop", "hidden", 0.02)
        h.assert(words():match("one hidden$"), "a swipe: " .. words())
        local sx, sy = handle("stop")
        finger({ { sx, sy }, { sx + 300, sy }, { sx, sy }, { sx + 300, sy }, { sx, sy } }, 0.02)
        h.assert(words():match("one hidden$") and screen() == "selection_bar", "there and back: " .. words())
        -- Held first, then moved.
        local ox, oy = handle("stop")
        finger({ { ox, oy } }, 0.8, true)
        local t = box("sietch")
        finger({ { t.x + t.w / 2, oy }, { t.x + t.w, oy } }, 0.2)
        h.assert(words():match("hidden sietch$"), "held, then moved: " .. words())

        -- A lift the screen never told: the next touch brings the bar back.
        to("stop", "hidden", 0.2, true)
        h.assert(router.current().handles.dragging, "not dragging")
        gesture("touch", W / 2, H - 20); h.idle()
        h.assert(not router.current().handles.dragging and h.find("select_note") and detector.PAN_THRESHOLD == own, "a lost lift")
        feed(10, 10, -1); h.wait(0.3)
        h.assert(screen() == "selection_bar", "closed after a lost lift")
        to("stop", "hidden sietch")

        -- A tap on a handle does nothing, not even close; nor a finger that only rests there.
        local before = words()
        hx, hy = handle("stop")
        h.tap(hx, hy + 4); h.idle()
        is(before, "a tap on a handle"); h.assert(screen() == "selection_bar", "a tap closed it")
        finger({ { hx, hy } }, 0.8)
        is(before, "a rest on a handle"); h.assert(h.find("select_note"), "a rest closed it")

        -- Past the other end: one letter stays, whichever way.
        to("stop", "Consider all")
        is("F", "the end before the start")
        h.shot("6-crossed")
        to("stop", "hidden sietch")
        to("start", "second set")
        is("h", "the start behind the end")
        to("start", "hidden")
        -- Off the text: below the last line, at the edges.
        hx, hy = handle("stop")
        finger({ { hx, hy }, { W * 0.6, H * 0.9 }, { W - 2, H - 2 } })
        h.assert(#words() > 100, "to the end of the page: " .. words())
        h.shot("7-page-end")
        hx, hy = handle("start")
        finger({ { hx, hy }, { W * 0.4, H * 0.1 }, { 2, 2 } }, 0.2, true)
        -- No room above the first line: the large words are below, clear of the finger.
        edge = router.current().handles.ends.edge("start")
        h.assert(router.current().handles.ground.y >= edge.y + 2 * edge.h, "the large words under the finger")
        h.idle(); h.shot("7b-drag-top")
        feed(2, 2, -1); h.wait(0.3); h.idle()
        h.assert(h.find("select_note"), "no bar on a full page")
        h.shot("8-full-page")
        away()
        h.assert(screen() == nil and not reader.highlight.selected_text, "tap outside: " .. h.stack())
        h.shot("9-away")

        -- A word on two lines: each part from its own line.
        local n1, n2 = box("surrounds")
        select(n1.x + 5, n1.y + n1.h / 2, n1.x + 9, n1.y + n1.h / 2)
        is("surrounds", "the word on two lines")
        if n1.y ~= n2.y then
            drag("stop", n2.x + n2.w * 0.5, n2.y + n2.h / 2)
            h.assert(words():match("^surr?ou?n?$"), "its second part: " .. words())
            drag("stop", n1.x + n1.w, n1.y + n1.h / 2)
            h.assert(words() == "sur", "its first part: " .. words())
            h.shot("10-hyphen")
        end
        away()

        -- What is done next is done with the corrected words.
        a, b = box("restless"), box("sheltered")
        select(a.x + 5, a.y + a.h / 2, b.x + 5, b.y + b.h / 2)
        to("start", "desert"); to("stop", "sheltered", nil, nil, 0, 3)
        h.tap("select_highlight"); h.idle()
        local list = reader.annotation.annotations
        h.assert(#list == 1 and list[1].text == "desert surrounds the shelte", "highlighted: " .. tostring(list[1] and list[1].text))
        h.shot("11-highlighted")
        reader.highlight:deleteHighlight(1); h.idle()
        h.hold(b.x + b.w / 2, b.y + b.h / 2); h.idle(40)
        is("sheltered", "a held word")
        to("stop", "sheltered cliff")
        h.tap("select_note"); h.idle()
        h.type("Green"); h.type("\n"); h.idle()
        h.assert(list[1].text == "sheltered cliff" and list[1].note == "Green", "noted: " .. tostring(list[1].text))
        reader.highlight:deleteHighlight(1); h.idle()

        -- Asleep in the middle of a drag: nothing stays behind.
        select(a.x + 5, a.y + a.h / 2, b.x + 5, b.y + b.h / 2)
        to("stop", "hidden", 0.2, true)
        router.current():close(); h.idle()
        h.assert(detector.PAN_THRESHOLD == own and screen() == nil, "closed in a drag: " .. h.stack())
        feed(10, 10, -1); h.wait(0.3)

        -- A PDF: word by word.
        reader:onHome(); h.idle(40)
        require("kandle/library").open(h.books_dir .. "/fieldnotes.pdf"); h.idle(40)
        reader = h.assert(h.reader(), "no PDF: " .. h.stack())
        local lines = reader.document:getTextBoxes(1)
        local function place(word)
            local r = reader.view:pageToScreenTransform(1, Geom:new{ x = word.x0, y = word.y0, w = word.x1 - word.x0, h = word.y1 - word.y0 })
            return r.x + r.w / 2, r.y + r.h / 2
        end
        local line = lines[2]
        h.assert(#line >= 4, "a short line in the PDF")
        local x1, y1 = place(line[2]); local x2, y2 = place(line[3])
        select(x1, y1, x2, y2)
        is(line[2].word .. " " .. line[3].word, "PDF")
        h.shot("12-pdf")
        local fx, fy = place(line[1])
        drag("start", fx, fy)
        fx, fy = place(line[4])
        drag("stop", fx, fy, 0.2, true)
        h.idle(); h.shot("13-pdf-drag")
        feed(fx, fy, -1); h.wait(0.4); h.idle()
        is(line[1].word .. " " .. line[2].word .. " " .. line[3].word .. " " .. line[4].word, "PDF, both ends")
        h.tap("select_highlight"); h.idle()
        h.assert(#reader.annotation.annotations == 1
                 and reader.annotation.annotations[1].text == line[1].word .. " " .. line[2].word .. " " .. line[3].word .. " " .. line[4].word,
                 "PDF highlight")
        h.shot("14-pdf-highlighted")
    end,
}
