-- books: dune kubernetes mongol longtitle fieldnotes
-- The reading page in the design (design/png/Select.png, Reader.png): type, margins, foot, bookmark mark,
-- the line shown while a book is prepared, the last page. Times of opening and turning go to the log.
-- KANDLE_CASE=time: only the times.
-- The design's sample page (design/lib/kandle.py).
local SAMPLE = [[<html lang="en"><head><title>Dune</title></head><body><p>No map of it stays true for long. The wind walks the ridges at night and sets them down somewhere else, and by morning even the tall ones have moved. Only the rocks stay.</p><p>Consider how patient the sand is; how it keeps its true shape out of sight, and shows the eye only a soft and golden country where nothing seems to wait. Consider also how still it lies at noon, when the heat stands over the rocks like a held breath, and the smallest of its creatures rests in the shadow of a stone. Consider, once more, that nothing here is wasted; every drop is counted, carried a long way, and given back before the day is done.</p><p>Consider all this; and then think of the cool rooms cut deep into the cliff; consider them both, the heat and the shade; and do you not find something there that you know already? For as this restless desert surrounds the sheltered cliff, so in every traveler there lies one hidden sietch, full of water and quiet voices, but encircled by all the weather of a life half understood. Keep the way to it! The wind will not leave you a second set of footprints.</p></body></html>]]

