-- books: moby
-- portable: yes
-- A book turned to landscape earlier: opening the controls turns it upright, so the way out is on screen.
-- And KOReader's "back" multiswipe, which can end KOReader, does nothing: multiswipes are off.
return {
    run = function(h)
        local Screen = require("device").screen
        local UIManager = require("ui/uimanager")
        local Event = require("ui/event")
        local W, H = Screen:getWidth(), Screen:getHeight()
        require("kandle/library").open(h.book("moby"))
        h.wait(2); h.idle()

        local function top() return UIManager._window_stack[#UIManager._window_stack].widget end
        local function multiswipes()
            for _ = 1, 3 do
                UIManager:sendEvent(Event:new("Gesture", { ges = "multiswipe", direction = "west", multiswipe_directions = "west south",
                    pos = require("ui/geometry"):new{ x = W / 2, y = H / 2, w = 0, h = 0 }, time = h.time.now() }))
                h.idle()
            end
        end
        multiswipes()
        h.assert(h.reader() and top().name == "ReaderUI", "a multiswipe did something: " .. h.stack())
        -- The gesture does arrive: switched on by hand, it asks to exit.
        h.reader().gestures.multiswipes_enabled = true
        multiswipes()
        h.assert(top().ok_text, "no exit question with multiswipes on: " .. h.stack())
        UIManager:close(top())
        h.reader().gestures.multiswipes_enabled = false

        for _, mode in ipairs({ 1, 3 }) do
            h.reader():handleEvent(Event:new("SetRotationMode", mode)); h.wait(2); h.idle()
            h.assert(Screen:getWidth() > Screen:getHeight(), "not landscape")
            h.tap(Screen:getWidth() / 2, math.floor(Screen:getHeight() * 0.05)); h.wait(1); h.idle()
            h.assert(Screen:getWidth() == W, "still landscape: " .. h.stack())
            for _, key in ipairs({ "leave", "bookmark", "scrubber", "contents", "search", "bookmarks", "type" }) do
                local d = h.assert(h.find("reader_" .. key), "no " .. key .. ": " .. h.stack()).dimen
                -- The bottom keys end 2.5 units under a 1264x1680 screen, in portrait too.
                h.assert(d.x >= 0 and d.y >= 0 and d.x + d.w <= W and d.y + d.h <= H + 8, key .. " is off the screen")
            end
            h.shot("controls-from-" .. mode)
            h.tap(W / 2, H / 2); h.idle()
        end

        -- Out by our key: the Library is upright, and the book opens upright again.
        h.tap(W / 2, math.floor(H * 0.05)); h.idle()
        h.tap("reader_leave"); h.wait(2); h.idle()
        h.assert(not h.reader() and Screen:getWidth() == W and h.find("tab_library"), "not out: " .. h.stack())
        require("kandle/library").open(h.book("moby"))
        h.wait(2); h.idle()
        h.assert(Screen:getWidth() == W, "landscape came back")

        -- The way out of broken controls, from landscape: KOReader's file manager turns itself upright.
        h.reader():handleEvent(Event:new("SetRotationMode", 1)); h.wait(2); h.idle()
        h.reader():onHome(); h.wait(2); h.idle()
        h.assert(not h.reader() and Screen:getWidth() == W, "Library in landscape: " .. h.stack())
    end,
}
