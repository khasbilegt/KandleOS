-- books: all
-- Home with the design's own words, to lay over design/png/Main.png (--theme night for Night.png).
local TAHITI = "For as this appalling ocean surrounds the verdant land, so in the soul of man there lies one insular "
    .. "Tahiti, full of peace and joy, but encompassed by all the horrors of the half known life."
return {
    setup = function(h)
        h.seed("moby", { percent = 0.40, ago = 60, data = {
            v = 1, chapter = "CHAPTER 58. Brit.", passage = TAHITI, seconds_left = 7 * 3600 } })
        h.seed("mongol", { percent = 0.75, ago = 3600 })
    end,
    run = function(h)
        local library = require("kandle/library")
        local books = library.books
        library.books = function()
            local list = books()
            list[1].title = "Moby-Dick"
            local by_file = {}
            for _, b in ipairs(list) do by_file[b.file] = b end
            by_file["pride.epub"].title = "Pride and Prejudice"
            return { list[1], list[2], by_file["pride.epub"], by_file["crime.epub"] }
        end
        require("kandle/router").tab("home")
        h.idle()
        h.shot("design")
    end,
}
