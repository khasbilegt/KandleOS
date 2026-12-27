-- books: about nocover
-- portable: yes
-- Covers in their own proportions (design/png/nav/covers): in the Library, in a search, on Home and on the
-- lockscreen each is whole, as wide as its room, and stands on its line. Only a very tall one is narrower.
local SHAPES = { -- the newest first: the order in the Library
    { "wide", 600, 400 }, { "tall", 300, 600 }, { "square", 420, 420 }, { "sheet", 420, 594 }, { "ebook", 394, 630 },
    { "print", 420, 630 }, { "strip", 420, 60 },
}
return {
    setup = function(h)
        local Blitbuffer = require("ffi/blitbuffer")
        local at, md5 = require("libs/libkoreader-lfs").attributes, require("ffi/sha2").md5
        local cache = require("datastorage"):getDataDir() .. "/cache/kandleos"
        os.execute("mkdir -p " .. cache)
        for i, shape in ipairs(SHAPES) do
            local name, w, h_ = shape[1], shape[2], shape[3]
            local file = ("%s/%s.epub"):format(h.books_dir, name)
            os.execute(("cp '%s' '%s'"):format(h.book("about"), file))
            h.seed(name, { ago = 60 * i, percent = i % 2 == 1 and 0.4 or nil, data = i == 1 and {
                v = 1, chapter = "Chapter 3", passage = "The lamp was lit, and the sea went on as before.",
                seconds_left = 3600 } or nil })
            local key = md5(("%s|%d|%d"):format(file, at(file).modification, at(file).size)) -- covers.key
            -- Grey, with a black mark in each corner: a cut cover loses them.
            local bb, mark = Blitbuffer.new(w, h_, Blitbuffer.TYPE_BB8), 30
            bb:fill(Blitbuffer.Color8(0xb0))
            for _, x in ipairs({ 0, w - mark }) do
                for _, y in ipairs({ 0, h_ - mark }) do bb:paintRect(x, y, mark, mark, Blitbuffer.COLOR_BLACK) end
            end
            bb:writePNG(("%s/%s.png"):format(cache, key))
            local meta = io.open(("%s/%s.lua"):format(cache, key), "w")
            meta:write(("return { title = %q, authors = 'Shape', described = true, has_cover = true }"):format("Book " .. name))
            meta:close()
        end
        h.seed("nocover", { ago = 4000 })
    end,
    run = function(h)
        local UIManager = require("ui/uimanager")
        local Book = require("kandle/ui/book")
        local units, router, theme = require("kandle/units"), require("kandle/router"), require("kandle/theme")
        local u = units.u

        --- The cover is whole, in its own shape, and as large as w x room units let it be.
        local function whole(cover, shape, w, room, where)
            where = where .. " " .. shape[1]
            local size, image = cover:getSize(), cover.image or cover.bb
            h.assert(image, where .. ": not its own picture")
            h.assert(size.w <= u(w) and size.h <= u(room), ("%s: %dx%d is larger than its room"):format(where, size.w, size.h))
            h.assert(size.w == u(w) or size.h == u(room), ("%s: %dx%d does not fill its room"):format(where, size.w, size.h))
            local wide = size.w == u(w) and size.h - size.w * shape[3] / shape[2] or size.w - size.h * shape[2] / shape[3]
            h.assert(math.abs(wide) <= 1, ("%s: %dx%d is not its shape"):format(where, size.w, size.h))
            for _, x in ipairs({ 1, size.w - 2 }) do
                for _, y in ipairs({ 1, size.h - 2 }) do
                    h.assert(image:getPixel(x, y):getColor8().a < 0x60, where .. ": a corner is cut off")
                end
            end
        end
        --- The book in the tap `id`: its shape, and that the cover's foot is at the foot of the room.
        local function book(id, shape, w)
            local tap = h.assert(h.find(id), "no " .. id)
            local one = tap.canvas[1]
            whole(one.cover, shape, one.cover_w, one.room, id)
            local x, y
            local paint = one.cover.paintTo
            one.cover.paintTo = function(self, bb, at_x, at_y) x, y = at_x, at_y return paint(self, bb, at_x, at_y) end
            UIManager:setDirty(router.current(), "ui"); UIManager:forceRePaint()
            one.cover.paintTo = nil
            h.assert(x == tap.dimen.x and y + one.cover:getSize().h == tap.dimen.y + u(one.room), id .. ": not on its line")
            h.assert(tap.dimen.h >= u(Book.height(w)) - 1, id .. ": its tap area is lower than the book")
        end

        for _, id in ipairs({ "paper", "night" }) do
            theme.set(id)
            router.tab("home"); h.wait(1); h.idle(40)
            h.shot("home-" .. id)
            book("home_cover", SHAPES[1], 196)
            h.assert(h.find("home_cover").dimen.y >= u(theme.size.touch), "the status bar's tap area lies over the book")
            book("next_1", SHAPES[2], 108); book("next_2", SHAPES[3], 108)
            router.tab("library"); h.idle(40)
            h.shot("library-" .. id)
            for i = 1, 6 do book("book_" .. i, SHAPES[i], 144) end
            -- The last row's names end over the page keys.
            local last, keys = h.find("book_6").dimen, h.assert(h.find("next") or h.find("page_next"), "no page keys").dimen
            h.assert(last.y + last.h <= keys.y, "the books run into the page keys")
        end
        theme.set("paper"); router.tab("library"); h.idle(40)
        router.current():onPage(1); h.idle(40)
        h.shot("library-2")
        book("book_1", SHAPES[7], 144)
        local plain = h.find("book_2").canvas[1]
        h.assert(plain.cover.art, "a picture for a book that has none")
        local size = plain.cover:getSize()
        h.assert(math.abs(size.h - size.w * 1.5) <= 1, "a cover of ours is not 2:3")

        h.tap("search"); h.wait(1); h.type("book"); h.wait(1); h.idle(40)
        h.shot("search")
        for i = 1, 3 do book("found_" .. i, SHAPES[i], 144) end
        router.current():endSearch(); h.idle(40)

        -- The lockscreen, for a closed book: whole in the middle of its 384 x 576.
        local style, library = require("kandle/lock_style"), require("kandle/library")
        style.set("cover")
        local ui = require("apps/filemanager/filemanager").instance
        for i, shape in ipairs(SHAPES) do
            h.seed(shape[1], { ago = -i })
            library.refresh(); h.idle(40)
            local _, widget = require("kandle/hooks").run("screensaver", { ui = ui })
            local canvas = h.assert(widget, "no lockscreen for " .. shape[1])
            local cover = canvas[1]
            whole(cover, shape, 384, 576, "lockscreen")
            local at, box = canvas.at[1], cover:getSize()
            h.assert(math.abs(at[1] + box.w / 2 - 300 * units.scale()) <= 1.5
                and math.abs(at[2] + box.h / 2 - 312 * units.scale()) <= 1.5, "lockscreen " .. shape[1] .. ": not in the middle")
            local page = require("kandle/ui/canvas"):new{}
            page:add(0, 0, require("kandle/ui/box"):new{ w = 600, h = 800, fill = theme.color("paper") })
            page:add(0, 0, widget)
            UIManager:show(page, "full"); h.shot("lock-" .. shape[1]); UIManager:close(page, "full"); h.wait(0.2)
        end
    end,
}
