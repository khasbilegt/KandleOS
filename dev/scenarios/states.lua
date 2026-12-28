-- books: all
-- Home with: a new book, no cover, long titles, one book, no books. Its tabs.
return {
    run = function(h)
        local library = require("kandle/library")
        local router = require("kandle/router")
        local books = library.books
        local function only(names, name)
            library.books = function()
                local by_file, list = {}, {}
                for _, b in ipairs(books()) do by_file[b.file] = b end
                for _, file in ipairs(names) do list[#list + 1] = h.assert(by_file[file], "missing " .. file) end
                return list
            end
            router.tab("home")
            h.idle()
            h.shot(name)
        end
        h.idle()
        library.ensureMetadata(books())
        h.idle()
        only({ "dune.epub", "kubernetes.epub", "nocover.epub", "crime.epub", "hamming.epub", "fieldnotes.pdf" }, "new")
        only({ "nocover.epub", "longtitle.epub", "mongol.epub", "kubernetes.epub" }, "nocover")
        only({ "longtitle.epub", "nocover.epub", "dune.epub" }, "longtitle")
        only({ "mongol.epub" }, "one")
        only({}, "empty")
        library.books = books
        router.tab("home")
        h.idle()
        h.tap("tab_library")
        h.shot("library")
        h.settings()
        h.shot("settings")
        router.tab("home"); h.idle()
        h.assert(router.current().kandle_screen == "home", h.stack())
    end,
}
