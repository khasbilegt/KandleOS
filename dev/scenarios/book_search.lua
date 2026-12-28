-- books: dune fieldnotes
-- kandle/book_search over books made here (numbered words in English, Mongolian, a PDF): nothing beyond the
-- screen on any page, one page, two side by side and scrolled; substrings and case; chapters; go and back;
-- the same in a child process; the time over the largest book. Run with --timeout 480.
local PARTS = { { "Part One", 260 }, { "Part Two", 110 }, { "Part Three", 700 }, { "Part Four", 420 } }
local MIDDLE = 200 -- words of Part Four before its second heading

local function page(title, body)
    return '<?xml version="1.0" encoding="utf-8"?><html xmlns="http://www.w3.org/1999/xhtml" '
        .. 'xmlns:epub="http://www.idpf.org/2007/ops"><head><title>' .. title .. '</title></head><body>'
        .. body .. '</body></html>'
end

--- files = { { body }, ... }; toc = { { title, href }, ... }
local function epub(path, lang, files, toc)
    local items, spine, nav = {}, {}, {}
    for i = 1, #files do
        items[i] = ('<item id="c%d" href="c%d.xhtml" media-type="application/xhtml+xml"/>'):format(i, i)
        spine[i] = ('<itemref idref="c%d"/>'):format(i)
    end
    for i, entry in ipairs(toc) do nav[i] = ('<li><a href="%s">%s</a></li>'):format(entry[2], entry[1]) end
    local writer = require("ffi/archiver").Writer:new{}
    assert(writer:open(path, "epub"))
    writer:setZipCompression("store")
    writer:addFileFromMemory("mimetype", "application/epub+zip")
    writer:addFileFromMemory("META-INF/container.xml", '<?xml version="1.0"?><container version="1.0" '
        .. 'xmlns="urn:oasis:names:tc:opendocument:xmlns:container"><rootfiles><rootfile full-path="content.opf" '
        .. 'media-type="application/oebps-package+xml"/></rootfiles></container>')
    writer:addFileFromMemory("content.opf", '<?xml version="1.0" encoding="utf-8"?><package '
        .. 'xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="id"><metadata '
        .. 'xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:identifier id="id">' .. path .. '</dc:identifier>'
        .. '<dc:title>Search</dc:title><dc:language>' .. lang .. '</dc:language></metadata><manifest>'
        .. '<item id="nav" href="nav.xhtml" properties="nav" media-type="application/xhtml+xml"/>'
        .. table.concat(items) .. '</manifest><spine>' .. table.concat(spine) .. '</spine></package>')
    writer:addFileFromMemory("nav.xhtml", page("Contents", '<nav epub:type="toc"><ol>' .. table.concat(nav) .. '</ol></nav>'))
    for i, body in ipairs(files) do writer:addFileFromMemory("c" .. i .. ".xhtml", page("c", body)) end
    writer:close()
end

local function word(n) return ("w%04dq"):format(n) end

