-- books: rich comic damaged locked fieldnotes crime
-- The ways into KOReader's windows: each gesture and event, and what comes up instead. No window on the
-- stack may be a stock one. One part: --env KANDLE_CASE=book|links|windows|typing|night
local case = os.getenv("KANDLE_CASE")

return {
    setup = function(h)
        local Device = require("device")
        local function yes() return true end
        Device.hasFrontlight, Device.hasNaturalLight, Device.hasWifiToggle, Device.hasWifiManager = yes, yes, yes, yes
        -- As on the Kindle: no physical keyboard, so the one on screen.
        Device.hasKeyboard = function() return false end
        G_reader_settings:saveSetting("virtual_keyboard_enabled", true)
    end,
    run = function(h)
        local UIManager = require("ui/uimanager")
        local Event = require("ui/event")
        local Screen = require("device").screen
        local router = require("kandle/router")
        local theme = require("kandle/theme")
        local W, H = Screen:getWidth(), Screen:getHeight()

        --- The strip inside a window, if it is one.
        local function strip_of(w, depth)
            if type(w) ~= "table" or depth > 4 then return end
            if w.kandle_strip then return w end
            return strip_of(w[1], depth + 1)
        end
        --- Stock windows on the stack. Ours: our screens and strips, the page itself, and what a patch
        --- has marked as dressed.
        local function foreign()
            local found = {}
            local reader = package.loaded["apps/reader/readerui"].instance
            local files = package.loaded["apps/filemanager/filemanager"].instance
            for _, window in ipairs(UIManager._window_stack) do
                local w = window.widget
                if not (w.kandle_screen or w.kandle_dressed or w == reader or w == files or strip_of(w, 0)) then
                    found[#found + 1] = tostring(w.name or w.id or w.title or w.text or w)
                end
            end
            return found
        end
        local function clean(what)
            local found = foreign()
            h.assert(#found == 0, what .. ": a stock window: " .. table.concat(found, ", "))
        end
        local function current() return router.current() and router.current().kandle_screen end
        local function top() return UIManager:getTopmostVisibleWidget() end
        local function strip_says(words)
            for _, window in ipairs(UIManager._window_stack) do
                local strip = strip_of(window.widget, 0)
                if strip and strip.label == words then return strip end
            end
        end

        local function home()
            router.clear()
            if h.reader() then h.reader():onHome() end
            h.idle()
        end
        local function open(name)
            home()
            require("kandle/library").open(h.book(name))
            h.wait(1) h.idle()
        end
        local function page() return h.reader():getCurrentPage() end
        local function goto_page(n)
            router.clear()
            h.reader():handleEvent(Event:new("GotoPage", n))
            h.idle()
        end
        local function two_finger(direction)
            h.gesture("two_finger_swipe", W / 2, H / 2, { direction = direction, distance = W / 2 })
            h.idle()
        end
        local function link(n)
            local l = h.reader().document:getPageLinks()[n]
            h.assert(l, "no link " .. n)
            h.tap(l.start_x + 30, l.start_y + 20)
            h.wait(0.5) h.idle()
        end
        local function question()
            for _, window in ipairs(UIManager._window_stack) do
                if window.widget.setInputText then return window.widget end
            end
            return {}
        end
        local function keyboard()
            for _, window in ipairs(UIManager._window_stack) do
                if window.widget.KEYS then return window.widget end
            end
        end
        local function key_widget(label)
            for _, row in ipairs(keyboard().layout) do
                for _, key in ipairs(row) do
                    if key.key == label or key.label == label then return key end
                end
            end
            error("no key " .. label)
        end
        local function on_key(kind, label)
            local d = key_widget(label).dimen
            h.gesture(kind, d.x + d.w / 2, d.y + d.h / 2)
        end

        -- The detector itself: a stock list must be seen as one.
        do
            local Menu = require("ui/widget/menu")
            local menu = Menu:new{ title = "stock", item_table = { { text = "one" } } }
            UIManager:show(menu) h.idle()
            h.assert(#foreign() == 1, "the detector does not see a stock Menu: " .. table.concat(foreign(), ", "))
            UIManager:close(menu) h.idle()
        end

        local parts = {}

        function parts.book()
            open("rich")
            two_finger("east")
            h.assert(current() == "reader_contents", "two fingers right: " .. h.stack())
            clean("contents") h.shot("contents")
            open("fieldnotes")
            h.assert(not h.reader().view.page_scroll, "a PDF scrolls")
            h.shot("pdf-page")
            two_finger("east")
            h.assert(current() == "reader_contents", "a PDF's contents: " .. h.stack())
            h.shot("contents-none")
            goto_page(3)
            h.tap(20, 20) h.idle()
            h.assert(not h.reader().view.flipping_visible, "page flipping came on")
            h.assert(current() == "reader_controls" and page() == 3, "top left did not open the controls: " .. h.stack())
            clean("top left corner")
            router.clear()
            -- The edge swipes send these.
            UIManager:sendEvent(Event:new("IncreaseFlIntensity", 1)) h.idle()
            UIManager:sendEvent(Event:new("IncreaseFlWarmth", 1)) h.idle()
            UIManager:sendEvent(Event:new("ShowIntensity")) h.idle()
            h.assert(#UIManager._window_stack <= 2, "a light message: " .. h.stack())
            clean("light")

            open("rich")
            local size = h.reader().document.configurable.font_size
            for _, gesture in ipairs{ "spread", "pinch" } do
                h.gesture(gesture, W / 2, H / 2, { direction = "diagonal", distance = 300 })
                h.idle()
                clean(gesture)
            end
            h.assert(h.reader().document.configurable.font_size == size, "a pinch changed the type")
            h.shot("after-pinch")

            -- A finger resting on a word: no icon in the corner.
            h.gesture("hold", 300, 400)
            h.wait(3.5)
            h.assert(h.reader().highlight.hold_pos, "the hold was not heard")
            h.assert(not h.reader().highlight.long_hold_reached, "a finger that stays meant something else")
            h.shot("long-hold")
            h.gesture("hold_release", 300, 400)
            h.idle()
            clean("long hold")
            h.assert(current() == "selection_bar", "a long hold: no pill: " .. h.stack())
            router.clear() h.idle()
        end

        function parts.links()
            open("rich")
            goto_page(1)
            link(1)
            h.assert(current() == "link", "web link: " .. h.stack())
            clean("web link") h.shot("link-web")
            h.tap("link_close") h.idle()

            link(2)
            h.assert(top().kandle_dressed and top().htmlwidget, "no footnote window: " .. h.stack())
            clean("footnote") h.shot("footnote")
            h.tap(W / 2, 200) h.idle()
            h.assert(page() == 1 and not top().htmlwidget, "the footnote did not close")

            link(4)
            h.assert(strip_says("This link cannot be opened"), "loose file: " .. h.stack())
            clean("loose file") h.shot("link-file")
            -- The strip's ground ends between two lines.
            local strip = strip_says("This link cannot be opened")
            local from = strip.dimen.y
            local lines = require("kandle/ui/page_lines").get(h.reader())
            for _, line in ipairs(lines) do
                h.assert(not (line.top < from and line.bottom > from), "the strip cuts a line at " .. from)
            end
            -- The footnote under the last of them is covered whole, not sliced.
            h.assert(from <= lines[#lines].bottom, "the strip starts in the footnote, at " .. from)
            h.wait(3.2)
            link(5)
            h.assert(strip_says("This link cannot be opened"), "mailto: " .. h.stack())
            clean("mailto")
            h.wait(3.2)

            link(3)
            h.assert(page() > 1, "the link in the book was not followed")
            h.tap(W / 2, H - 20) h.idle()
            h.assert(h.find("reader_return"), "no way back: " .. h.stack())
            h.shot("controls-back")
            h.tap("reader_return") h.wait(0.5) h.idle()
            h.assert(page() == 1, "back led to page " .. page())
            h.tap(W / 2, H - 20) h.idle()
            h.assert(not h.find("reader_return"), "a way back with nowhere to go")
            router.closeSheets()
        end

        function parts.windows()
            open("rich")
            goto_page(1)
            link(3)
            h.gesture("hold", W / 2, H * 0.35)
            h.wait(0.5)
            h.gesture("hold_release", W / 2, H * 0.35)
            h.idle()
            h.assert(top().image and top().kandle_dressed, "no picture window: " .. h.stack())
            clean("picture") h.shot("picture")
            h.tap(W / 2, H / 2) h.idle()
            h.shot("picture-bare")
            h.tap(W / 2, H / 2) h.idle()
            h.tap("picture_close") h.idle()
            h.assert(not top().image, "the picture stayed")

            open("comic")
            h.shot("comic-page")
            h.gesture("hold", W / 2, H / 2)
            h.wait(0.5)
            h.gesture("hold_release", W / 2, H / 2)
            h.idle()
            if top().image then
                clean("comic panel") h.shot("comic-panel")
                h.tap("picture_close") h.idle()
            end

            -- The password: a wrong one asks again, the right one opens.
            home()
            router.read(router.current(), h.book("locked"), "resume")
            h.wait(1.5) h.idle()
            h.assert(question().title == "This book is locked" and question().kandle_dressed, "no question: " .. h.stack())
            clean("password") h.shot("password")
            question():setInputText("nope")
            h.tap("Show") h.idle()
            h.shot("password-shown")
            h.tap("Open") h.wait(1) h.idle()
            h.assert(question().title == "Wrong password", "no second question: " .. h.stack())
            h.shot("password-wrong")
            question():setInputText("secret")
            h.tap("Open") h.wait(1.5) h.idle()
            h.assert(h.reader(), "the right password did not open: " .. h.stack())
            clean("after password")
            home()

            router.read(router.current(), h.book("damaged"), "resume")
            h.wait(2) h.idle()
            h.assert(not h.reader(), "the damaged book stayed open")
            h.assert(strip_says("This book cannot be opened here"), "no word about it: " .. h.stack())
            clean("damaged") h.shot("damaged")
            for _, book in ipairs(require("kandle/library").books()) do
                h.assert(not (book.path:match("damaged") and book.opened), "the damaged book is one to resume")
            end
            h.wait(3.2)

            -- The lockscreen failing: the page stays, without KOReader's "Sleeping" box.
            h.assert(G_reader_settings:isFalse("screensaver_show_message"), "KOReader's sleep message is on")
        end

        local function search_field()
            open("rich")
            h.assert(router.open("reader_search"), "no search")
            h.wait(1) h.idle()
            h.assert(keyboard() and keyboard().kandle_dressed, "no dressed keyboard: " .. h.stack())
        end

        function parts.typing()
            search_field()
            clean("keyboard") h.shot("keyboard-en")
            local function layout() return G_reader_settings:readSetting("kandle_keyboard_layout") end
            on_key("tap", "Globe") h.idle()
            h.assert(layout() == "mn", "the globe did not switch")
            h.shot("keyboard-mn")
            -- A long press on it switches once, as a tap.
            on_key("hold", "Globe") h.wait(0.5) on_key("hold_release", "Globe") h.idle()
            h.assert(layout() == "en", "a long press on the globe")
            on_key("tap", "Globe") h.idle()
            clean("globe")
            h.key("м") h.key("ө") h.idle()
            h.assert(router.current().field:getText() == "мө", "typed " .. router.current().field:getText())
            h.shot("keyboard-typed")
            on_key("tap", "Globe") h.idle()
            h.assert(layout() == "en", "the globe did not come round")
            router.clear()

                    end

        function parts.night()
            home()
            theme.set("night") h.idle()
            open("rich")
            goto_page(1)
            link(1)
            h.shot("night-link")
            h.tap("link_close") h.idle()
            link(2)
            h.shot("night-footnote")
            h.tap(W / 2, 200) h.idle()
            link(3)
            h.gesture("hold", W / 2, H * 0.35) h.wait(0.5) h.gesture("hold_release", W / 2, H * 0.35) h.idle()
            h.shot("night-picture")
            h.tap("picture_close") h.idle()
            search_field()
            h.shot("night-keyboard")
            on_key("tap", "w") h.idle()
            h.shot("night-keyboard-typed")
            on_key("tap", "123") h.idle()
            h.shot("night-keyboard-symbols")
            home()
            local spin = require("ui/widget/spinwidget"):new{ title_text = "Line spacing", value = 3, value_min = 1,
                value_max = 9, callback = function() end }
            UIManager:show(spin) h.idle()
            h.shot("night-spin")
            UIManager:close(spin) h.idle()
            router.read(router.current(), h.book("locked"), "resume")
            h.wait(1.5) h.idle()
            h.shot("night-password")
            h.tap("Cancel") h.wait(1) h.idle()
            h.assert(not h.reader() and current() == "home", "cancel: " .. h.stack())
            clean("cancel")
            theme.set("paper") h.idle()
        end

        for _, name in ipairs{ "book", "links", "windows", "typing", "night" } do
            if not case or case == name then
                h.log("part", name)
                parts[name]()
            end
        end
    end,
}
