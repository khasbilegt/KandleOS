-- books: dune fieldnotes
-- Selecting text over a book, under the supervisor's environment: the bar, Highlight, the bar over a
-- highlight, Note (new, edit, cancel), the note's sheet over a highlight that has one, a word held. What the
-- AI's keys open is pp_ai's. All of it by default; --env KANDLE_CASE=note runs only the note's sheet, =flow all
-- but that; run it
-- also with --size 1264x1680. Compare 30-note-short and 31-note-long with design/png/ai/AiNote and AiNoteLong.
local ffi = require("ffi")
pcall(ffi.cdef, "int setenv(const char *, const char *, int);")

--- The note's sheet by itself. The highlight is the drawings' sentence, low on the page.
local function note_cases(h, reader, note_view, off, select, screen)
    local Event = require("ui/event")
    local Device = require("device")
    local Screen = Device.screen
    local router, theme = require("kandle/router"), require("kandle/theme")

    local SHORT = "The calm inside. Compare what the keeper of the well says about shade."
    local DRAWN = "The page has just shown that the desert hides its true shape under a soft surface. Now it asks you to "
        .. "see the same in yourself: a small place of shade, with open and unknown sand on every side.\nA sietch is "
        .. "where the Fremen live and store their water. Calling it \226\128\156hidden\226\128\157 says two things at once: it is "
        .. "safe, and it is hard to find. The calm is real, but it is small, and you have to know the way back to "
        .. "it.\n\nThe weather of a life half understood is not named. It is whatever you sense in yourself and do "
        .. "not look at for long."
    local LONG = "Why a sietch?\n\n**" .. DRAWN .. "**\n" .. DRAWN .. "\n" .. DRAWN
    local MONGOLIAN = "\208\173\208\189\209\141 \211\169\208\179\211\169\209\129\208\187\210\175\210\175\209\128 "
        .. "\208\188\208\176\208\189\208\176\208\185 \208\180\208\190\209\130\208\190\209\128\208\187\208\190\208\189 "
        .. "\208\187 \208\180\208\176\208\187\208\176\208\185\208\189 \209\130\209\131\209\133\208\176\208\185 "
        .. "\209\143\209\128\209\140\208\182 \208\177\208\176\208\185\208\189\208\176.\n"
        .. "\211\168\208\188\208\189\211\169\209\133 \208\188\211\169\209\128\210\175\210\175\208\180 \209\130\210\175\210\175\208\189\208\184\208\185 "
        .. "\209\133\209\141\208\187\209\129\209\141\208\189\209\141\209\141\209\128 \208\176\208\188\208\179\208\176\208\187\208\176\208\189 "
        .. "\208\176\209\128\208\176\208\187 \208\177\208\190\208\187 \208\180\208\190\209\130\208\190\209\128 \209\133\209\131\208\178\209\140\208\180 "
        .. "\208\177\208\184\208\185."
    local WORD = "Begin " .. ("supercalifragilistic"):rep(12) .. " end."

    local function annotations() return reader.annotation.annotations end
    local function show(words)
        local found = reader.document:findAllText(words, true, 1, 5, false, 0x00FF)
        h.assert(found and found[1], "not in the book: " .. words)
        return found[1]
    end
    --- What the sheets hear when the Kindle goes to sleep.
    local function sleep()
        require("ui/uimanager"):broadcastEvent(Event:new("Suspend")); h.idle(40)
    end
    --- The middle of a word that is on the screen, scrolled or not.
    local function centre(word)
        for _, item in ipairs(reader.document:findAllText(word, true, 1, 2000, false, 0x10FF) or {}) do
            local b = reader.document:getScreenBoxesFromPositions(item.start, item["end"], true)
            if b and b[1] and b[1].y >= 0 and b[1].y + b[1].h <= Screen:getHeight() and b[1].w > 0 then
                return math.floor(b[1].x + b[1].w / 2), math.floor(b[1].y + b[1].h / 2)
            end
        end
        error("not on the screen: " .. word)
    end
    --- Highlights from the first word to the last, as they lie on the page now.
    local function highlight(first, last)
        local x1, y1 = centre(first)
        local x2, y2 = centre(last)
        select(x1, y1, x2, y2)
        h.tap("select_highlight"); h.idle()
        h.assert(#annotations() == 1, "not highlighted: " .. h.stack())
    end
    local function open(note, what, dock)
        annotations()[1].note = note
        h.tap(centre("sietch")); h.idle()
        return note_view(what, dock)
    end

    -- As drawn, the sentence low on the screen: scrolled, so that the page can start where the drawing does.
    reader:handleEvent(Event:new("SetViewMode", "scroll")); h.idle(40)
    reader:handleEvent(Event:new("GotoXPointer", show("smallest of its").start)); h.idle(40)
    reader.rolling:_gotoPos(reader.document:getCurrentPos() - math.floor(Screen:getHeight() * 0.36)); h.idle(40)
    highlight("restless", "sietch")
    h.shot("30-the-page")
    local view = open(SHORT, "short", "top")
    h.assert(#view.pages == 1 and #view.pages[1] == 2, "short: " .. #view.pages[1] .. " lines")
    h.shot("30-note-short")
    off()
    h.assert(screen() == nil and annotations()[1].note == SHORT, "tap outside: " .. h.stack())

    -- The question comes at the bottom, over the page: its ground cuts no line either.
    open(SHORT, "short, asked", "top")
    h.tap("note_remove"); h.idle()
    h.assert(screen() == "reader_bookmark_remove", "no question: " .. h.stack())
    local ground = router.current().areas[1].dimen.y
    for _, l in ipairs(require("kandle/ui/page_lines").get(reader)) do
        h.assert(ground <= l.top + 3 or ground >= l.bottom - 3,
                 ("the question at %d cuts the line %d-%d"):format(ground, l.top, l.bottom))
    end
    h.shot("30b-remove-top")
    h.tap("remove_cancel"); h.idle()
    off()

    view = open(DRAWN, "the drawn note", "top")
    h.shot("31-note-long")
    off()

    view = open(LONG, "several pages", "top")
    h.assert(#view.pages > 1, "one page only")
    local height = view.areas[1].dimen.h
    local refreshes = h.watchRefreshes()
    h.shot("32-pages-1")
    for page = 2, #view.pages do
        h.tap("page_next"); h.idle()
        h.assert(view.page == page and view.areas[1].dimen.h == height, "page " .. page)
        note_view("page " .. page, "top")
    end
    h.shot("33-pages-last")
    for _, refresh in ipairs(refreshes) do h.assert(not refresh.whole, "a page turn refreshed everything") end
    h.tap("page_prev"); h.idle()
    h.assert(view.page == #view.pages - 1, "back a page")
    local shown = {}
    for _, page in ipairs(view.pages) do
        for _, line in ipairs(page) do shown[#shown + 1] = line.text end
    end
    h.assert(not table.concat(shown, " "):find("*", 1, true), "the marks for bold are shown")
    -- Swipes leave the sheet and the page under it alone.
    local at = reader:getCurrentPage()
    h.swipe("west"); h.idle()
    h.assert(screen() == "reader_note_view" and reader:getCurrentPage() == at, "a swipe: " .. h.stack())
    h.tap("note_close"); h.idle()

    view = open(WORD, "one long word", "top")
    h.assert(#view.pages[1] > 3, "the word was not cut into lines")
    h.shot("34-long-word")
    off()
    view = open(MONGOLIAN, "Mongolian", "top")
    h.shot("35-mongolian")
    off()

    -- Sleep closes the sheet, and the question on it.
    open(SHORT, "before sleep")
    sleep()
    h.assert(screen() == nil, "open after sleep: " .. h.stack())
    open(SHORT, "before sleep, asked")
    h.tap("note_remove"); h.idle()
    sleep()
    h.assert(screen() == nil and #annotations() == 1, "asked after sleep: " .. h.stack())

    -- Its sheet cannot be built: the bar, which never removes a note unasked.
    local build = require("kandle/ui/text_sheet").pages_of
    require("kandle/ui/text_sheet").pages_of = function() error("no sheet today") end
    annotations()[1].note = SHORT
    h.tap(centre("sietch")); h.idle()
    h.assert(screen() == "selection_bar" and h.find("highlight_note") and h.find("highlight_remove"),
             "no bar in its place: " .. h.stack())
    h.shot("37-fallback")
    h.tap("highlight_remove"); h.idle()
    h.assert(screen() == "reader_bookmark_remove" and #annotations() == 1, "removed unasked: " .. h.stack())
    h.tap("remove_cancel"); h.idle()
    h.tap(centre("sietch")); h.idle()
    h.tap("highlight_note"); h.idle()
    h.assert(screen() == "reader_note" and router.current().field:getText() == SHORT, "no edit in its place")
    h.tap("note_cancel"); h.idle()
    require("kandle/ui/text_sheet").pages_of = build

    -- A highlight at the top of the page: the sheet goes to the bottom.
    reader.highlight:deleteHighlight(1); h.idle()
    reader:handleEvent(Event:new("GotoXPointer", show("hidden sietch").start)); h.idle()
    local x, y = Screen:getWidth() * 0.3, Screen:getHeight() * 0.07
    select(x, y, Screen:getWidth() * 0.7, y)
    h.tap("select_highlight"); h.idle()
    h.assert(#annotations() == 1, "no highlight at the top")
    h.shot("38-the-page")
    local function tap_highlight()
        local boxes = reader.document:getScreenBoxesFromPositions(annotations()[1].pos0, annotations()[1].pos1, true)
        h.tap(boxes[1].x + boxes[1].w / 2, boxes[1].y + boxes[1].h / 2); h.idle()
    end
    local function open_top(note, what)
        annotations()[1].note = note
        tap_highlight()
        return note_view(what, "bottom")
    end
    open_top(SHORT, "at the top")
    h.shot("38-highlight-top")
    off()
    view = open_top(LONG, "at the top, long")
    h.shot("39-highlight-top-long")
    h.tap("page_next"); h.idle()
    h.assert(view.page == 2, "no second page at the bottom")
    h.tap("note_remove"); h.idle()
    h.shot("39b-remove-bottom")
    h.assert(router.current().areas[1].dimen.y <= view.areas[1].dimen.y, "the question leaves the note's sheet half")
    h.tap("remove_cancel"); h.idle()

    -- A turned screen closes it; on the turned page it opens and fits.
    -- (As the other sheets are told of it.)
    h.assert(screen() == "reader_note_view")
    h.tap("note_remove"); h.idle()
    h.assert(screen() == "reader_bookmark_remove", "no question: " .. h.stack())
    view:onSetDimensions(); h.idle()
    h.assert(screen() == nil and #annotations() == 1, "open on a turned screen: " .. h.stack())
    reader:handleEvent(Event:new("SetRotationMode", Screen.DEVICE_ROTATED_CLOCKWISE)); h.idle(40)
    h.assert(Screen:getWidth() > Screen:getHeight(), "not turned")
    reader:handleEvent(Event:new("GotoXPointer", annotations()[1].pos0)); h.idle(40)
    h.shot("40-the-page")
    annotations()[1].note = SHORT
    tap_highlight()
    note_view("landscape")
    h.shot("40-landscape")
    off()
    annotations()[1].note = LONG
    tap_highlight()
    view = note_view("landscape, long")
    h.shot("41-landscape-long")
    h.tap("page_next"); h.idle()
    h.assert(view.page == 2, "no second page in landscape")
    h.tap("note_remove"); h.idle()
    h.shot("41b-landscape-remove")
    h.tap("remove_yes"); h.idle()
    h.assert(screen() == nil and #annotations() == 0, "not removed in landscape: " .. h.stack())
    -- After a turn, or a theme, KOReader may open the book again, a while later.
    local function reopened()
        h.wait(6); h.idle(40)
        reader = h.assert(h.reader(), "no book: " .. h.stack())
    end
    h.reader():handleEvent(Event:new("SetRotationMode", Screen.DEVICE_ROTATED_UPRIGHT))
    reopened()

    -- What the AI's sheets are given: the book's search, and a note saved from an answer is read here.
    reader:handleEvent(Event:new("GotoXPointer", show("smallest of its").start)); h.idle()
    local store = require("kandle/ai/store")
    local enabled = store.enabled
    store.enabled = function() return true end
    local session
    local open_route = router.open
    router.open = function(name, params)
        if name == "reader_ai" then session = params.session; return true end
        return open_route(name, params)
    end
    local x1, y1 = centre("restless")
    local x2, y2 = centre("sietch")
    select(x1, y1, x2, y2)
    h.tap("select_explain"); h.idle()
    router.open = open_route
    h.assert(session and session.search, "no search in the session")
    local hits = session.search("sietch")
    h.assert(hits.total >= 1 and hits.places[#hits.places].match == "sietch", "not the book's search")
    session.save("Is it real?\n\nYes. **Sietch** is a word of the book.")
    h.idle()
    store.enabled = enabled
    h.assert(#annotations() == 1, "the answer was not saved")
    h.tap(centre("sietch")); h.idle()
    view = note_view("a note saved from an answer")
    h.assert(#view.pages[1] == 2 and view.pages[1][2].indent > 0, "not two paragraphs")
    h.shot("42-saved-answer")
    h.tap("note_remove"); h.idle()
    h.tap("remove_yes"); h.idle()
    -- The themes last.
    reopened()
    reader:handleEvent(Event:new("GotoXPointer", show("smallest of its").start)); h.idle(40)
    local x1, y1 = centre("restless")
    local x2, y2 = centre("sietch")
    select(x1, y1, x2, y2)
    h.tap("select_highlight"); h.idle()
    theme.set("night"); h.idle()
    annotations()[1].note = LONG
    h.tap(centre("sietch")); h.idle()
    note_view("night")
    h.shot("36-night")
    h.tap("note_remove"); h.idle()
    h.shot("36b-night-remove")
    h.tap("remove_cancel"); h.idle()
    off()
    theme.set("large"); h.idle()
    annotations()[1].note = SHORT
    h.tap(centre("sietch")); h.idle()
    note_view("large")
    h.shot("36c-large")
    off()
    theme.set("paper"); h.idle()

    h.assert(not io.open("/out/kandleos.action", "r"), "something asked the supervisor")
end

return {
    setup = function(h)
        ffi.C.setenv("KANDLEOS_SUPERVISED", "1", 1)
        ffi.C.setenv("KANDLEOS_RUN_DIR", "/out", 1)
        -- Else KOReader opens the book again by itself a while after a turn or a theme, under the run's feet.
        G_reader_settings:saveSetting("cre_partial_rerendering", false)
        h.seed("dune", { percent = 0.4, ago = 60 })
    end,
    run = function(h)
        local UIManager = require("ui/uimanager")
        local Event = require("ui/event")
        local Geom = require("ui/geometry")
        local Screen = require("device").screen
        local router = require("kandle/router")
        local W, H = Screen:getWidth(), Screen:getHeight()
        local function screen() return router.current() and router.current().kandle_screen end

        h.wait(4); h.idle(40)
        require("kandle/library").open(h.books_dir .. "/dune.epub"); h.idle(40)
        local reader = h.assert(h.reader(), "did not open: " .. h.stack())
        local found = reader.document:findAllText("hidden sietch", true, 1, 5, false, 0x00FF)
        h.assert(found and found[1], "no sample passage")
        reader:handleEvent(Event:new("GotoXPointer", found[1].start)); h.idle()

        local function boxes(word)
            local out = {}
            for _, item in ipairs(reader.document:findAllText(word, true, 1, 2000, false, 0x10FF) or {}) do
                if reader.document:getPageFromXPointer(item.start) == reader:getCurrentPage() then
                    local b = reader.document:getScreenBoxesFromPositions(item.start, item["end"], true)
                    if b and b[1] then out[#out + 1] = b[1] end
                end
            end
            return out
        end
        local function centre(word)
            local b = h.assert(boxes(word)[1], "not on the page: " .. word)
            return math.floor(b.x + b.w / 2), math.floor(b.y + b.h / 2)
        end
        local function gesture(ges, x, y)
            UIManager:sendEvent(Event:new("Gesture", { ges = ges, time = require("ui/time").now(),
                pos = Geom:new{ x = x, y = y, w = 0, h = 0 } }))
            UIManager:forceRePaint()
            h.wait(0.4)
        end
        local function select(from_x, from_y, to_x, to_y)
            gesture("hold", from_x, from_y)
            gesture("hold_pan", to_x, to_y)
            gesture("hold_release", to_x, to_y)
            h.idle()
        end
        local function selection()
            local x1, y1 = centre("restless")
            local x2, y2 = centre("sietch")
            select(x1, y1, x2, y2)
        end
        local function annotations() return reader.annotation.annotations end
        -- A compact pill: centred, narrower than the page, its ground clear of the words.
        local function pill(what, words)
            local ground = router.current().ground
            h.assert(ground.w < W * 0.9 and math.abs(ground.x + ground.w / 2 - W / 2) <= 2,
                     ("%s: not a centred pill, x %d w %d"):format(what, ground.x, ground.w))
            for _, word in ipairs(words) do
                for _, b in ipairs(boxes(word)) do
                    h.assert(ground.y + ground.h <= b.y + 3 or ground.y >= b.y + b.h - 3,
                             what .. ": the pill covers " .. word)
                end
            end
        end

        local units = require("kandle/units")
        --- A point of the page the sheet does not cover.
        local function outside()
            local area = router.current().areas[1]
            return math.floor(W / 2), area.dock == "top" and math.floor((area.dimen.h + H) / 2)
                or math.floor(area.dimen.y / 2)
        end
        local function off() h.tap(outside()); h.idle() end

        --- The note's sheet: its ground between two lines of the page, the highlight clear of it unless it is
        --- as tall as a long note's, its keys the gap off its end.
        local function note_view(what, dock)
            h.assert(screen() == "reader_note_view", what .. ": no note sheet: " .. h.stack())
            local view = router.current()
            local area = view.areas[1]
            local sw, sh = Screen:getWidth(), Screen:getHeight()
            h.assert(not dock or area.dock == dock, what .. ": docked " .. area.dock)
            -- The design's screen is 600 by 800; a turned one is low, and the sheet may then be all of it.
            h.assert(sw > sh or area.dimen.h <= 0.8 * sh + 2, what .. ": too tall " .. area.dimen.h)
            local edge = area.dock == "top" and area.dimen.h or area.dimen.y
            for _, l in ipairs(require("kandle/ui/page_lines").get(h.reader())) do
                h.assert(edge <= l.top + 3 or edge >= l.bottom - 3,
                         ("%s: the ground at %d cuts the line %d-%d"):format(what, edge, l.top, l.bottom))
            end
            for _, id in ipairs({ "note_edit", "note_remove", "note_close" }) do
                local k = h.assert(h.find(id), what .. ": no " .. id).dimen
                h.assert(k.y >= area.dimen.y and k.y + k.h <= area.dimen.y + area.dimen.h - units.u(27),
                         what .. ": " .. id .. " off the sheet")
            end
            h.assert(h.find("note_edit").dimen.x < h.find("note_remove").dimen.x
                     and h.find("note_remove").dimen.x < h.find("note_close").dimen.x, what .. ": the keys' order")
            h.assert((h.find("page_next") ~= nil) == (#view.pages > 1), what .. ": pager")
            return view
        end

        local case = os.getenv("KANDLE_CASE")
        if case == "note" then return note_cases(h, reader, note_view, off, select, screen) end

        h.shot("0-page")
        selection()
        h.assert(screen() == "selection_bar", "no bar: " .. h.stack())
        local function five(what)
            for _, id in ipairs({ "explain", "translate", "ask", "highlight", "note" }) do
                h.assert(screen() == "selection_bar" and h.find("select_" .. id), what .. ": no " .. id .. ": " .. h.stack())
            end
            h.assert(not h.find("select_define"), what .. ": Define")
        end
        five("a phrase")
        h.shot("1-select")
        pill("selection", { "restless", "sietch" })
        h.assert(math.abs(h.find("select_note").dimen.h - require("kandle/units").u(45)) <= 1, "not the highlight's look")
        h.tap(W / 2, H - 20); h.idle()
        h.assert(screen() == nil and not reader.highlight.selected_text, "tap outside: " .. h.stack())
        h.shot("2-dismissed")

        -- Near the top the bar goes below the words.
        select(W * 0.3, H * 0.06, W * 0.7, H * 0.09)
        h.shot("3-select-top")
        h.tap(W / 2, H - 20); h.idle()

        selection()
        h.tap("select_highlight"); h.idle()
        h.assert(screen() == nil and #annotations() == 1, "not highlighted: " .. h.stack())
        h.assert(annotations()[1].drawer == "underscore", "not underlined")
        h.shot("4-highlighted")
        h.tap(centre("sietch")); h.idle()
        h.assert(screen() == "selection_bar" and h.find("highlight_remove"), "no bar on a highlight: " .. h.stack())
        h.shot("5-on-highlight")
        pill("highlight", { "restless", "sietch" })

        h.tap("highlight_note"); h.idle()
        h.assert(screen() == "reader_note", "no note sheet: " .. h.stack())
        h.assert(router.current().field:keyboardVisible(), "no keyboard")
        h.shot("6-note-empty")
        h.assert(not h.find("note_save"), "two Save keys")
        local area = router.current().areas[1]
        local lines = require("kandle/ui/page_lines").get(reader)
        h.assert(#lines > 0, "no lines on the page")
        for _, l in ipairs(lines) do
            h.assert(area.dimen.y <= l.top + 3 or area.dimen.y >= l.bottom - 3,
                     ("the note ground at %d cuts the line %d-%d"):format(area.dimen.y, l.top, l.bottom))
        end
        h.type("The calm inside")
        h.shot("7-note-typed")
        -- A tap on the page puts the keyboard away: then, and only then, Save is on the sheet.
        h.tap(W / 2, math.floor(H * 0.1)); h.idle()
        h.assert(screen() == "reader_note" and h.find("note_save"), "no Save without the keyboard: " .. h.stack())
        h.shot("7b-note-no-keyboard")
        h.tap("note_field"); h.idle()
        h.assert(not h.find("note_save"), "two Save keys")
        h.tap(W / 2, math.floor(H * 0.1)); h.idle()
        h.tap("note_save"); h.idle()
        h.assert(screen() == nil and annotations()[1].note == "The calm inside", "not saved: " .. tostring(annotations()[1].note))
        h.shot("8-noted")
        -- A highlight with a note opens the note, not the bar.
        h.tap(centre("sietch")); h.idle()
        note_view("noted")
        h.shot("9-note-view")
        h.tap("note_remove"); h.idle()
        h.assert(screen() == "reader_bookmark_remove" and #annotations() == 1, "a note went in one tap")
        h.shot("9b-remove-with-note")
        h.tap("remove_cancel"); h.idle()
        note_view("kept")
        h.assert(#annotations() == 1 and annotations()[1].note == "The calm inside", "Cancel removed")
        -- A tap beside the question puts only the question away.
        h.tap("note_remove"); h.idle()
        h.tap(W / 2, 5); h.idle()
        h.assert(screen() == "reader_note_view" and #annotations() == 1, "beside the question: " .. h.stack())
        h.tap("note_close"); h.idle()
        h.assert(screen() == nil and #annotations() == 1, "Close: " .. h.stack())
        h.tap(centre("sietch")); h.idle()
        off()
        h.assert(screen() == nil and #annotations() == 1, "tap outside: " .. h.stack())

        h.tap(centre("sietch")); h.idle()
        h.tap("note_edit"); h.idle()
        h.assert(screen() == "reader_note" and router.current().field:getText() == "The calm inside",
                 "not the note to edit: " .. h.stack())
        h.shot("9c-note-edit")
        h.type(" and more")
        h.tap("note_cancel"); h.idle()
        h.assert(screen() == nil and annotations()[1].note == "The calm inside", "Cancel wrote")
        h.tap(centre("sietch")); h.idle()
        h.tap("note_edit"); h.idle()
        h.type(" and more")
        h.type("\n"); h.idle()
        h.assert(screen() == nil and annotations()[1].note == "The calm inside and more", "not edited")
        -- An empty text removes the note and leaves the highlight, with nothing open.
        h.tap(centre("sietch")); h.idle()
        h.tap("note_edit"); h.idle()
        router.current().field.input:setText("")
        h.type("\n"); h.idle()
        h.assert(screen() == nil and #annotations() == 1 and annotations()[1].note == nil,
                 "the empty note: " .. h.stack())
        h.tap(centre("sietch")); h.idle()
        h.assert(screen() == "selection_bar" and h.find("highlight_note") and h.find("highlight_remove"),
                 "no bar once the note is gone: " .. h.stack())
        h.tap("highlight_note"); h.idle()
        h.type("Again")
        h.type("\n"); h.idle()
        h.tap(centre("sietch")); h.idle()
        h.tap("note_remove"); h.idle()
        h.tap("remove_yes"); h.idle()
        h.assert(#annotations() == 0 and screen() == nil, "not removed: " .. h.stack())
        h.shot("10-removed")

        -- One word dragged over: the same five.
        local wx, wy = centre("sheltered")
        select(wx, wy, wx + 2, wy)
        five("one word")
        h.shot("10b-select-word")
        h.tap(W / 2, H - 20); h.idle()

        -- One look for every bar: the icon beside the word, in one row, two lines of type high. With the AI's
        -- actions to come it takes the width of the text; words too long for that stack.
        local function bar_of(name, labels, height)
            local list = {}
            for i, icon in ipairs({ "explain", "translate", "ask", "highlight", "note" }) do
                list[i] = { id = "try_" .. icon, icon = icon, label = labels[i], run = function(bar) bar:close() end }
            end
            router.open("selection_bar", { reader = reader, boxes = boxes("sietch"), actions = list }); h.idle()
            local first, last = h.find("try_explain").dimen, h.find("try_note").dimen
            h.assert(first.y == last.y and math.abs(first.h - units.u(height)) <= 1, name .. ": not one row of " .. height)
            h.assert(height ~= 45 or math.abs(last.x + last.w - first.x - units.u(501)) <= 3, name .. ": not the text's width")
            h.assert(math.abs(router.current().ground.h - units.u(64)) <= units.u(33), name .. ": ground")
            pill(name, { "sietch" })
            h.shot(name)
            h.tap("try_ask"); h.idle()
            h.assert(screen() == nil, name .. ": still open")
        end
        bar_of("10c-five", { "Explain", "Translate", "Ask", "Highlight", "Note" }, 45)
        bar_of("10d-five-long", { "Тайлбарлах", "Орчуулах", "Асуух", "Тодруулах", "Тэмдэглэл" }, 57)

        -- A new note: nothing is written until Save.
        selection()
        h.tap("select_note"); h.idle()
        h.shot("11-note-new")
        h.tap("note_cancel"); h.idle()
        h.assert(#annotations() == 0 and not reader.highlight.selected_text, "Cancel left something")
        selection()
        h.tap("select_note"); h.idle()
        h.type("A longer note, long enough to need a second and perhaps a third line of the field before it ends.")
        h.shot("12-note-long")
        h.type("\n"); h.idle()
        h.assert(#annotations() == 1 and annotations()[1].note:match("^A longer note"), "new note not saved")
        local words = annotations()[1].text
        h.assert(words:match("^restless") and words:match("sietch,$"), "the note marks: " .. words)
        h.shot("13-note-saved")
        reader.highlight:deleteHighlight(1); h.idle()

        -- A word held: the pill around it, no dictionary; Highlight and Note keep the word.
        h.hold(centre("hidden")); h.idle(40)
        five("a held word")
        h.shot("14-word")
        pill("a held word", { "hidden" })
        h.tap("select_highlight"); h.idle()
        h.assert(#annotations() == 1 and annotations()[1].text == "hidden", "the word: " .. h.stack())
        h.shot("15-word-highlighted")
        reader.highlight:deleteHighlight(1); h.idle()
        h.hold(centre("desert")); h.idle(40)
        h.tap("select_note"); h.idle()
        h.type("Dry water")
        h.type("\n"); h.idle()
        h.assert(#annotations() == 1 and annotations()[1].text == "desert" and annotations()[1].note == "Dry water",
                 "no note on a word")
        reader.highlight:deleteHighlight(1); h.idle()

        -- A word low on a full page: the pill goes above it.
        reader:handleEvent(Event:new("GotoViewRel", 1)); h.idle(40)
        h.hold(W * 0.5, H * 0.8); h.idle(40)
        five("a word low down")
        h.shot("16-word-low")
        h.tap(W / 2, H * 0.1); h.idle()
        h.assert(screen() == nil and not reader.highlight.selected_text, "tap outside: " .. h.stack())

        -- A PDF keeps its own coordinates: the same bar, highlight and removal.
        reader:onHome(); h.idle(40)
        require("kandle/library").open(h.books_dir .. "/fieldnotes.pdf"); h.idle(40)
        reader = h.assert(h.reader(), "no PDF: " .. h.stack())
        local line = reader.document:getTextBoxes(1)[2]
        local function on_screen(word)
            local r = reader.view:pageToScreenTransform(1,
                Geom:new{ x = word.x0, y = word.y0, w = word.x1 - word.x0, h = word.y1 - word.y0 })
            return math.floor(r.x + r.w / 2), math.floor(r.y + r.h / 2)
        end
        local x1, y1 = on_screen(line[1])
        local x2, y2 = on_screen(line[#line])
        select(x1, y1, x2, y2)
        h.assert(screen() == "selection_bar", "no bar on a PDF: " .. h.stack())
        h.shot("19-pdf-select")
        h.tap("select_highlight"); h.idle()
        h.assert(#annotations() == 1, "PDF not highlighted")
        h.tap(x1, y1); h.idle()
        h.assert(screen() == "selection_bar" and h.find("highlight_remove"), "no bar on a PDF highlight: " .. h.stack())
        h.shot("20-pdf-on-highlight")
        -- A note on a PDF highlight: added from the bar, read, edited, removed with its highlight.
        h.tap("highlight_note"); h.idle()
        h.type("From the field")
        h.type("\n"); h.idle()
        h.tap(x1, y1); h.idle()
        note_view("a PDF note", "bottom")
        h.shot("20b-pdf-note")
        h.tap("note_edit"); h.idle()
        h.type(" notes")
        h.type("\n"); h.idle()
        h.assert(screen() == nil and annotations()[1].note == "From the field notes", "PDF note not edited")
        h.tap(x1, y1); h.idle()
        h.tap("note_remove"); h.idle()
        h.tap("remove_yes"); h.idle()
        h.assert(screen() == nil and #annotations() == 0, "PDF note not removed: " .. h.stack())
        h.hold(x1, y1); h.idle(40)
        h.tap("select_highlight"); h.idle()
        h.tap(x1, y1); h.idle()
        h.tap("highlight_remove"); h.idle()
        h.assert(#annotations() == 0, "PDF highlight not removed")
        h.hold(x1, y1); h.idle(40)
        five("a PDF word")
        h.shot("21-pdf-word")
        h.tap("select_highlight"); h.idle()
        h.assert(#annotations() == 1, "PDF word not highlighted")
        h.tap(x1, y1); h.idle()
        h.tap("highlight_remove"); h.idle()
        h.assert(#annotations() == 0, "PDF word highlight not removed")
        h.assert(not io.open("/out/kandleos.action", "r"), "something asked the supervisor")
        if case == "flow" then return end

        -- The note's sheet by itself, on the EPUB again.
        reader:onHome(); h.idle(40)
        require("kandle/library").open(h.books_dir .. "/dune.epub"); h.idle(40)
        reader = h.assert(h.reader(), "did not open again: " .. h.stack())
        h.assert(#annotations() == 0, "the run above left highlights")
        reader:handleEvent(Event:new("GotoXPointer", found[1].start)); h.idle()
        note_cases(h, reader, note_view, off, select, screen)
    end,
}
