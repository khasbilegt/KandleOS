-- books: moby fieldnotes
-- Highlights and notes on words that are highlighted already (one highlight, no note lost), a tap where two
-- highlights overlap, a long note scrolled while it is edited, and a finger still down when the book closes.
return {
    run = function(h)
        local Screen = require("device").screen
        local Geom = require("ui/geometry")
        local Event = require("ui/event")
        local router = require("kandle/router")
        local reader
        local function open_book(name)
            require("apps/reader/readerui"):showReader(h.book(name)); h.wait(3); h.idle(60)
            reader = h.reader()
        end
        local function annotations() return reader.annotation.annotations end
        local function screen() local top = router.current(); return top and top.kandle_screen end
        local function at(name, what)
            h.assert(screen() == name, ("%s: %s instead of %s (%s)"):format(what, tostring(screen()), tostring(name), h.stack()))
        end
        --- The middle of a word on the screen; nth: which of them, from the top.
        local function centre(word, nth)
            local n = 0
            for _, it in ipairs(reader.document:findAllText(word, true, 1, 5000, false, 0x10FF) or {}) do
                local b = reader.document:getScreenBoxesFromPositions(it.start, it["end"], true)
                if b and b[1] and b[1].y >= 0 and b[1].y + b[1].h <= Screen:getHeight() and b[1].w > 0 then
                    n = n + 1
                    if n == (nth or 1) then return math.floor(b[1].x + b[1].w / 2), math.floor(b[1].y + b[1].h / 2) end
                end
            end
            error("not on the screen: " .. word)
        end
        local function hold(x, y) h.hold(x, y); h.idle(); at("selection_bar", "held") end
        local function write(text)
            at("reader_note", "a note")
            router.current().field:setText(text)
            router.current():save(); h.idle()
            at(nil, "saved")
        end

        open_book("moby")
        local hit = reader.document:findAllText("Call me Ishmael", true, 1, 5, false, 0x00FF)[1]
        reader:handleEvent(Event:new("GotoXPointer", hit.start)); h.idle(60)

        -- The same word twice: one highlight.
        hold(centre("Ishmael")); h.tap("select_highlight"); h.idle()
        h.assert(#annotations() == 1, "not highlighted")
        hold(centre("Ishmael")); h.tap("select_highlight"); h.idle()
        at(nil, "highlighted again")
        h.assert(#annotations() == 1 and not reader.highlight.selected_text, "a second highlight")

        -- A note goes on the highlight that is there, and is found by a tap.
        hold(centre("Ishmael")); h.tap("select_note"); h.wait(1)
        write("my own note")
        h.assert(#annotations() == 1 and annotations()[1].note == "my own note", "the note is not on the highlight")
        h.tap(centre("Ishmael")); h.idle()
        at("reader_note_view", "the noted word")
        h.tap("note_close"); h.idle()
        -- Note again: the one there is, to go on with. Cancel and Highlight leave it.
        hold(centre("Ishmael")); h.tap("select_note"); h.wait(1)
        h.assert(router.current().field:getText() == "my own note", "not the note that is there")
        h.tap("note_cancel"); h.idle()
        hold(centre("Ishmael")); h.tap("select_highlight"); h.idle()
        h.assert(#annotations() == 1 and annotations()[1].note == "my own note", "the note went")
        h.shot("1-one-highlight")

        -- A longer highlight over it, without a note: a tap on both opens the note.
        local x1, y1 = centre("Call")
        local x2, y2 = centre("Ishmael")
        h.gesture("hold", x1, y1); h.gesture("hold_pan", x2, y2); h.gesture("hold_release", x2, y2); h.idle()
        at("selection_bar", "three words")
        h.tap("select_highlight"); h.idle()
        h.assert(#annotations() == 2, "other words are another highlight: " .. #annotations())
        h.tap(centre("Ishmael")); h.idle()
        at("reader_note_view", "two highlights, one with a note")
        h.tap("note_close"); h.idle()
        while #annotations() > 0 do reader.highlight:deleteHighlight(1) end

        -- A long note moves under a finger, keeps every word, and shows no marks for bold in Bookmarks.
        local long = "**First** line. " .. ("Words of a long note, one after another. "):rep(20) .. "\n\nThe end."
        hold(centre("Ishmael")); h.tap("select_note"); h.wait(1)
        write(long)
        h.tap(centre("Ishmael")); h.idle()
        h.tap("note_edit"); h.wait(1.5)
        local field = router.current().field
        local box = function() return field.input.text_widget.virtual_line_num end
        local d = field.tap.dimen
        local function swipe(where) h.swipe(where, math.floor(d.x + d.w / 2), math.floor(d.y + d.h / 2)); h.idle() end
        swipe("south"); swipe("south")
        for _ = 1, 10 do swipe("south") end
        h.assert(box() == 1, "not at the top: " .. box())
        h.shot("2-note-top")
        swipe("north")
        h.assert(box() == 4, "three lines on: " .. box())
        h.shot("3-note-scrolled")
        swipe("south")
        h.assert(box() == 1, "not back: " .. box())
        at("reader_note", "after swipes")
        for _ = 1, 10 do swipe("north") end
        h.shot("4-note-end")
        router.current():save(); h.idle()
        h.assert(annotations()[1].note == long, "scrolling changed the note")
        router.open("reader_bookmarks"); h.idle()
        h.shot("5-bookmarks")
        router.back(); h.idle()

        -- A finger that stays in the corner while the book closes.
        local drag = require("kandle/selection_drag")
        local highlighter = reader.highlight
        h.hold(centre("Ishmael")); h.idle()
        highlighter.kandle_out = true
        highlighter.hold_pos = highlighter.hold_pos or Geom:new{ x = 1, y = 1 }
        drag.moved(highlighter, { x = Screen:getWidth() - 5, y = Screen:getHeight() - 5 }, function() end)
        h.assert(highlighter.kandle_stay, "the corner is not waited for")
        reader:onHome(); h.wait(2); h.idle(60)
        h.assert(not highlighter.kandle_stay, "still waiting for a closed book")

        -- A PDF: the same word twice is one highlight, the same letters elsewhere another.
        open_book("fieldnotes")
        local words = {}
        for _, line in ipairs(reader.document:getTextBoxes(1)) do
            for _, word in ipairs(line) do if #word.word > 3 then words[#words + 1] = word end end
        end
        local function on(word)
            local r = reader.view:pageToScreenTransform(1,
                Geom:new{ x = word.x0, y = word.y0, w = word.x1 - word.x0, h = word.y1 - word.y0 })
            return math.floor(r.x + r.w / 2), math.floor(r.y + r.h / 2)
        end
        local first = words[1]
        hold(on(first)); h.tap("select_highlight"); h.idle()
        hold(on(first)); h.tap("select_note"); h.wait(1)
        write("pdf note")
        h.assert(#annotations() == 1 and annotations()[1].note == "pdf note", "PDF: " .. #annotations())
        hold(on(words[#words])); h.tap("select_highlight"); h.idle()
        h.assert(#annotations() == 2, "another PDF word: " .. #annotations())
        h.shot("6-pdf")
    end,
}
