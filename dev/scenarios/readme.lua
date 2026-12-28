-- books: dune threebody guide kubernetes hamming mongol
-- portable: yes
-- The pictures of README.md: Explain, Ask, the key for them, Add books, Home, Library, the lockscreen. The answers are samples, no
-- service is asked. `dev/tools/readme_images.py` puts them into docs/images.
local PASSAGE = "For as this restless desert surrounds the sheltered cliff, so in every traveler there lies one hidden "
    .. "sietch, full of water and quiet voices, but encircled by all the weather of a life half understood."
local EXPLAINED = "The passage turns the desert inward. A sietch, a Fremen settlement cut into the rock, stands for a small "
    .. "calm place inside a person. Around it lies everything we only half understand, as the open sand lies around "
    .. "the cliff.\nThe warning is simple: remember the way, because nothing outside will remember it for you."
local ANSWERED = "Stilgar leads the Fremen of Sietch Tabr. He is careful with strangers and exact about water, and his "
    .. "people follow him because he is fair. He takes Paul and Jessica in after they cross the desert."
local asked, news

return {
    setup = function(h)
        h.seed("dune", { percent = 0.40, ago = 60, data = { percent = 0.4, v = 1, chapter = "CHAPTER 58. Shade.",
                                                             passage = PASSAGE, seconds_left = 7 * 3600 } })
        h.seed("threebody", { percent = 0.75, ago = 3600 })
        h.seed("guide", { percent = 0.15, ago = 7200 })
        package.loaded["kandle/ai"] = {
            ready = function() return true end,
            name = function() return "Claude" end,
            ask = function(o) asked = o; return { cancel = function() end } end,
        }
        package.loaded["kandle/receive"] = {
            start = function(o)
                news = o.on_change
                return { url = "http://192.0.2.17:8780/" .. ("k3Qz9vT1"):rep(4) .. "/", address = "192.0.2.17:8780", code = "4827" }
            end,
            stop = function() end,
            state = function() return { items = {}, connected = true } end,
        }
    end,
    run = function(h)
        local Geom = require("ui/geometry")
        local NetworkMgr = require("ui/network/manager")
        local library, router = require("kandle/library"), require("kandle/router")
        NetworkMgr.isWifiOn = function() return true end
        NetworkMgr.isConnected = function() return true end
        local radio = require("kandle/wifi")
        radio.on, radio.connected = function() return true end, function() return true end

        h.wait(4)
        for _ = 1, 200 do if not library.busy() then break end h.wait(0.3) end
        router.tab("home"); h.idle(40)
        h.shot("home")
        h.tap("tab_library"); h.idle(40)
        h.shot("library")

        h.tap("add_books"); h.wait(1)
        h.shot("add-books-ready")
        news{ connected = true, items = {
            { name = "The Three-Body Problem.epub", status = "done", percent = 100 },
            { name = "The Hitchhiker’s Guide to the Galaxy.epub", status = "done", percent = 100 },
            { name = "The Kubernetes Book.epub", status = "receiving", percent = 64 } } }
        h.wait(2.5); h.idle()
        h.shot("add-books")
        router.back(); h.idle(40)
        router.open("ai_key", { back = "AI" }); h.wait(2.5); h.idle(40)
        h.shot("ai-key")
        router.back(); h.idle(40)

        library.open(h.book("dune")); h.idle(40)
        local reader = h.assert(h.reader(), "no book: " .. h.stack())
        local document = reader.document
        local function words(text) return h.assert(document:findAllText(text, true, 1, 1, false, 0x00FF), text)[1] end
        reader:handleEvent(require("ui/event"):new("GotoXPointer", words("Consider all this").start)); h.idle(40)
        h.shot("page")
        local function box(text)
            local found = words(text)
            return Geom:new(h.assert(document:getScreenBoxesFromPositions(found.start, found["end"], true)[1], "not on this page: " .. text))
        end
        local function question(key)
            local a, b = box("For as this"), box("half understood")
            h.gesture("hold", a.x + 8, a.y + a.h / 2)
            h.gesture("hold_pan", b.x + b.w - 8, b.y + b.h / 2)
            h.gesture("hold_release", b.x + b.w - 8, b.y + b.h / 2); h.idle()
            h.shot("select")
            h.tap(key); h.idle(40)
        end
        question("select_explain")
        asked.on_done({ ok = true, text = EXPLAINED }); h.idle(40)
        h.shot("explain")
        h.tap("ai_close"); h.idle(40)
        question("select_ask")
        h.type("Who is Stilgar?"); h.type("\n"); h.wait(1); h.idle(40)
        local function place(page) return { start = "x" .. page, ["end"] = "y" .. page, page = page, label = tostring(page),
            chapter = "Chapter " .. page, before = "", match = "Stilgar", after = "" } end
        asked.on_done({ ok = true, text = ANSWERED, used = { book = true, web = false }, sources = {},
                        places = { place(28), place(53), place(59) } }); h.idle(40)
        h.shot("ask")
        h.tap("ai_close"); h.idle(40)

        require("kandle/lock_style").set("candle")
        h.suspend(); h.shot("lockscreen"); h.resume(); h.idle()
    end,
}
