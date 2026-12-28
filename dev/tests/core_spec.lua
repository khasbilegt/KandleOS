local units = require("kandle/units")
local textutil = require("kandle/textutil")
local format = require("kandle/format")
local shelf = require("kandle/shelf")

local function measure(s) return textutil.length(s) end

describe("units", function()
    it("rounds to the nearest pixel on both Paperwhites", function()
        units.init(1236, 1648)
        eq({ 1236, 2, 3 }, { units.u(600), units.u(1), units.u(1.5) })
        units.init(1264, 1680)
        eq({ 1264, 101 }, { units.u(600), units.u(48) })
    end)
end)

describe("wrap", function()
    it("breaks greedily at spaces", function()
        eq({ "one two", "three" }, textutil.wrap("one two three", measure, 8))
    end)
    it("breaks after a hyphen without adding a space", function()
        eq({ "Three-", "Body" }, textutil.wrap("Three-Body", measure, 6))
    end)
    it("leaves the remainder on the last allowed line", function()
        eq({ "aaa", "bbb ccc ddd" }, textutil.wrap("aaa bbb ccc ddd", measure, 3, 2))
    end)
    it("cuts a word wider than the line, Cyrillic included", function()
        eq({ "Пре", "сту", "п" }, textutil.wrap("Преступ", measure, 3))
    end)
    it("gives a hanging first line its extra width", function()
        eq({ "abcd ef", "gh" }, textutil.wrap("abcd ef gh", measure, 6, 3, -1))
    end)
end)