return {
    run = function(h)
        local UIManager = require("ui/uimanager")
        local ReaderUI = require("apps/reader/readerui")
        local Screen = require("device").screen

        local function ms(from) return math.floor(h.time.to_ms(h.time.now() - from)) end
        local function open(what)
            local from = h.time.now()
            ReaderUI:showReader(h.books_dir .. "/dune.epub")
            for _ = 1, 1200 do
                if ReaderUI.instance then break end
                h.wait(0.02)
            end
            h.assert(ReaderUI.instance, "did not open")
            UIManager:forceRePaint()
            h.log("TIME", what, "open ms", ms(from))
            h.idle(40)
            return ReaderUI.instance
        end
        local function turns(reader, what)
            local total, n = 0, 20
            reader.rolling:onGotoViewRel(30); UIManager:forceRePaint()
            for _ = 1, n do
                local from = h.time.now()
                reader.rolling:onGotoViewRel(1)
                UIManager:forceRePaint()
                total = total + ms(from)
                h.wait(0.1)
            end
            h.log("TIME", what, "page turn mean ms", total / n)
        end

        h.wait(3); h.idle(40)
        local Event = require("ui/event")
        local theme = require("kandle/theme")
        local page = require("kandle/page_foot")
        local refreshes = h.watchRefreshes()
        if os.getenv("KANDLE_CASE") ~= "time" then
            -- The real path: a first opening from the Library, the wait made zero.
            local foot = require("kandle/page_foot")
            local paint, painted = foot.paintWaiting, 0
            foot.PREPARING_AFTER = 0
            foot.paintWaiting = function(line)
                paint(line); painted = painted + 1
                Screen:shot(h.out .. "/0-preparing-cold.png")
            end
            ReaderUI:showReader(h.books_dir .. "/kubernetes.epub")
            for _ = 1, 600 do
                if ReaderUI.instance then break end
                h.wait(0.05)
            end
            h.idle(40)
            foot.paintWaiting, foot.PREPARING_AFTER = paint, 2
            h.assert(painted == 1, "lines painted: " .. painted)
            ReaderUI.instance:onHome(); h.idle(40)
        end
        local function flashes(what)
            for _, r in ipairs(refreshes) do
                h.assert(not (r.whole and (r.mode == "full" or r.mode == "flashui")), what .. ": flashed " .. r.mode)
            end
            for i = #refreshes, 1, -1 do refreshes[i] = nil end
        end
        local reader = open("cold")
        turns(reader, "cold")
        reader:onHome(); h.idle(40)
        reader = open("warm")
        turns(reader, "warm")
        reader:onHome(); h.idle(40)
        if os.getenv("KANDLE_CASE") == "time" then return end

        local function read(file)
            ReaderUI:showReader(file)
            for _ = 1, 600 do
                if ReaderUI.instance then break end
                h.wait(0.05)
            end
            h.idle(40)
            return h.assert(ReaderUI.instance, "did not open " .. file)
        end
        local function close() ReaderUI.instance:onHome(); h.idle(40) end

        local file = h.books_dir .. "/sample.html"
        local f = assert(io.open(file, "w"))
        f:write(SAMPLE); f:close()
        for i = #refreshes, 1, -1 do refreshes[i] = nil end
        reader = read(file)
        flashes("open")
        close()
        flashes("close")
        reader = read(file)
        local document = reader.document
        local cre = require("document/credocument"):engineInit()
        for _, family in ipairs({ "Piazzolla", "Commissioner" }) do
            local path = cre.getFontFaceFilenameAndFaceIndex(family)
            h.assert(path and path:find("kandleos.koplugin/fonts/", 1, true), family .. " is " .. tostring(path))
        end
        h.assert(reader.font.font_face == "Piazzolla", "face " .. tostring(reader.font.font_face))
        h.assert(document.configurable.font_size == 21, "size " .. document.configurable.font_size)
        h.assert(not reader.view.footer_visible, "the stock bar shows")
        h.shot("1-page")
        reader.bookmark:onToggleBookmark(); h.idle()
        h.assert(reader.view.dogear_visible, "no bookmark")
        h.shot("2-bookmark")
        reader.bookmark:onToggleBookmark(); h.idle()
        -- A tap low on the page, where the status bar was, brings no bar back: the page turns, or our
        -- controls open (the bottom edge is theirs).
        close()
        reader = read(h.books_dir .. "/longtitle.epub")
        local from = reader:getCurrentPage()
        h.tap(math.floor(Screen:getWidth() * 0.97), math.floor(Screen:getHeight() * 0.975)); h.idle()
        h.assert(reader:getCurrentPage() == from + 1 or h.find("reader_leave"), "the tap did nothing: " .. h.stack())
        h.assert(not reader.view.footer_visible, "the stock bar shows")
        require("kandle/router").closeSheets(); h.idle()
        close()
        -- Scripts our faces do not have come from the fallback fonts.
        local other = h.books_dir .. "/glyphs.html"
        local g = assert(io.open(other, "w"))
        g:write("<html><head><title>Glyphs 漢字</title></head><body><p>Latin, Кириллица, Өө Үү, 漢字かな, العربية, हिन्दी, বাংলা.</p></body></html>")
        g:close()
        reader = read(other)
        h.shot("1-glyphs")
        close()
        reader = read(file)
        document = reader.document
        -- The end offers nothing.
        local pages = document:getPageCount()
        reader.rolling:onGotoViewRel(pages + 1); h.idle()
        local top = require("ui/uimanager"):getTopmostVisibleWidget()
        refreshes = h.watchRefreshes()
        reader.rolling:onGotoViewRel(1); h.idle()
        h.assert(require("ui/uimanager"):getTopmostVisibleWidget() == top, "something opened at the end: " .. h.stack())
        h.shot("3-end")
        for _, id in ipairs({ "large", "modern", "night", "paper" }) do
            theme.set(id); h.wait(0.5); h.idle(40)
            local want = page.settings(theme.current())
            h.assert(document.configurable.font_size == want.font_size, id .. " size")
            h.assert(reader.font.font_face == want.font_face, id .. " face")
            reader.rolling:onGotoViewRel(-pages); h.idle()
            h.shot("4-" .. id)
        end
        -- A size chosen in the Type panel stays, over themes and reopening.
        reader:handleEvent(Event:new("ConfigChange", "font_size", 26))
        reader:handleEvent(Event:new("SetFontSize", 26)); h.idle(40)
        close()
        reader = read(file)
        h.assert(reader.document.configurable.font_size == 26, "the chosen size was lost")
        theme.set("large"); h.wait(0.5); h.idle(40)
        theme.set("paper"); h.wait(0.5); h.idle(40)
        h.assert(reader.document.configurable.font_size == 26, "a theme overrode the chosen size")
        close()

        -- A book opened before with the old defaults takes the new page.
        local DocSettings = require("docsettings")
        local settings = DocSettings:open(h.books_dir .. "/mongol.epub")
        settings:saveSetting("font_face", "Noto Serif")
        settings:saveSetting("copt_font_size", 22)
        settings:saveSetting("copt_h_page_margins", { 10, 10 })
        settings:flush()
        reader = read(h.books_dir .. "/mongol.epub")
        h.assert(reader.document.configurable.font_size == 21 and reader.font.font_face == "Piazzolla", "old book kept the old page")
        reader.rolling:onGotoViewRel(1); h.idle()
        h.shot("5-mongol")
        close()
        reader = read(h.books_dir .. "/longtitle.epub")
        reader.rolling:onGotoViewRel(2); h.idle()
        h.shot("6-longtitle")
        -- A long wait, made short for the shot: one line in the foot, painted while crengine works.
        page.PREPARING_AFTER = 0
        local painted
        local paint = page.paintWaiting
        page.paintWaiting = function(line)
            paint(line)
            painted = line
            Screen:shot(h.out .. "/7-preparing.png")
        end
        reader.rolling:showEngineProgress(0)
        reader.rolling:showEngineProgress(0.5)
        h.assert(painted == "Preparing the book", "no line")
        reader.rolling:showEngineProgress()
        page.paintWaiting, page.PREPARING_AFTER = paint, 2
        close()
        reader = read(h.books_dir .. "/dune.epub")
        reader:handleEvent(Event:new("GotoPercent", 40)); h.idle()
        h.shot("8-dune")
        -- A theme over a long book, which KOReader renders in parts and reloads later: no icon, no question.
        local UIManager = require("ui/uimanager")
        theme.set("large"); h.wait(2); h.idle(40)
        h.shot("8-dune-large")
        h.wait(16); h.idle(40)
        reader = h.assert(ReaderUI.instance, "the book closed")
        h.assert(UIManager:getTopmostVisibleWidget().name == "ReaderUI", "something is on top: " .. h.stack())
        h.assert(reader.document.configurable.font_size == 26, "not large after the reload")
        h.shot("8-dune-reloaded")
        theme.set("paper"); h.wait(18); h.idle(40)
        close()
        reader = read(h.books_dir .. "/fieldnotes.pdf")
        h.shot("9-pdf")
        -- One page at a time: this one fills the screen, so no foot covers it.
        ReaderUI.instance:handleEvent(Event:new("SetScrollMode", false)); h.idle()
        h.shot("9-pdf-page")
        theme.set("night"); h.wait(0.5); h.idle(40)
        h.shot("9-pdf-night")
        close()
        -- Pictures in Night: the cover must not be a negative.
        theme.set("paper")
        reader = read(h.books_dir .. "/dune.epub")
        reader:handleEvent(Event:new("GotoPage", 1)); h.idle()
        theme.set("night"); h.wait(2); h.idle(40)
        reader.rolling:onGotoViewRel(-10000); h.idle()
        h.shot("10-cover-night")
        theme.set("paper"); h.wait(18); h.idle(40)
        ReaderUI.instance.rolling:onGotoViewRel(-10000); h.idle()
        h.shot("10-cover-paper")
        reader = h.assert(ReaderUI.instance, "closed")
        -- Publisher styles: title page, contents, a chapter opening, a letter.
        for i = 2, 5 do
            reader:handleEvent(Event:new("GotoPage", i)); h.idle()
            h.shot("11-dune-" .. i)
        end
        local function chapter(name, pattern, after)
            for _, item in ipairs(reader.toc.toc) do
                if item.title:match(pattern) then
                    reader:handleEvent(Event:new("GotoPage", item.page + after)); h.idle()
                    h.shot(name)
                    return
                end
            end
            h.log("no chapter", pattern)
        end
        reader.toc:fillToc()
        chapter("12-dune-chapter", "First Light", 0)
        close()
        reader = read(h.books_dir .. "/kubernetes.epub")
        reader.toc:fillToc()
        chapter("13-kubernetes-opening", "Rolling Updates", 0)
        chapter("13-kubernetes-next", "Rolling Updates", 1)
        close()
    end,
}
