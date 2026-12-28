-- books: dune about nocover mongol crime
-- portable: yes
-- The four screens of the bottom tabs, to lay over design/png/nav/bars (TabHome, TabLibrary, TabSearch, BarPanel):
-- the bar's signs, the tabs, the search in the Library's own row, the panel; and on Home what a book is about,
-- also for a book whose details an earlier version read.
local PASSAGE = "For as this restless desert surrounds the sheltered cliff, so in every traveler there lies one hidden "
    .. "sietch, full of water and quiet voices, but encircled by all the weather of a life half understood."
return {
    setup = function(h)
        h.seed("dune", { percent = 0.40, ago = 60, data = {
            v = 1, chapter = "CHAPTER 58. Shade.", passage = PASSAGE, seconds_left = 7 * 3600 } })
        h.seed("about", { ago = 1800 })
        -- the same book again, with its details as version 0.3 kept them
        local older = h.books_dir .. "/older.epub"
        os.execute(("cp '%s' '%s'"):format(h.book("about"), older))
        h.seed("older", { ago = 2000 })
        local at = require("libs/libkoreader-lfs").attributes(older)
        local key = require("ffi/sha2").md5(("%s|%d|%d"):format(older, at.modification, at.size)) -- covers.key
        local data = require("datastorage"):getDataDir()
        os.execute("mkdir -p " .. data .. "/cache/kandleos")
        local file = io.open(data .. "/cache/kandleos/" .. key .. ".lua", "w")
        file:write('return { title = "Known before", authors = "Its Author" }')
        file:close()
        h.seed("nocover", { ago = 2400 })
        h.seed("mongol", { percent = 0.75, ago = 3600 })
        h.seed("crime", { percent = 1, ago = 7200, status = "complete" })
    end,
    run = function(h)
        local Device = require("device")
        local library = require("kandle/library")
        local router = require("kandle/router")
        local status_bar = require("kandle/ui/status_bar")
        -- the emulator has no battery and no Wi-Fi: a Kindle's
        local pd = Device:getPowerDevice()
        pd.getCapacity = function() return 76 end
        pd.isCharging = function() return false end
        Device.hasWifiToggle = function() return true end
        require("ui/network/manager").isWifiOn = function() return true end
        require("ui/network/manager").isConnected = function() return true end
        status_bar.forget()

        local function top() return router.current() and router.current().kandle_screen end
        local function book(name)
            for _, one in ipairs(library.books()) do
                if one.file:match("^" .. name) then return one end
            end
        end
        --- The words of the next_N block that are none of its title and author.
        local function about(n)
            for _, w in ipairs(h.find("next_" .. n).canvas) do
                if type(w.text) == "string" and w.text:match("nameless") then return w.text end
            end
        end
        h.wait(4); h.idle(40)
        router.current():rebuild(); h.idle(40)
        h.shot("home")
        h.assert(h.find("next_1").kandle_label:match("^The Lighthouse"), "first of Next: " .. h.find("next_1").kandle_label)
        local words = h.assert(about(1), "not what the book is about")
        h.assert(words:match("^A keeper on a nameless rock") and not words:find("[<>\n]"), "not plain words: " .. words)
        h.assert(words:find("салхи & гэрэл", 1, true), "Cyrillic or & lost: " .. words)
        h.assert(#require("util").splitToChars(words) <= 400, "too long to keep")

        -- Details from a version that did not look for this: read once more, the rest of them kept.
        local old = book("older")
        h.assert(old.title == "Known before" and old.author == "Its Author", "the old details are lost: " .. old.title)
        h.assert(old.described and old.synopsis == words, "an old book stays without its words")
        h.assert(about(2) == words, "not on Home")

        h.tap("tab_library"); h.wait(2); h.idle(40)
        h.shot("library")
        h.assert(not book("nocover").synopsis and book("nocover").described, "a book that says nothing")
        h.tap("search"); h.wait(1); h.idle()
        h.shot("search-empty")
        h.type("d"); h.idle()
        h.shot("search")
        h.type("\n"); h.wait(1); h.idle()
        h.shot("search-done")
        h.tap("clear"); h.idle()
        h.tap("status_bar"); h.idle()
        h.assert(top() == "quick_panel", "the bar does not open the panel: " .. h.stack())
        h.shot("panel")
    end,
}
