-- books: all
-- Home with the design's own words, to lay over design/png/Main.png (--theme night for Night.png).
local PASSAGE = "For as this restless desert surrounds the sheltered cliff, so in every traveler there lies one hidden "
    .. "sietch, full of water and quiet voices, but encircled by all the weather of a life half understood."
return {
    setup = function(h)
        h.seed("dune", { percent = 0.40, ago = 60, data = {
            v = 1, chapter = "CHAPTER 58. Shade.", passage = PASSAGE, seconds_left = 7 * 3600 } })
        h.seed("mongol", { percent = 0.75, ago = 3600 })
    end,
    run = function(h)
        local library = require("kandle/library")
        local books = library.books
        library.books = function()
            local list = books()
            list[1].title = "Dune"
            local by_file = {}
            for _, b in ipairs(list) do by_file[b.file] = b end
            by_file["kubernetes.epub"].title = "The Kubernetes Book"
            return { list[1], list[2], by_file["kubernetes.epub"], by_file["crime.epub"] }
        end
        require("kandle/router").tab("home")
        h.idle()
        h.shot("design")
    end,
}