describe("wrap of a growing text", function()
    local texts = {
        "one two three four five six seven eight nine ten",
        "a Three-Body of well-known half-understood things -- and x-",
        "Энэ аймшигт далай ногоон газрыг хүрээлдэг шиг хүний сэтгэлд амар амгалан",
        ("這是一個很長的句子。"):rep(8),
        "Ab " .. ("longword"):rep(12) .. "  end  of\tit " .. ("z"):rep(30) .. "-tail",
        "see これは長い文章です。これは長い文章です。 then more",
    }
    it("is the wrap of the whole at every step", function()
        for _, text in ipairs(texts) do
            local c = textutil.chars(text)
            for _, width in ipairs({ 3, 7, 12, 31 }) do
                for _, step in ipairs({ 1, 5, 17 }) do
                    local lines, so_far
                    for n = step, #c + step - 1, step do
                        so_far = (table.concat(c, "", 1, math.min(n, #c)):gsub("%s+$", ""))
                        lines = lines and textutil.extend(lines, so_far, measure, width, 2)
                            or textutil.wrap(so_far, measure, width, nil, 2)
                        eq(table.concat(textutil.wrap(so_far, measure, width, nil, 2), "|"), table.concat(lines, "|"))
                    end
                end
            end
        end
    end)
    it("never measures much more than a line of a text without spaces", function()
        local longest = 0
        local lines = textutil.wrap(("這是一個很長的句子。"):rep(300), function(s)
            longest = math.max(longest, textutil.length(s))
            return textutil.length(s)
        end, 30, nil, 2)
        eq(101, #lines)
        eq(true, longest <= 64)
    end)
end)

describe("wording", function()
    it("says what is left", function()
        eq("New", format.progress(nil))
        eq("60% left", format.progress(0.40, "reading"))
        eq("Finished", format.progress(1, "reading"))
        eq("1% left", format.progress(0.999, "reading"))
        eq("Finished", format.progress(0.99, "finished"))
    end)
    it("rounds the time", function()
        eq(nil, format.time_left(30))
        eq("about 25 minutes", format.time_left(25 * 60))
        eq("about 1 hour", format.time_left(3600))
        eq("about 7 hours", format.time_left(7 * 3600))
    end)
    it("tidies chapter titles", function()
        eq("Chapter 58, Shade", format.chapter("CHAPTER 58. Shade."))
        eq("Chapter 3", format.chapter("Chapter 3."))
        eq("First Light", format.chapter("  First Light. "))
        eq(nil, format.chapter(""))
    end)
    it("starts the passage at a sentence", function()
        eq("Then the second sentence begins here.",
            format.passage("end of the first one. Then the second sentence begins here."))
        eq("Начало второй мысли здесь и дальше.",
            format.passage("конец первой. Начало второй мысли здесь и дальше."))
        for _, word in ipairs({ "өөр", "үед" }) do
            eq("Дараагийн өгүүлбэр эндээс эхэлнэ.", format.passage(word .. " өдөр явав. Дараагийн өгүүлбэр эндээс эхэлнэ."))
        end
        eq("Өглөө эрт. Дараагийн өгүүлбэр эндээс.", format.passage("Өглөө эрт. Дараагийн өгүүлбэр эндээс."))
        eq("A page that starts a sentence.", format.passage("A page that starts a sentence."))
        eq(nil, format.passage("   "))
    end)
    it("keeps headings out of the passage", function()
        eq("Чингис хааны язгуур тэнгэрээс.", format.passage("Бүлэг 3\nЧингис хааны язгуур тэнгэрээс.", nil, "Бүлэг 3"))
        eq("The pale Usher stood there.",
           format.passage("ETYMOLOGY. \nThe pale Usher stood there.", nil, "ETYMOLOGY."))
        eq("Mr. Bennet was among the earliest of them.",
           format.passage("I hope he will like it.  \nCHAPTER II. \nMr. Bennet was among the earliest of them."))
        eq(nil, format.passage("Глава первая", nil, "Глава первая"))
        local verse = "To hang their momentary fire\nAround the vault of heaven"
        eq((verse:gsub("\n", " ")), format.passage(verse, nil, "EXTRACTS."))
        local long = ("A full sentence stands here. "):rep(4)
        eq(long:sub(1, -2), format.passage(long .. "\nCHAPTER II.\nThe next chapter."))
    end)
    it("cuts a long passage after a word, with an ellipsis", function()
        local long = ("Those patient words waiting there, "):rep(8)
        local passage = format.passage(long)
        eq("there, Those\226\128\166", passage:sub(-15))
        eq(true, #passage <= 222) -- 220 characters, the ellipsis of three bytes
        eq(true, format.passage(("\208\176"):rep(300)):sub(-5) == "\208\176\226\128\166")
    end)
    it("marks a passage that an earlier version cut", function()
        local old = ("The same patient words again. "):rep(8):sub(1, 220)
        eq("again. The same\226\128\166", format.unheaded(old):sub(-18))
        eq("Short and whole", format.unheaded("Short and whole"))
    end)
    it("takes a saved passage's heading off", function()
        eq("Чингис хааны язгуур тэнгэрээс.", format.unheaded("Бүлэг 3 Чингис хааны язгуур тэнгэрээс.", "Бүлэг 3"))
        eq("MR. BENNET was among the earliest.", format.unheaded("CHAPTER II. MR. BENNET was among the earliest."))
        eq("Emma Woodhouse was handsome.", format.unheaded("Emma Woodhouse was handsome.", "Emma"))
        eq(nil, format.unheaded("CHAPTER II. Yes."))
        eq("I hope you are well today.", format.unheaded("I hope you are well today.", "I"))
        eq(nil, format.unheaded(nil, "x"))
    end)
end)

describe("shelf", function()
    it("knows a book", function()
        eq({ true, true, false, false }, { shelf.isBook("a.EPUB"), shelf.isBook("a.fb2.zip"), shelf.isBook("a.zip"), shelf.isBook("a.kfx") })
    end)
    it("puts opened books first, newest first, then new files", function()
        local list = {
            { path = "old", mtime = 1 }, { path = "read", mtime = 1, opened = 5 },
            { path = "new", mtime = 9 }, { path = "latest", mtime = 0, opened = 8 },
        }
        table.sort(list, shelf.recentFirst)
        eq({ "latest", "read", "new", "old" }, { list[1].path, list[2].path, list[3].path, list[4].path })
    end)
end)

describe("marked text", function()
    local function range(from, to) return to - from + 1 end
    it("wraps by byte ranges", function()
        eq({ { 1, 7 }, { 9, 13 } }, textutil.wrapRanges("one two three", range, 8))
        eq({ { 1, 3 }, { 5, 15 } }, textutil.wrapRanges("aaa bbb ccc ddd", range, 3, 2))
    end)
    it("splits a line at its marks", function()
        eq({ { 1, 4, false }, { 5, 8, true }, { 9, 9, false } }, textutil.pieces({ { 5, 8 } }, 1, 9))
        eq({ { 6, 8, true } }, textutil.pieces({ { 5, 8 } }, 6, 8))
    end)
end)

describe("shelf on a Kindle", function()
    it("ignores the clippings file and application folders", function()
        eq({ false, true }, { shelf.isBook("My Clippings.txt"), shelf.isBook("Clippings.txt") })
        eq(false, shelf.isBook("KPPMainAppV2_7266_crash_Dec_23_09.36.23_2026.txt"))
        eq({ true, true, true, false }, { shelf.skipDir("koreader"), shelf.skipDir("Extensions"),
            shelf.skipDir("Dune.sdr"), shelf.skipDir("documents") })
    end)
end)
