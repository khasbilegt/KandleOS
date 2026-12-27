-- books: moby mongol
-- portable: yes
-- Screens to compare with design/png Settings, SleepAfter and Remove, in Paper and Night. The drawings of
-- Settings, Theme and the choice of leaving are design/png/ai, and pp_ai_settings.lua's.
return {
    setup = function(h) h.seed("moby", { percent = 0.4, ago = 60 }) end,
    run = function(h)
        local system = require("kandle/system")
        system.can = function() return true end
        system.request = function() end
        local theme = require("kandle/theme")
        local function set_theme(id)
            h.tap("theme"); h.idle()
            h.tap("theme_" .. id); h.idle()
            h.tap("back"); h.idle()
        end
        h.idle(40)
        h.settings()
        h.shot("1-settings")
        h.tap("sleep_after"); h.idle()
        h.shot("2-sleep-default")
        h.tap("sleep_600"); h.idle()
        h.shot("3-sleep-10")
        h.tap("back"); h.idle()
        h.shot("4-settings-10")
        for _, action in ipairs({ "stock", "off", "reboot" }) do
            h.tap("leave"); h.idle()
            h.tap(action); h.idle()
            h.shot("5-confirm-" .. action)
            h.tap("cancel"); h.idle()
        end
        set_theme("night")
        h.assert(theme.current().id == "night")
        h.shot("6-night")
        h.tap("leave"); h.idle()
        h.tap("stock"); h.idle()
        h.shot("7-night-confirm")
        h.tap("cancel"); h.idle()
        h.tap("sleep_after"); h.idle()
        h.shot("8-night-sleep")
        h.tap("back"); h.idle()
        set_theme("large")
        h.shot("9-large")
        -- The book under each theme.
        for i, id in ipairs({ "paper", "large", "modern", "night" }) do
            set_theme(id)
            require("kandle/library").open(h.book("moby")); h.wait(2); h.idle(40)
            h.assert(h.reader() and h.reader().document.file:match("moby"), "the book did not open: " .. h.stack())
            -- Past the cover, to a page of text.
            if i == 1 then h.reader():handleEvent(require("ui/event"):new("GotoPage", 40)); h.idle(40) end
            h.shot("10-book-" .. i .. "-" .. id)
            h.reader():onHome(); h.wait(2); h.idle(40)
            h.settings()
        end
    end,
}