--- Numbered words, twenty to a paragraph. Returns the chapter title of each word.
local function numbers(path)
    local files, toc, titles, n = {}, {}, {}, 0
    for i, part in ipairs(PARTS) do
        local body, words, title = { "<h2>" .. part[1] .. "</h2>" }, {}, part[1]
        toc[#toc + 1] = { part[1], "c" .. i .. ".xhtml" }
        for k = 1, part[2] do
            if i == 4 and k == MIDDLE + 1 then
                body[#body + 1] = "<p>" .. table.concat(words, " ") .. "</p><h2 id=\"mid\">The Middle</h2>"
                toc[#toc + 1] = { "The Middle", "c4.xhtml#mid" }
                words, title = {}, "The Middle"
            end
            n = n + 1
            titles[n] = title
            words[#words + 1] = word(n)
            if #words == 20 or k == part[2] then
                body[#body + 1] = "<p>" .. table.concat(words, " ") .. ".</p>"
                words = {}
            end
        end
        files[i] = table.concat(body)
    end
    epub(path, "en", files, toc)
    return titles
end

local function mongolian(path)
    local files, toc = {}, {}
    for i = 1, 3 do
        local body = { "<h2>Бүлэг " .. i .. "</h2>" }
        for k = 1, 14 do
            body[#body + 1] = ("<p>%d.%d Өндөр уулын орой дээр цагаан үүл хөвнө. Хааны ордонд хүмүүс цуглав. "
                .. "Тэд ХААНД бараалхахаар ирсэн ажээ, өглөө эртлэн морилов.</p>"):format(i, k)
        end
        if i == 3 then body[#body + 1] = "<p>Эцэст нь ганц л удаа сүүлчийнүгэ гарна.</p>" end
        files[i] = table.concat(body)
        toc[i] = { "Бүлэг " .. i, "c" .. i .. ".xhtml" }
    end
    epub(path, "mn", files, toc)
end

local function write_pdf(path, pages)
    local objects = { "<< /Type /Catalog /Pages 2 0 R >>", "", "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>" }
    local kids = {}
    for i, stream in ipairs(pages) do
        kids[i] = (#objects + 1) .. " 0 R"
        objects[#objects + 1] = "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 600 800] /Resources << /Font << /F1 3 0 R >> >> "
            .. "/Contents " .. (#objects + 2) .. " 0 R >>"
        objects[#objects + 1] = "<< /Length " .. #stream .. " >>\nstream\n" .. stream .. "\nendstream"
    end
    objects[2] = "<< /Type /Pages /Count " .. #pages .. " /Kids [" .. table.concat(kids, " ") .. "] >>"
    local out, offsets = "%PDF-1.4\n", {}
    for n, body in ipairs(objects) do
        offsets[n] = #out
        out = out .. n .. " 0 obj\n" .. body .. "\nendobj\n"
    end
    local xref = #out
    out = out .. "xref\n0 " .. (#objects + 1) .. "\n0000000000 65535 f \n"
    for _, o in ipairs(offsets) do out = out .. ("%010d 00000 n \n"):format(o) end
    out = out .. "trailer\n<< /Size " .. (#objects + 1) .. " /Root 1 0 R >>\nstartxref\n" .. xref .. "\n%%EOF\n"
    local f = assert(io.open(path, "wb"))
    f:write(out)
    f:close()
end

local function pdf(path)
    local pages = {
        { "Page one begins here.", "The Otter swam in the river.", "Nothing else happened." },
        { "An otter is not a fish, said the tide-", "tables of the keeper.", "OTTERS were counted twice." },
        { "A quiet page with little on it.", "The sentence runs over the final words" },
        { "of the third page and ends here.", "A zebra crossed; one more otter left." },
        { "The last page knows the secret.", "An otter again." },
    }
    -- Margins are trimmed, so several of these show at once when scrolled.
    for i = 6, 16 do pages[i] = { ("Extra leaf tag%02d."):format(i), "Short lines here." } end
    local streams = {}
    for i, lines in ipairs(pages) do
        streams[i] = "BT /F1 18 Tf 60 720 Td 26 TL "
        for _, l in ipairs(lines) do streams[i] = streams[i] .. "(" .. l .. ") Tj T* " end
        streams[i] = streams[i] .. "ET"
    end
    write_pdf(path, streams)
end

--- Two columns, the left one first in the file and the running head last, as papers often are.
local function columns(path)
    local function at(x, y, s) return ("BT /F1 12 Tf %d %d Td (%s) Tj ET\n"):format(x, y, s) end
    local streams = {}
    for p = 1, 2 do
        local s = ""
        for c, x in ipairs({ 50, 320 }) do
            for k = 1, 46 do s = s .. at(x, 760 - (k - 1) * 16, ("p%dc%dn%02d filler words here."):format(p, c, k)) end
        end
        streams[p] = s .. at(50, 785, ("runninghead%d of it"):format(p))
    end
    write_pdf(path, streams)
end

local titles

return {
    setup = function(h)
        titles = numbers(h.books_dir .. "/numbers.epub")
        mongolian(h.books_dir .. "/mongolian.epub")
        pdf(h.books_dir .. "/otters.pdf")
        columns(h.books_dir .. "/columns.pdf")
    end,
    run = function(h)
        local UIManager = require("ui/uimanager")
        local Event = require("ui/event")
        local Screen = require("device").screen
        local time = require("ui/time")
        local book_search = require("kandle/book_search")
        local reader

        local function enter(name)
            require("kandle/library").open(h.books_dir .. "/" .. name)
            h.idle(40)
            reader = h.assert(h.reader(), "did not open " .. name)
            return reader
        end
        local function go(page_number)
            reader:handleEvent(Event:new("GotoPage", page_number))
            h.idle(2)
        end
        local function read(query) return book_search.read(reader, query) end
        local function total(query) return read(query).total end
        local function all_text(result)
            local out = {}
            for _, p in ipairs(result.places) do out[#out + 1] = p.before .. p.match .. p.after end
            return table.concat(out, " | ")
        end

        h.wait(4); h.idle(40)

        -- Numbered words: the largest number on the screen is the limit, exactly.
        enter("numbers.epub")
        local document = reader.document
        local truth, count
        local function index_words()
            truth = document._document:findAllText("q", false, false, 100000, true, 0, 0x00FF)
            count = #truth
            h.assert(count == #titles, "words in the book: " .. count)
        end
        --- The number of the last word on the screen, by the engine's page or place of each word.
        local function last_word()
            local n = 0
            if reader.view.view_mode == "page" then
                -- Two columns are one page to crengine: verified in the picture 2-two-pages.
                local last = document:getCurrentPage() + document:getVisiblePageNumberCount() - 1
                for i = 1, count do
                    if document:getPageFromXPointer(truth[i]["end"]) <= last then n = i end
                end
            else
                for i = 1, count do
                    local y = document:getScreenPositionFromXPointer(truth[i].start)
                    -- A line with only its top edge showing does not count.
                    if y and y < Screen:getHeight() - require("kandle/units").u(16) then n = i end
                end
            end
            return n
        end
        local function leak_free(result, n, where)
            for number in all_text(result):gmatch("w(%d%d%d%d)q") do
                h.assert(tonumber(number) <= n, where .. ": a context has word " .. number .. " beyond " .. n)
            end
            for number in all_text(result):gmatch("w(%d+)") do
                h.assert(tonumber(number:sub(1, 4)) <= n, where .. ": a cut word beyond " .. n)
            end
            for _, p in ipairs(result.places) do
                local first = tonumber(p.match:match("w(%d+)q"))
                if first then h.assert(p.chapter == titles[first], where .. ": chapter " .. tostring(p.chapter) .. " for " .. first) end
                h.assert(p.page <= document:getPageCount() and p.label, where .. ": no page")
            end
        end
        local function check(where)
            local n = last_word()
            if n == 0 then return 0 end
            h.assert(total(word(n)) == 1, where .. ": the last word on screen " .. n .. " is not found")
            if n < count then
                h.assert(total(word(n + 1)) == 0, where .. ": the word after " .. n .. " is found")
                h.assert(total(word(n) .. " " .. word(n + 1)) == 0, where .. ": a phrase over the edge is found")
                h.assert(total("w" .. ("%04d"):format(n + 1)) == 0, where .. ": the start of the next word is found")
            end
            if n % 20 ~= 1 and titles[n] == titles[n - 1] then
                h.assert(total(word(n - 1) .. "  " .. word(n)) == 1, where .. ": the phrase at the edge is not found")
            end
            local tens = read("0q")
            h.assert(tens.total == math.floor(n / 10), where .. ": " .. tens.total .. " hits of 0q up to " .. n)
            leak_free(tens, n, where)
            leak_free(read(word(n)), n, where)
            -- What goes with a selection (kandle/passage) ends where the search does.
            if n > 1 and titles[n] == titles[n - 1] then
                local _, after = require("kandle/passage").around(reader,
                    { pos0 = truth[n - 1].start, pos1 = truth[n - 1]["end"] })
                h.assert(after:find(word(n), 1, true), where .. ": the words after a selection stop short: " .. after)
                for number in after:gmatch("w(%d+)") do
                    h.assert(tonumber(number:sub(1, 4)) <= n, where .. ": after a selection, beyond " .. n .. ": " .. after)
                end
            end
            return n
        end
        local function sweep(mode)
            index_words()
            local checked = 0
            for p = 1, document:getPageCount() do
                go(p)
                if check(mode .. " page " .. p) > 0 then checked = checked + 1 end
            end
            h.log(mode, "pages", document:getPageCount(), "checked", checked)
            h.assert(checked > 3, mode .. ": hardly any page checked")
        end

        sweep("one page")
        go(3)
        local result = read("0q")
        h.assert(result.total >= 2 and #result.places >= 1, "nothing on page 3")
        go(1)
        h.assert(total("w1400q") == 0 and total("Part Four") == 0, "the far end of the book is found on page 1")

        -- Many hits: the first four and the last four, hits sharing a passage given once.
        go(document:getPageCount())
        result = read("0q")
        h.assert(result.total == math.floor(count / 10), "total at the end: " .. result.total)
        h.assert(#result.places == 8, "places: " .. #result.places)
        h.assert(result.places[1].match == "0q" and result.places[1].before:find("w001$"), "the first: " .. result.places[1].before)
        h.assert(result.places[8].before:find("w149$"), "the last: " .. result.places[8].before:sub(-20))
        for i, p in ipairs(result.places) do
            h.assert(#p.before <= 300 and #p.after <= 500, "a context too long")
            if i > 1 then h.assert(p.page >= result.places[i - 1].page, "not in book order") end
        end
        leak_free(result, count, "the end")
        -- Two hits in one paragraph are one place.
        local near = read("w000")
        h.assert(near.total == 9 and #near.places == 1, "same paragraph: " .. near.total .. "/" .. #near.places)
        h.assert(total("") == 0 and total("q") == 0 and total("   ") == 0 and total("ө") == 0, "one letter or none")
        h.assert(total("nowhere at all") == 0 and #read("nowhere at all").places == 0, "something from nothing")
        -- A heading in the middle of a page: a hit above it belongs to the chapter before.
        local mid = PARTS[1][2] + PARTS[2][2] + PARTS[3][2] + MIDDLE
        h.assert(read(word(mid)).places[1].chapter == "Part Four", "chapter above a heading")
        h.assert(read(word(mid + 1)).places[1].chapter == "The Middle", "chapter below a heading")

        -- More hits than the engine is asked for: the same places, found backwards.
        local function capped(where)
            local n = last_word()
            local full = read("0q")
            local cap = book_search.MAX_HITS
            book_search.MAX_HITS = 40
            local ok, short = pcall(read, "0q")
            book_search.MAX_HITS = cap
            h.assert(ok, where .. ": capped search failed")
            h.assert(short.total == full.total, where .. ": capped total " .. short.total .. " not " .. full.total)
            h.assert(#short.places == #full.places, where .. ": capped places " .. #short.places)
            for i, p in ipairs(short.places) do
                h.assert(p.start == full.places[i].start and p.after == full.places[i].after,
                    where .. ": capped place " .. i .. " is " .. p.start .. " not " .. full.places[i].start)
            end
            leak_free(short, n, where)
        end
        go(math.floor(document:getPageCount() * 0.7))
        capped("one page")

        -- go() and back.
        go(document:getPageCount() - 1)
        local here = document:getCurrentPage()
        result = read("0q")
        local target = result.places[2]
        book_search.go(target); h.idle()
        h.assert(document:getCurrentPage() == target.page, "go: page " .. document:getCurrentPage() .. " not " .. target.page)
        h.shot("1-at-place")
        reader.link:onGoBackLink(); h.idle()
        h.assert(document:getCurrentPage() == here, "back: page " .. document:getCurrentPage() .. " not " .. here)
        h.wait(4.5); h.idle()

        -- The same in a child process, as kandle/ai calls it.
        local Trapper = require("ui/trapper")
        local done, from_child
        Trapper:wrap(function()
            local completed, found = Trapper:dismissableRunInSubprocess(function() return read("0q") end, {})
            done, from_child = true, completed and found
        end)
        for _ = 1, 100 do
            if done then break end
            h.wait(0.2)
        end
        h.assert(from_child, "the child gave nothing")
        local direct = read("0q")
        h.assert(from_child.total == direct.total and #from_child.places == #direct.places, "child and parent differ")
        for i, p in ipairs(from_child.places) do
            for _, k in ipairs({ "start", "end", "page", "label", "chapter", "before", "match", "after" }) do
                h.assert(p[k] == direct.places[i][k], "child and parent differ in " .. k)
            end
        end
        local engine = document._document
        document._document = nil
        local ok, err = pcall(read, "zzfinch")
        document._document = engine
        h.assert(not ok and tostring(err):find("the book search failed") and not tostring(err):find("zzfinch"),
            "a failure says too much: " .. tostring(err))

        -- Two pages side by side.
        reader:handleEvent(Event:new("SetRotationMode", 1)); h.idle()
        reader:handleEvent(Event:new("SetVisiblePages", 2)); h.idle(30)
        h.assert(document:getVisiblePageCount() == 2, "not two pages: " .. document:getVisiblePageCount())
        sweep("two pages")
        go(3); h.shot("2-two-pages")
        capped("two pages, early")
        go(document:getPageCount() - 2)
        capped("two pages, late")
        -- crengine can also number the two columns apart, though nothing in KOReader asks for that here.
        document._document:setIntProperty("window.pages.two.visible.as.one.page.number", 0)
        reader.rolling:onUpdatePos(); h.idle(30)
        h.log("page numbers on a screen", document:getVisiblePageNumberCount(), "pages", document:getPageCount())
        if document:getVisiblePageNumberCount() == 2 then
            index_words()
            for p = 1, document:getPageCount(), 2 do
                go(p)
                check("columns numbered apart, page " .. p)
            end
            h.log("columns numbered apart: checked")
            document._document:setIntProperty("window.pages.two.visible.as.one.page.number", 1)
            reader.rolling:onUpdatePos(); h.idle(30)
        end
        reader:handleEvent(Event:new("SetVisiblePages", 1)); h.idle(30)
        reader:handleEvent(Event:new("SetRotationMode", 0)); h.idle()

        -- Scrolled: the last line may be cut by the screen's edge.
        reader:handleEvent(Event:new("SetViewMode", "scroll")); h.idle()
        h.assert(reader.view.view_mode == "scroll", "not scrolled")
        index_words()
        local checked = 0
        for percent = 0, 96, 6 do
            reader:handleEvent(Event:new("GotoPercent", percent)); h.idle(2)
            if check("scroll " .. percent .. "%") > 0 then checked = checked + 1 end
        end
        h.log("scroll positions checked", checked)
        h.assert(checked > 10, "scroll: hardly any position checked")
        reader:handleEvent(Event:new("SetViewMode", "page")); h.idle()

        -- Mongolian: suffixes, any case, ө and ү.
        enter("mongolian.epub")
        document = reader.document
        go(document:getPageCount())
        local hand = read("хаан")
        h.assert(hand.total == 84, "хаан: " .. hand.total)
        h.assert(total("ХААН") == 84 and total("Хааны") == 42, "case: " .. total("ХААН"))
        h.assert(total("өндөр УУЛЫН") == 42 and total("ӨНДӨР") == 42 and total("үүл") == 43 and total("ҮҮЛ") == 43,
            "ө and ү: " .. total("ӨНДӨР") .. " " .. total("ҮҮЛ"))
        h.assert(total("  цагаан \n  үүл ") == 42, "white space")
        h.assert(total("сүүлчийнүгэ") == 1, "the last page's word")
        h.assert(#hand.places == 8 and hand.places[1].chapter == "Бүлэг 1" and hand.places[8].chapter == "Бүлэг 3",
            "places: " .. #hand.places)
        h.assert(hand.places[1].match == "Хаан" and hand.places[1].after:sub(1, #"ы ") == "ы ", "a word found in part")
        go(1)
        h.assert(total("сүүлчийнүгэ") == 0, "seen from page 1")
        local first = read("хаан")
        h.assert(first.total > 0 and first.total < 30, "page 1: " .. first.total)
        h.log("mongolian page 1", first.total, #first.places)

        -- Rows as the sheet of places shows them.
        go(document:getPageCount())
        local rows = { hand.places[3], read("цагаан үүл").places[2] }
        enter("dune.epub")
        document = reader.document
        reader:handleEvent(Event:new("GotoPercent", 40)); h.idle()
        for _, p in ipairs(read("Stilgar").places) do rows[#rows + 1] = p end
        local Canvas = require("kandle/ui/canvas")
        local passage_row = require("kandle/ui/passage_row")
        local scale = require("kandle/units").scale()
        local canvas = Canvas:new{ w = Screen:getWidth() / scale, h = Screen:getHeight() / scale }
        canvas:add(0, 0, require("kandle/ui/box"):new{ w = canvas.w, h = canvas.h,
            fill = require("kandle/theme").color("paper") })
        for i = 1, math.min(5, #rows) do
            local p = rows[i]
            local text, marks = book_search.row_text(p)
            canvas:add(48, 24 + 132 * (i - 1), passage_row{ id = "row_" .. i, chapter = p.chapter, page = p.label,
                text = text, marks = marks })
        end
        UIManager:show(canvas); h.idle()
        h.shot("3-rows")
        UIManager:close(canvas); h.idle()

        -- A word divided at the foot of a scrolled screen: its other half is not there to see.
        reader:handleEvent(Event:new("SetViewMode", "scroll")); h.idle()
        reader:handleEvent(Event:new("GotoPercent", 40)); h.idle()
        -- "whis-per", with its first half on the screen's last line.
        local halves
        for _, hit in ipairs(document:findAllText("whisper", true, 0, 500, false, 0x00FF)) do
            local boxes = document:getScreenBoxesFromPositions(hit.start, hit["end"], true)
            if boxes and #boxes == 2 and boxes[1].y > 0 and boxes[2].y < Screen:getHeight() then halves = boxes; break end
        end
        h.assert(halves, "no divided word on this screen")
        reader.rolling:_gotoPos(document:getCurrentPos() - (Screen:getHeight() - halves[1].y - halves[1].h)); h.idle()
        h.shot("4-scroll-foot")
        local last = read("first in a").places
        h.assert(#last > 0, "the foot of the screen is not found")
        h.log("foot of the scrolled screen ends:", last[#last].after:sub(-40))
        h.assert(not last[#last].after:find("whisper", 1, true), "half a word that is not on the screen")
        reader:handleEvent(Event:new("SetViewMode", "page")); h.idle()

        -- The list of contents is links, and names chapters to come: not a place when there are others.
        go(document:getPageCount())
        local listed = 0
        for _, hit in ipairs(document._document:findAllText("Stilgar", true, false, 5000, true, 0, 0x00FF)) do
            if hit.start:find("/a[%[/]") then listed = listed + 1 end
        end
        local stilgar = read("Stilgar")
        h.log("Stilgar in links", listed, "first place on page", stilgar.places[1].page)
        h.assert(listed > 0, "no contents page to test with")
        for _, p in ipairs(stilgar.places) do h.assert(not p.start:find("/a[%[/]"), "the contents page is a place") end

        -- Time over the largest book, from its end.
        go(document:getPageCount())
        for _, q in ipairs({ "Stilgar", "sand", "Dune", "the", "th" }) do
            local at = time.now()
            local r = read(q)
            h.log("dune end", q, "total", r.total, "places", #r.places, ("%.2fs"):format(time.to_s(time.now() - at)))
        end

        -- A PDF.
        enter("otters.pdf")
        go(1)
        h.assert(total("otter") == 1 and total("OTTER") == 1, "page 1: " .. total("otter"))
        go(2)
        local otters = read("otter")
        h.assert(otters.total == 3, "page 2: " .. otters.total)
        h.assert(not all_text(otters):find("quiet page") and not all_text(otters):find("secret"), "PDF leak")
        h.assert(total("tide-tables") == 0 and total("tidetables of") == 1, "a word divided at a line's end")
        -- A page that does not fit the screen: here all below its first line is said to be out of sight.
        local transform = reader.view.pageToScreenTransform
        reader.view.pageToScreenTransform = function(view, p, rect)
            if rect.y > 90 then return nil end
            return transform(view, p, rect)
        end
        local ok_cut, cut = pcall(function() return { total("otter"), total("OTTERS"), total("zebra") } end)
        reader.view.pageToScreenTransform = transform
        h.assert(ok_cut and cut[1] == 2 and cut[2] == 0, "a page part out of sight is searched whole: "
            .. tostring(ok_cut and cut[1]))
        go(3)
        h.assert(total("final words of the third") == 0, "a phrase into the next page is found")
        h.assert(total("zebra") == 0, "page 4 seen from 3")
        go(4)
        local over = read("Final Words OF the")
        h.assert(over.total == 1 and over.places[1].page == 3 and #over.places[1].boxes == 2, "over the page break")
        h.assert(over.places[1].match == "final words of the", "match: " .. over.places[1].match)
        h.assert(total("secret") == 0 and total("otter") == 4, "page 4: " .. total("otter"))
        h.assert(total("ebra") == 1 and read("ebra").places[1].match == "ebra", "inside a word")
        go(5)
        otters = read("otter")
        h.assert(otters.total == 5 and total("secret") == 1, "page 5: " .. otters.total)
        go(4)
        local piped
        Trapper:wrap(function()
            local completed, found = Trapper:dismissableRunInSubprocess(function() return read("The Otter swam") end, {})
            piped = completed and found
        end)
        for _ = 1, 100 do
            if piped then break end
            h.wait(0.2)
        end
        local place = h.assert(piped, "the child gave nothing for the PDF").places[1]
        h.assert(#place.boxes == 3 and place.boxes[1].w > 0, "boxes did not come through")
        book_search.go(place); h.idle()
        h.assert(reader:getCurrentPage() == 1 and reader.view.highlight.temp[1], "PDF go")
        h.shot("5-pdf-at-place")
        reader.link:onGoBackLink(); h.idle()
        h.assert(reader:getCurrentPage() == 4, "PDF back: " .. reader:getCurrentPage())
        h.wait(4.5); h.idle()
        -- Scrolled: every page partly on the screen counts, and none after.
        go(6)
        reader:handleEvent(Event:new("SetScrollMode", true)); h.idle()
        local shown = 0
        for _, p in ipairs(reader.view:getCurrentPageList()) do shown = math.max(shown, p) end
        h.log("PDF scrolled, pages on screen", #reader.view:getCurrentPageList(), "last", shown)
        h.assert(shown > 6 and shown < 16, "no test of the scrolled limit: " .. shown)
        h.assert(total(("tag%02d"):format(shown)) == 1, "the last page on screen is not searched")
        h.assert(total(("tag%02d"):format(shown + 1)) == 0, "the page after the screen is searched")
        h.shot("6-pdf-scrolled")
        reader:handleEvent(Event:new("SetScrollMode", false)); h.idle()

        -- Two columns: the right one shows at the top while the foot of the left one is still below the screen.
        enter("columns.pdf")
        local function sweep(where)
            local p, below, clear = reader:getCurrentPage(), {}, 0
            for _, line in ipairs(reader.document:getPageTextBoxes(p)) do
                for _, w in ipairs(line) do
                    if w.word:find("^p%dc%dn") then
                        local r = reader.view:pageToScreenTransform(p, require("ui/geometry"):new{ x = w.x0, y = w.y0,
                            w = w.x1 - w.x0, h = w.y1 - w.y0 })
                        if r and r.y + r.h <= Screen:getHeight() and r.x + r.w <= Screen:getWidth() then
                            clear = clear + 1
                            h.assert(total(w.word) == 1, where .. ": on the screen but not found: " .. w.word)
                        elseif not r or r.y + r.h > Screen:getHeight() then
                            below[w.word] = w
                            h.assert(total(w.word) == 0, where .. ": found from below the screen: " .. w.word)
                        end
                    end
                end
            end
            for _, q in ipairs({ "filler", "runninghead", ("p%dc2n0"):format(p) }) do
                local text = all_text(read(q))
                for w in pairs(below) do h.assert(not text:find(w, 1, true), where .. ": a context has " .. w) end
            end
            h.assert(total("runninghead" .. p) == 1, where .. ": the running head")
            h.assert(total("here. p" .. p .. "c2n01") == 0, where .. ": a phrase over what is not seen")
            local n = 0
            for _ in pairs(below) do n = n + 1 end
            h.log("two columns", where, "on screen", clear, "below", n)
            return n, below
        end
        local hidden, below = sweep("page 1")
        h.assert(hidden > 0, "nothing below the screen to test with")
        h.shot("7-columns")
        -- What goes with words selected at the top of the right column.
        for _, line in ipairs(reader.document:getPageTextBoxes(1)) do
            for _, w in ipairs(line) do
                if w.word == "p1c2n02" then
                    local before, after = require("kandle/passage").around(reader, { pos0 = { page = 1 }, pos1 = { page = 1 },
                        pboxes = { { x = w.x0, y = w.y0, w = w.x1 - w.x0, h = w.y1 - w.y0 } } })
                    h.assert(before:find("p1c2n01", 1, true), "nothing before the selection: " .. before)
                    for x in pairs(below) do
                        h.assert(not before:find(x, 1, true) and not after:find(x, 1, true), "with a selection goes " .. x)
                    end
                end
            end
        end
        -- A heading further down this page names no chapter yet; one that is on the screen does.
        local fill = reader.toc.fillToc
        reader.toc.fillToc = function() end
        reader.toc.toc = { { title = "Opening", page = 1 }, { title = "p1c1n03 filler", page = 1 },
                           { title = "p1c1n46 filler", page = 1 }, { title = "Not in the text", page = 1 } }
        h.assert(read("p1c1n02").places[1].chapter == nil, "chapter: " .. tostring(read("p1c1n02").places[1].chapter))
        h.assert(read("p1c1n05").places[1].chapter == "p1c1n03 filler", "chapter on the screen: "
            .. tostring(read("p1c1n05").places[1].chapter))
        go(2)
        h.assert(read("p1c1n02").places[1].chapter == "Not in the text", "chapter of a page read")
        reader.toc.fillToc = fill
        sweep("page 2")
        h.assert(total("p1c1n46") == 1, "the foot of a page read is not found")
        reader:handleEvent(Event:new("SetRotationMode", 1)); h.idle(30)
        reader = h.reader()
        h.assert(sweep("turned") > hidden, "nothing more is below a turned screen")
        reader:handleEvent(Event:new("SetRotationMode", 0)); h.idle(30)

        enter("fieldnotes.pdf")
        go(3)
        h.assert(total("tide tables") == 3, "fieldnotes: " .. total("tide tables"))
    end,
}
