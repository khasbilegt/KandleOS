local page = require("kandle/page_foot")

local paper = { family = "serif", weight = 400, size = 21, lh = 32 }
local large = { family = "serif", weight = 500, size = 26, lh = 40 }
local stock = { font_face = "Noto Serif", font_size = 22, h_page_margins = { 10, 10 }, t_page_margin = 15 }

local function book(over)
    local values = { font_face = "Noto Serif", font_size = 22, h_page_margins = { 10, 10 }, t_page_margin = 15 }
    for k, v in pairs(over or {}) do values[k] = v end
    return values
end

describe("page foot", function()
    it("sets the title upright in sans only in a sans theme", function()
        eq({ "serif", true }, { page.titleStyle(paper) })
        eq({ "sans", false }, { page.titleStyle({ family = "sans" }) })
    end)
end)

describe("page settings", function()
    it("follow the theme", function()
        eq({ "Piazzolla", 21, 0 }, { page.settings(paper).font_face, page.settings(paper).font_size,
            page.settings(paper).font_base_weight })
        eq(1, page.settings(large).font_base_weight)
        eq("Commissioner", page.settings({ family = "sans", weight = 400, size = 20, lh = 32 }).font_face)
    end)

    it("replace the stock defaults, of new books and old ones", function()
        local set, record = page.decide(book(), stock, nil, page.settings(paper))
        eq(21, set.font_size)
        eq("Piazzolla", set.font_face)
        eq({ 48, 48 }, set.h_page_margins)
        eq(44, set.t_page_margin)
        eq({}, record.chosen)
    end)

    it("leave what was chosen for the book, for good", function()
        local set, record = page.decide(book{ font_size = 28 }, stock, nil, page.settings(paper))
        eq(nil, set.font_size)
        eq({ 48, 48 }, set.h_page_margins)
        -- Picking the theme's own value later does not hand it back.
        set = page.decide(book{ font_size = 26 }, stock, record, page.settings(large))
        eq(nil, set.font_size)
    end)

    it("follow a change of theme where we set the value", function()
        local _, record = page.decide(book(), stock, nil, page.settings(paper))
        local set = page.decide(book{ font_size = 21, h_page_margins = { 48, 48 }, t_page_margin = 44 },
            stock, record, page.settings(large))
        eq(26, set.font_size)
    end)

    it("see a choice made after ours", function()
        local _, record = page.decide(book(), stock, nil, page.settings(paper))
        local set, after = page.decide(book{ font_size = 22, h_page_margins = { 30, 30 } }, stock, record,
            page.settings(paper))
        eq(nil, set.font_size)
        eq(nil, set.h_page_margins)
        eq(true, after.chosen.font_size)
    end)

    it("write the line height of the theme into the stylesheet", function()
        assert(page.css(paper):find("line-height: 1.524", 1, true))
        assert(page.css(large):find("line-height: 1.538", 1, true))
        -- Rules that would make KOReader ask to reload the book.
        assert(not page.css(paper):find("display:", 1, true))
    end)
end)
