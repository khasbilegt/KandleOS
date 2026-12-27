-- books: moby
-- Files with an engine that still fail to open: they are not offered again.
local names = { "junk.pdf", "cut.epub" }
return {
    setup = function(h)
        local whole = assert(io.open(h.books_dir .. "/moby.epub", "rb")):read("*a")
        local bytes = { string.rep("x", 3000), whole:sub(1, 4000) }
        for i, name in ipairs(names) do
            local f = assert(io.open(h.books_dir .. "/" .. name, "wb"))
            f:write(bytes[i])
            f:close()
        end
    end,
    run = function(h)
        local router = require("kandle/router")
        h.wait(3); h.idle(40)
        h.shot("home")
        -- The truncated EPUB: the engine says so while its details are read.
        h.assert(h.find("continue") and h.find("home_cover").kandle_label:find("^ERROR") == nil,
                 "a file that cannot be read is offered first")
        -- The junk PDF fails once, when tapped; after that it is marked and not offered.
        router.tab("library"); h.idle()
        h.tap("junk"); h.wait(4); h.idle()
        h.assert(not h.reader(), "junk opened")
        h.shot("after-junk")
        router.tab("library"); h.idle()
        h.assert(not h.find("junk").on_tap, "still tappable")
        h.shot("library-after")
        router.tab("home"); h.idle()
        h.assert(h.find("home_cover").kandle_label ~= "junk", "still offered")
        h.shot("home-after")
    end,
}
