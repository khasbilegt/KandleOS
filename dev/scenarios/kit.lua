-- books: moby
-- Contents rows, marked text, the scrubber's gestures and the text field with KOReader's keyboard.
return {
    run = function(h)
        local kit = require("kandle/ui/kit")
        local router = require("kandle/router")
        local theme = require("kandle/theme")

        -- Contents.png
        local rows = {
            { 51, "The Spirit-Spout", 161 }, { 52, "The Albatross", 169 }, { 53, "The Gam", 173 },
            { 54, "The Town-Ho\226\128\153s Story", 181 }, { 55, "Of the Monstrous Pictures of Whales", 223 },
            { 56, "Of the Less Erroneous Pictures of Whales, and the True Pictures of Whaling Scenes", 233 },
            { 57, "Of Whales in Paint; in Teeth; in Wood; in Sheet-Iron; in Stone; in Mountains; in Stars", 240 },
            { 58, "Brit", 245 }, { 59, "Squid", 251 }, { 60, "The Line", 256 },
        }
        local Contents = kit.screen:extend{}
        function Contents:build(c)
            kit.screen_head(c, "Contents")
            local y = 84
            for _, r in ipairs(rows) do
                local row = kit.contents_row{ id = "ch" .. r[1], number = r[1], title = r[2], page = r[3], current = r[1] == 58 }
                c:add(48, y, row)
                y = y + row.h
            end
            h.log("contents rows end at", y)
            c:add(48, 720, kit.rule(504))
            c:add(48, 732, kit.pager{ page = 6, pages = 14 })
        end
        router.register("contents", function() return Contents:new{} end)
        router.tab("contents"); h.idle()
        h.shot("1-contents")

        -- The row's other branches, and marked text cut at the second line.
        local Edges = kit.screen:extend{}
        function Edges:build(c)
            local y = 24
            local titles = {
                "Containing a minute Description of the Accommodations of the Spouter Inn, with Portraits of its "
                    .. "Landlord and of a Harpooneer, and Sundry Other Matters of Consequence to the Whaleman",
                "Of the Less Erroneous Pictures of Whales and True Ones Too",
                -- Fits one line, but not with leader and page.
                "Of the Monstrous Pictures of Whales, and Such",
            }
            self.rows = {}
            for i, t in ipairs(titles) do
                local row = kit.contents_row{ id = "edge" .. i, number = i, title = t, page = 1234 }
                self.rows[i] = c:add(48, y, row)
                y = y + row.h
            end
            local long = "Slowly wading through the meadows of yellow substance the Pequod still held on her way "
                .. "north-eastward towards the island of Java, a gentle air impelling her keel through the brit and on."
            for i, word in ipairs({ "north", "eastward", "Java" }) do
                local from, to = long:find(word, 1, true)
                c:add(48, y + 20 + (i - 1) * 70, kit.text:new{ text = long, family = "serif", size = 19, lh = 28,
                    width = 468, lines = 2, marks = { { from, to } } })
            end
        end
        router.register("edges", function() return Edges:new{} end)
        router.tab("edges"); h.idle()
        h.assert(router.current().rows[1].h == 104, "three line row: " .. router.current().rows[1].h)
        h.assert(router.current().rows[3].h == 80, "last word not moved down: " .. router.current().rows[3].h)
        h.shot("1b-edges")

        -- Search.png, with a live field.
        local typed, entered = nil, nil
        local Search = kit.screen:extend{}
        function Search:build(c)
            kit.screen_head(c, "Search")
            self.field = self.field or kit.text_field:new{
                window = self, id = "query", w = 440, lead = "search", hint = "Search in this book",
                on_change = function(s) typed = s end, on_enter = function(s) entered = s end,
            }
            c:add(48, 88, self.field)
            c:add(504, 88, kit.key{ id = "clear", w = 48, h = 56, lead = "close", on_tap = function()
                self.field:setText(""); typed = ""
            end })
            c:add(48, 160, kit.text:new{ text = "9 results in Moby-Dick", weight = 600, lh = 22 })
            local hits = {
                "\226\128\166caused by the vast drifts of brit continually floating in those latitudes, where the Right Whale\226\128\166",
                "\226\128\166the sound they made as they parted the brit which at all reminded one of mowers.",
                "Slowly wading through the meadows of brit, the Pequod still held on her way north-eastward\226\128\166",
                "\226\128\166by its occasional patches of yellow brit, gave unusual tokens of the vicinity of Right Whales\226\128\166",
            }
            for i, text in ipairs(hits) do
                local y = 193 + (i - 1) * 132
                local from, to = text:find("brit", 1, true)
                c:add(48, y + 24, kit.text:new{ text = "Chapter 58, Brit", family = "serif", italic = true, lh = 22 })
                c:add(48, y + 54, kit.text:new{ text = text, family = "serif", size = 19, lh = 28, width = 468, lines = 2,
                                                marks = { { from, to } } })
                c:add(537, y + 56, kit.icon:new{ name = "open", size = 20 })
                c:add(48, y + 131, kit.rule(504))
            end
            c:add(48, 732, kit.pager{ page = 2, pages = 3 })
        end
        router.register("search", function() return Search:new{} end)
        router.tab("search"); h.idle()
        h.shot("2-search-empty")

        local function keyboardUp() return router.current().field:keyboardVisible() end
        h.tap("query"); h.idle()
        h.assert(keyboardUp(), "no keyboard")
        h.key("b"); h.key("r"); h.idle()
        h.type("it"); h.idle()
        h.assert(typed == "brit", "typed " .. tostring(typed))
        h.shot("3-typing")
        h.hold("query"); h.idle()
        h.log("after hold", h.stack())
        h.shot("3b-hold")
        h.assert(h.stack():match("search > VirtualKeyboard$"), "a hold opened something: " .. h.stack())
        -- The keyboard is on top, yet keys of the screen still work.
        h.tap("clear"); h.idle()
        h.assert(router.current().field:getText() == "", "clear")
        h.type("a long query that does not fit in the field, so it must follow the cursor"); h.idle()
        h.shot("4-long")
        router.current():rebuild(); h.idle()
        h.assert(router.current().field:getText():match("^a long query") and keyboardUp(), "rebuild lost the field")
        h.type("\n"); h.wait(1); h.idle()
        h.assert(entered and entered:match("cursor$") and not keyboardUp(), "enter: " .. tostring(entered))
        h.shot("5-entered")
        h.tap("query"); h.idle(); h.assert(keyboardUp(), "keyboard did not come back")
        h.tap("back"); h.idle()
        h.assert(not h.stack():match("search") and not h.stack():match("VirtualKeyboard"), "left over: " .. h.stack())

        -- A covered screen with a field must not hear taps meant for the one on top.
        router.tab("search"); h.idle(); h.tap("query"); h.idle(); h.type("kept"); h.type("\n"); h.wait(1); h.idle()
        local below = router.current()
        h.assert(not below.is_always_active, "still listening with no keyboard")
        below.is_always_active = true -- as when the keyboard closes itself
        local x, y = 1087, 238 -- the Clear key
        require("ui/uimanager"):show(require("kandle/ui/placeholder")({}, "add_books"))
        h.idle(); h.tap(x, y); h.idle()
        h.assert(below.field:getText() == "kept", "a covered screen took the tap")
        router.tab("home"); h.idle()

        -- A field in a sheet: a tap outside first puts the keyboard away.
        local Ask = kit.sheet:extend{ dock = "bottom", edge = 300 }
        function Ask:build(c)
            self.field = self.field or kit.text_field:new{ window = self, id = "ask", hint = "Ask about this passage" }
            c:add(48, 320, self.field)
            c:add(48, 390, kit.key{ id = "send", label = "Ask", w = 160, on_tap = function() h.sent = self.field:getText() end })
        end
        router.register("ask", function() return Ask:new{} end)
        router.tab("home"); router.open("ask"); h.idle()
        h.tap("ask"); h.idle(); h.type("why"); h.tap("send"); h.idle()
        h.assert(h.sent == "why", "sheet key with keyboard up: " .. tostring(h.sent))
        h.shot("6-ask-sheet")
        h.tap(618, 100); h.idle()
        h.assert(router.current().kandle_screen == "ask" and not router.current().field:keyboardVisible(), "first tap outside")
        h.tap(618, 100); h.idle()
        h.assert(router.current().kandle_screen == "home", "second tap outside: " .. h.stack())
        h.assert(not h.stack():match("VirtualKeyboard"), "keyboard left: " .. h.stack())
        -- A screen opened while typing takes the keyboard with it.
        router.open("ask"); h.idle(); h.tap("ask"); h.idle()
        router.open("add_books"); h.idle()
        h.assert(not h.stack():match("VirtualKeyboard") and not h.stack():match("ask"), "left: " .. h.stack())

        -- Night: the field turns over with the theme.
        theme.set("night")
        router.tab("search"); h.idle(); h.type("x")
        h.tap("query"); h.idle(); h.type("brit"); h.idle()
        h.shot("7-night")
        theme.set("paper"); h.idle()

        -- Scrubber: tap, swipe, drag; the knob repaints by itself.
        local value
        local Scrub = kit.screen:extend{}
        function Scrub:build(c)
            c:add(36, 236, kit.scrubber{ id = "scrub", w = 528, fraction = 0.4, on_change = function(f) value = f end })
        end
        router.register("scrub", function() return Scrub:new{} end)
        router.tab("scrub"); h.idle()
        local UIManager, Event, Geom = require("ui/uimanager"), require("ui/event"), require("ui/geometry")
        local function send(ges)
            ges.time = h.time.now()
            UIManager:sendEvent(Event:new("Gesture", ges))
            UIManager:forceRePaint()
            h.wait(0.3)
        end
        local d = h.find("scrub").dimen
        local mid = d.y + math.floor(d.h / 2)
        local function at(x) return Geom:new{ x = x, y = mid, w = 0, h = 0 } end
        h.shot("8-scrub-before")
        send({ ges = "swipe", direction = "east", pos = at(400), end_pos = at(900), distance = 500 })
        h.assert(value and math.abs(value - (900 - d.x - 25) / (d.w - 50)) < 0.02, "swipe " .. tostring(value))
        h.shot("9-scrub-swiped")
        value = nil
        send({ ges = "pan", pos = at(700), relative = { x = -200, y = 0 } })
        h.assert(not value, "moved before release")
        send({ ges = "pan_release", pos = at(300) })
        h.assert(value and value < 0.3, "drag " .. tostring(value))
        -- Only its own gestures.
        value = nil
        send({ ges = "swipe", direction = "east", pos = Geom:new{ x = 600, y = 1200, w = 0, h = 0 }, distance = 400 })
        send({ ges = "pan_release", pos = at(900) })
        h.assert(not value, "scrubber took a gesture that was not its own")
    end,
}
