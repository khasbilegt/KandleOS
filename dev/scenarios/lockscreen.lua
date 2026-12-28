-- books: dune
-- portable: yes
-- The lockscreen is upright for a book read in landscape, and a gesture lock still locks.
return {
    run = function(h)
        local Device = require("device")
        local Screen = Device.screen
        local UIManager = require("ui/uimanager")
        require("kandle/hooks").set("screensaver", function()
            local c = require("kandle/ui/canvas"):new{}
            local Text = require("kandle/ui/text")
            c:add(48, 370, Text:new{ text = "Lock title", family = "serif", size = 30, width = 504, align = "center" })
            c:add(48, 740, Text:new{ text = "if found, at y 740", width = 504, align = "center" })
            return true, c
        end)
        local function shown(name)
            for _, w in ipairs(UIManager._window_stack) do
                if w.widget.name == name then return true end
            end
            return false
        end
        require("kandle/library").open(h.book("dune"))
        h.wait(2); h.idle()
        h.reader():handleEvent(require("ui/event"):new("SetRotationMode", 1))
        h.wait(2); h.idle()
        local width = Screen:getWidth()
        h.assert(width > Screen:getHeight(), "not landscape")

        -- Against ghosting: a full refresh of white paper first, then one of the lockscreen.
        local flashes, refreshFullImp = {}, Screen.refreshFullImp
        Screen.refreshFullImp = function(self, x, y, w, height, ...)
            local white = true
            for py = 0, self:getHeight() - 1, 4 do
                for px = 0, self:getWidth() - 1, 4 do
                    if self.bb:getPixel(px, py):getColor8().a ~= 0xff then white = false end
                end
            end
            flashes[#flashes + 1] = { white = white, whole = w >= self:getWidth() and height >= self:getHeight() }
            return refreshFullImp(self, x, y, w, height, ...)
        end
        h.suspend()
        Screen.refreshFullImp = refreshFullImp
        h.assert(#flashes == 2, "full refreshes on the way to sleep: " .. #flashes)
        h.assert(flashes[1].white and flashes[1].whole, "no white flash before the lockscreen")
        h.assert(not flashes[2].white and flashes[2].whole, "the lockscreen did not follow the white flash")
        h.assert(Screen:getWidth() < Screen:getHeight(), "lockscreen not upright")
        h.shot("1-asleep")
        h.resume(); h.idle()
        h.assert(Screen:getWidth() == width, "rotation not restored: " .. Screen:getWidth())
        h.assert(not Device.screen_saver_mode, "still asleep")
        h.shot("2-awake-landscape")

        -- A hook that declines leaves the rotation to stock.
        require("kandle/hooks").set("screensaver", function() return false end)
        h.suspend(); h.resume(); h.idle()
        h.assert(Screen:getWidth() == width, "rotation lost after a declined hook")
        require("kandle/hooks").set("screensaver", function()
            local c = require("kandle/ui/canvas"):new{}
            c:add(48, 150, require("kandle/ui/text"):new{ text = "Gesture lock", size = 30, width = 504, align = "center" })
            return true, c
        end)

        G_reader_settings:saveSetting("screensaver_delay", "gesture")
        h.suspend()
        h.assert(shown("ScreenSaverLock") and shown("ScreenSaver"), "no lock widget: " .. h.stack())
        h.resume(); h.wait(1)
        h.assert(Device.screen_saver_mode and shown("ScreenSaver"), "gesture lock dismissed by resume")
        h.shot("3-waiting")
        h.tap(618, 824); h.wait(1)
        h.assert(not Device.screen_saver_mode and not shown("ScreenSaver") and not shown("ScreenSaverLock"),
                 "not unlocked: " .. h.stack())
        h.assert(Screen:getWidth() == width, "rotation not restored after unlock")
        G_reader_settings:delSetting("screensaver_delay")
    end,
}
