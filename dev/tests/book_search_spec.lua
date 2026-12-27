-- kandle/book_search: the pure parts.
package.preload["kandle/gettext"] = package.preload["kandle/gettext"] or function() return function(s) return s end end
local book_search = require("kandle/book_search")

describe("book search: context before", function()
    it("keeps a short one, with the space to the found words", function()
        eq("He said ", book_search.cut_before("He said ", 300))
        eq("", book_search.cut_before("", 300))
    end)
    it("starts at a sentence", function()
        eq("Then it rained. ", book_search.cut_before("It was dry. Then it rained. ", 20))
    end)
    it("starts at a word when there is no sentence", function()
        eq("three four ", book_search.cut_before("one two three four ", 12))
    end)
    it("counts characters, not bytes", function()
        eq("өвөл үүл ", book_search.cut_before("хавар өвөл үүл ", 10))
    end)
end)

describe("book search: context after", function()
    it("keeps a short one, with the space after the found words", function()
        eq(" and went", book_search.cut_after(" and went", 500))
    end)
    it("ends at a sentence", function()
        eq(" one two three.", book_search.cut_after(" one two three. Four five six", 20))
    end)
    it("ends at a word when there is no sentence", function()
        eq("өвөл үүл", book_search.cut_after("өвөл үүл хавар", 10))
    end)
end)

describe("book search: which hits", function()
    local function places(n, apart)
        local made = book_search.choose(n, function(i, j) return (j - i) * apart end, function(i)
            return { i = i, before = ("b"):rep(300), after = ("a"):rep(500) }
        end)
        local out = {}
        for k, p in ipairs(made) do out[k] = p.i end
        return out
    end
    it("takes all of up to eight", function()
        eq({}, places(0, 1000))
        eq({ 1, 2, 3 }, places(3, 1000))
        eq({ 1, 2, 3, 4, 5, 6, 7, 8 }, places(8, 1000))
    end)
    it("takes the first four and the last four", function()
        eq({ 1, 2, 3, 4, 17, 18, 19, 20 }, places(20, 1000))
    end)
    it("leaves out what the context of another holds", function()
        eq({ 1 }, places(5, 10))
        -- 200 apart: the first context holds two more hits; the last one's, one before it.
        eq({ 1, 4, 7, 10 }, places(10, 200))
        eq({ 1, 4, 7, 10, 24, 26, 28, 30 }, places(30, 200))
    end)
end)

describe("book search: a row", function()
    local function row(before, match, after)
        return book_search.row_text{ before = before, match = match, after = after }
    end
    it("starts at the sentence of the found words", function()
        eq("Upon waking next morning, I found Queequeg there.",
            row("The end. Upon waking next morning, I found ", "Queequeg", " there."))
    end)
    it("starts a few words before them when the sentence is long", function()
        local text = row(("many words go by "):rep(8) .. "until ", "Queequeg", " came.")
        eq("\226\128\166", text:sub(1, 3))
        assert(text:find("Queequeg came.", 1, true) and text:find("Queequeg") < 75, text)
    end)
    it("says when it goes on, and keeps a word found in its middle whole", function()
        eq("\226\128\166xx чононы\226\128\166", row("xx чо", "но", "ны"))
        eq("Чоно ирэв.", row("", "Чоно", " ирэв."))
    end)
end)
