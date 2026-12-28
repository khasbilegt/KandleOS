-- books: all
-- Home is the start screen. The design's Home: Dune 40% read, a Mongolian book 75% read, the rest
-- new. A tap says "Opening" at once with no box on the way, and Home is back after the book.
local PASSAGE = "For as this restless desert surrounds the sheltered cliff, so in every traveler there lies one hidden "
    .. "sietch, full of water and quiet voices, but encircled by all the weather of a life half understood."
return {
    setup = function(h)
        h.seed("dune", { percent = 0.40, ago = 60, data = {
            v = 1, chapter = "CHAPTER 58. Shade.", passage = PASSAGE, seconds_left = 7 * 3600 } })
        h.seed("mongol", { percent = 0.75, ago = 3600 })
    end,
    run = function(h)
        local UIManager = require("ui/uimanager")
        local router = require("kandle/router")
        local function top() return router.current() and router.current().kandle_screen end
        h.wait(4); h.idle(40)
        h.assert(top() == "home", "did not start on Home: " .. h.stack())
        h.assert(not h.find("resume"), "Resume on Home")
        h.assert(h.find("continue"), "no Continue reading")
        h.shot("home")
        -- With the design's own title, to lay over the drawing.
        local first = require("kandle/library").books()[1]
        local title = first.title
        first.title = "Dune"
        router.current():rebuild(); h.idle()
        h.shot("design")
        first.title = title
        -- Read to its last page, but never marked as finished.
        local percent = first.percent
        first.percent = 1
        router.current():rebuild(); h.idle()
        h.assert(h.find("continue").kandle_label == "Read again", "read to the end: " .. h.find("continue").kandle_label)
        h.shot("read-to-the-end")
        first.percent = percent
        router.current():rebuild(); h.idle()
        h.assert(h.find("continue").kandle_label == "Continue reading", h.find("continue").kandle_label)

        local boxes, show = {}, UIManager.show
        UIManager.show = function(self, widget, ...)
            if widget.text and not widget.invisible and not widget.kandle_screen then boxes[#boxes + 1] = widget.text end
            return show(self, widget, ...)
        end
        local refreshes = h.watchRefreshes()
        local home = router.current()
        -- The tap is sent without h.tap's wait, to see the screen before the book takes it.
        local key = h.find("continue")
        key.on_tap()
        h.assert(home.opening, "not marked as opening")
        h.assert(refreshes[1] and refreshes[1].mode == "ui" and not refreshes[1].whole,
                 "no touch answer: " .. tostring(refreshes[1] and refreshes[1].mode))
        h.shot("opening")
        h.wait(3); h.idle()
        h.assert(h.reader(), "book did not open: " .. h.stack())
        h.assert(#boxes == 0, "a box on the way: " .. table.concat(boxes, " | "))
        h.reader():onHome()
        h.wait(2); h.idle(40)
        h.assert(not h.reader() and top() == "home", "not back on Home: " .. h.stack())
        h.tap("next_1"); h.wait(3); h.idle()
        h.assert(h.reader(), "Next did not open: " .. h.stack())
    end,
}
