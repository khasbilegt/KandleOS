-- books: moby
-- The bar over a book: its rule right under the keys at every type size, the arrow and the bookmark by taps
-- on their edges, and titles from short to far too long, which never touch the keys.
return {
    setup = function(h) h.seed("moby", { percent = 0.4, ago = 60 }) end,
    run = function(h)
        local router = require("kandle/router")
        local units = require("kandle/units")
        local Screen = require("device").screen
        h.wait(4); h.idle(40)
        require("kandle/library").open(h.books_dir .. "/moby.epub"); h.idle(40)
        local reader = h.assert(h.reader(), "did not open: " .. h.stack())
        local found = reader.document:findAllText("insular Tahiti", true, 1, 5, false, 0x00FF)
        reader:handleEvent(require("ui/event"):new("GotoXPointer", found[1].start)); h.idle()
        local night = require("kandle/theme").current().id == "night"
        local function sheet() return router.current() and router.current().kandle_screen == "reader_controls" and router.current() end
        local function toggle() h.tap(Screen:getWidth() / 2, math.floor(Screen:getHeight() * (sheet() and 0.5 or 0.05))); h.wait(0.6) end
        --- The first row, from the top, that is ink all the way across.
        local function rule_y()
            for y = 0, units.u(130) do
                local solid = true
                for x = 0, Screen:getWidth() - 1, 7 do
                    local level = Screen.bb:getPixel(x, y):getColor8().a
                    if (night and 255 - level or level) > 60 then solid = false; break end
                end
                if solid then return y end
            end
        end
        for i, title in ipairs({
            "Emma",
            "The Art of Doing Science and Engineering",
            "The Art of Doing Science and Engineering: Learning to Learn",
            "Agentic Engineering Loops, Harnesses, and the Software Factory (for . .) (Addy Osmani) (z-library.sk, 1lib.sk, z-lib.sk)",
            "Richard_Hamming_Art_of_Doing_Science (z-lib.org)",
            "Путешествие по Северной Монголии и пустыне Гоби с описанием нравов",
        }) do
            reader.doc_props.display_title = title
            toggle()
            h.assert(sheet(), "no controls: " .. h.stack())
            h.assert(rule_y() == units.u(64), "rule at " .. tostring(rule_y()))
            h.shot("title-" .. i)
            toggle()
            h.assert(not sheet(), "still open")
        end
        for _, size in ipairs({ 18, 26, 34, 44 }) do
            reader.font:onSetFontSize(size); h.wait(1.5); h.idle(40)
            toggle()
            h.assert(sheet() and rule_y() == units.u(64), "size " .. size .. ": rule at " .. tostring(rule_y()))
            h.shot("size-" .. size)
            toggle()
        end
        toggle()
        local marked = reader.bookmark:isPageBookmarked()
        h.tap(units.u(555), units.u(60)); h.wait(0.6)
        h.assert(sheet() and reader.bookmark:isPageBookmarked() ~= marked, "the bookmark key's edge does nothing")
        h.shot("marked")
        h.tap(units.u(45), units.u(4)); h.wait(1.5)
        h.assert(not h.reader(), "the arrow's edge does not leave the book: " .. h.stack())
    end,
}
