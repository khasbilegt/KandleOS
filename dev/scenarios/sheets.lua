-- books: moby
-- Sheets: a tap fires only what it lands on, regions, scrubber, opening a screen from a sheet, refreshes.
return {
    run = function(h)
        local router = require("kandle/router")
        local Sheet = require("kandle/ui/sheet")
        local key = require("kandle/ui/key")
        local fired = {}
        local function note(name) return function(v) fired[#fired + 1] = name; fired[name] = v or true end end
        local function quiet(what)
            h.assert(#fired == 0, what .. " fired " .. table.concat(fired, ","))
        end
        local function top() return router.current() and router.current().kandle_screen end

        local One = Sheet:extend{ dock = "bottom", edge = 476 }
        function One:build(c)
            c:add(36, 490, require("kandle/ui/scrubber"){ id = "scrub", w = 528, fraction = 0.3, on_change = note("scrub") })
            c:add(48, 552, key{ id = "remove", label = "Remove book", w = 240, on_tap = note("remove") })
            c:add(48, 612, key{ id = "off", label = "Disabled", w = 240, disabled = true, on_tap = note("disabled") })
            c:add(48, 672, key{ id = "screen", label = "Open a screen", w = 240, on_tap = function() router.open("add_books") end })
        end
        router.register("one", function() return One:new{} end)
        local function open() fired = {}; router.tab("home"); router.open("one"); h.idle() end

        local refreshes = h.watchRefreshes()
        router.tab("home"); h.idle()
        for i = #refreshes, 1, -1 do refreshes[i] = nil end
        router.open("one"); h.idle()
        for _, r in ipairs(refreshes) do h.assert(not r.whole, "opening a sheet refreshed the whole screen: " .. r.mode) end
        h.assert(#refreshes > 0, "no refresh for the sheet")

        h.tap(618, 200); h.idle(); quiet("tap outside"); h.assert(top() == "home", "outside tap: " .. h.stack())
        open(); h.hold(618, 200); h.idle(); quiet("hold outside")
        open(); h.tap(1000, 1600); h.idle(); quiet("tap on blank space"); h.assert(top() == "one", "blank tap closed")
        h.tap("off"); h.idle(); quiet("disabled key"); h.assert(top() == "one", "disabled key closed")
        h.swipe("north", 618, 1600); h.idle(); quiet("swipe")
        h.tap("remove"); h.idle(); h.assert(#fired == 1 and fired.remove, "key")
        h.shot("1-sheet")

        open(); h.tap("screen"); h.idle()
        h.assert(top() == "add_books" and not h.stack():match("> one"), "sheet left over the screen: " .. h.stack())
        h.shot("2-screen-from-sheet")

        -- Two regions, live at once.
        local Controls = Sheet:extend{ regions = { { dock = "top", edge = 80 }, { dock = "bottom", edge = 556, flash = true } } }
        function Controls:build(c)
            c:add(48, 11, key{ id = "topkey", label = "Home", lead = "back", w = 132, on_tap = note("top") })
            c:add(48, 600, key{ id = "botkey", label = "Contents", w = 132, on_tap = note("bottom") })
        end
        router.register("controls", function() return Controls:new{} end)
        router.tab("home"); h.idle()
        for i = #refreshes, 1, -1 do refreshes[i] = nil end
        fired = {}; router.open("controls"); h.idle()
        h.assert(#refreshes >= 1, "no refresh")
        for _, r in ipairs(refreshes) do h.assert(not r.whole, "regions refreshed the whole screen") end
        h.shot("3-two-regions")
        h.tap("topkey"); h.idle(); h.assert(#fired == 1 and fired.top and top() == "controls", "top: " .. table.concat(fired, ","))
        fired = {}; h.tap("botkey"); h.idle(); h.assert(#fired == 1 and fired.bottom and top() == "controls", "bottom")
        fired = {}; h.tap(1000, 1600); h.idle(); quiet("blank in the lower region"); h.assert(top() == "controls", "closed")
        h.tap(618, 700); h.idle(); quiet("tap between regions"); h.assert(top() == "home", "not closed: " .. h.stack())
        h.shot("4-closed")
    end,
}
