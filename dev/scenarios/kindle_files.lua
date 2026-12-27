-- books: moby
-- A Kindle's own text files and tool folders are not books.
return {
    setup = function(h)
        local lfs = require("libs/libkoreader-lfs")
        local function write(path)
            local f = assert(io.open(path, "w"))
            f:write("Call me Ishmael.\n")
            f:close()
        end
        write("/root/books/My Clippings.txt")
        for _, dir in ipairs({ "koreader", "extensions", "system" }) do
            lfs.mkdir("/root/books/" .. dir)
            write("/root/books/" .. dir .. "/readme.txt")
        end
    end,
    run = function(h)
        local books = require("kandle/library").books()
        h.assert(#books == 1 and books[1].file == "moby.epub", "found " .. #books .. ", first " .. books[1].file)
        h.shot("library")
    end,
}
