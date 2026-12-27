-- books: moby
-- KOReader's pop-ups in our design: each one as real callers make it, with its callbacks, timeouts
-- and dismissal.
local TITLE = "Монгол улсын нууц товчоо: эртний үлгэр домгуудын цуглуулга, нэмэн засварласан хоёрдугаар хэвлэл"

return {
    setup = function(h)
        -- As on the Kindle: no physical keyboard, so the one on screen.
        G_reader_settings:saveSetting("virtual_keyboard_enabled", true)
        local f = assert(io.open(h.books_dir .. "/broken.pdf", "w"))
        f:write("not a pdf")
        f:close()
    end,
    run = function(h)
        local UIManager = require("ui/uimanager")
        local Screen = require("device").screen
        local W, H = Screen:getWidth(), Screen:getHeight()
        local InfoMessage = require("ui/widget/infomessage")
        local Notification = require("ui/widget/notification")
        local ConfirmBox = require("ui/widget/confirmbox")
        local router = require("kandle/router")
        local function top() return UIManager:getTopmostVisibleWidget() end
        local function shown(w) return UIManager:isWidgetShown(w) end
        local function show(w) UIManager:show(w) h.idle() return w end
        local function close(w) UIManager:close(w) h.idle() end
        local function region_only(list, what)
            for _, r in ipairs(list) do
                h.assert(not r.whole, what .. ": a whole screen refresh, " .. r.mode)
                h.assert(r.mode == "ui" or r.mode == "fast", what .. ": refresh " .. r.mode)
            end
        end
        h.idle()

        -- A plain message: a strip, gone after 3 s, refreshing only itself.
        local refreshes = h.watchRefreshes()
        local msg = InfoMessage:new{ text = "File '\226\129\168/mnt/us/documents/my book.xyz\226\129\169' is not supported." }
        show(msg)
        h.shot("strip-unsupported")
        h.assert(msg.toast, "a plain message must let taps through")
        h.assert(msg.movable.dimen.y > H * 0.85, "not a strip at the bottom")
        h.wait(3.2)
        h.assert(not shown(msg), "still there after 3 s")
        region_only(refreshes, "message")

        show(InfoMessage:new{ text = "KOReader: " .. TITLE .. " " .. TITLE })
        h.shot("strip-long-unknown")
        h.wait(3.2)

        -- Opening a file says nothing.
        refreshes = h.watchRefreshes()
        local opening = InfoMessage:new{ text = "Opening file '/mnt/us/documents/a.epub'.", timeout = 0.0 }
        UIManager:show(opening)
        UIManager:forceRePaint()
        h.shot("opening-nothing")
        h.idle()
        h.assert(not shown(opening), "the opening message stayed")
        h.assert(#refreshes == 0, "the opening message refreshed the screen")

        -- A caller that waits for the tap keeps it, and keeps its message.
        local dismissed = 0
        local waiting = InfoMessage:new{ text = "Searching… (tap to cancel)", dismiss_callback = function() dismissed = dismissed + 1 end }
        show(waiting)
        h.wait(3.5)
        h.assert(shown(waiting) and not waiting.toast, "a message somebody waits for went away")
        h.tap(W / 2, H / 3)
        h.assert(dismissed == 1 and not shown(waiting), "dismiss_callback " .. dismissed)

        -- The dictionary's progress message gets its dismiss_callback after it is shown.
        local Trapper = require("ui/trapper")
        local progress, completed = InfoMessage:new{ text = "Searching dictionary for:\nwhale", show_delay = 0.5 }, nil
        UIManager:show(progress)
        Trapper:wrap(function() completed = Trapper:dismissablePopen("sleep 5; echo done", progress) end)
        h.wait(4)
        h.assert(shown(progress), "the lookup's message timed out")
        h.wait(3)
        h.assert(completed == true, "the lookup was cancelled by itself: " .. tostring(completed))
        close(progress)

        -- Notification
        local note = Notification:new{ text = "No results on following pages" }
        show(note)
        h.shot("notification")
        h.assert(note.frame.dimen.y > H * 0.85 and note.timeout == 3, "notification strip")
        h.wait(3.2)
        h.assert(not shown(note), "notification stayed")

        -- A question: the sheet.
        local calls = {}
        local function box(o)
            o = o or {}
            o.text = o.text or "Do you want to remove this book?\n\n" .. TITLE .. " will be removed from the Kindle."
            o.ok_text = o.ok_text or "Remove"
            o.ok_callback = o.ok_callback or function() calls[#calls + 1] = "ok" end
            o.cancel_callback = function() calls[#calls + 1] = "cancel" end
            return show(ConfirmBox:new(o))
        end
        refreshes = h.watchRefreshes()
        local b = box()
        h.shot("confirm")
        local ok_key = h.find("ask_ok").dimen
        local under = require("device").screen:getHeight() - ok_key.y - ok_key.h
        h.assert(math.abs(under - require("kandle/units").u(require("kandle/ui/sheet").KEY_GAP)) <= 2,
                 "not KEY_GAP under the keys: " .. under)
        h.tap("ask_ok")
        h.assert(table.concat(calls, ",") == "ok" and not shown(b), "ok: " .. table.concat(calls, ","))
        region_only(refreshes, "question")
        calls = {}
        b = box()
        h.tap("ask_cancel")
        h.assert(table.concat(calls, ",") == "cancel" and not shown(b), "cancel")
        calls = {}
        b = box()
        h.tap(W / 2, 100)
        h.assert(table.concat(calls, ",") == "cancel" and not shown(b), "tap outside")
        calls = {}
        b = box{ keep_dialog_open = true }
        h.tap("ask_ok")
        h.assert(shown(b), "keep_dialog_open closed")
        close(b)

        calls = {}
        b = box{ text = "Update the Kindle?", ok_text = "Update", other_buttons = { {
            { text = "Маш урт нэртэй товчлуур дараа сануул", callback = function() calls[#calls + 1] = "later" end },
            { text = "Skip", callback = function() calls[#calls + 1] = "skip" end },
        } } }
        local CheckButton = require("ui/widget/checkbutton")
        local check = CheckButton:new{ text = "Do not ask again", parent = b }
        b:addWidget(check)
        b:addWidget(CheckButton:new{ text = "Дахин бүү асуу", parent = b })
        UIManager:setDirty(b, "ui")
        h.idle()
        h.shot("confirm-rows")
        h.tap(math.floor(check.dimen.x + 20), math.floor(check.dimen.y + check.dimen.h / 2))
        h.assert(check.checked, "the added check box does not answer")
        h.tap("ask_other_1_2")
        h.assert(table.concat(calls, ",") == "skip" and not shown(b), "other button: " .. table.concat(calls, ","))

        local MultiConfirmBox = require("ui/widget/multiconfirmbox")
        calls = {}
        local multi = show(MultiConfirmBox:new{
            text = "Which font should this be?",
            choice1_text = "Default", choice1_callback = function() calls[#calls + 1] = "1" end,
            choice2_text = "Fallback", choice2_callback = function() calls[#calls + 1] = "2" end,
        })
        h.shot("multiconfirm")
        h.tap("ask_choice2")
        h.assert(table.concat(calls) == "2" and not shown(multi), "choice 2")

        -- A strip never covers a sheet.
        local under = show(InfoMessage:new{ text = "No network" })
        b = box()
        h.assert(not shown(under), "a strip over a sheet")
        close(b)

        local ButtonDialog = require("ui/widget/buttondialog")
        calls = {}
        local dialog
        dialog = ButtonDialog:new{ title = TITLE, buttons = {
            { { text = "Open", id = "open", callback = function() calls[#calls + 1] = "open" end },
              { text = "Details", callback = function() end } },
            { { text = "Remove", callback = function() UIManager:close(dialog) end } },
        } }
        refreshes = h.watchRefreshes()
        show(dialog)
        h.shot("buttondialog")
        h.assert(dialog:getButtonById("open"), "getButtonById")
        h.tap("Open")
        h.assert(table.concat(calls) == "open", "button dialog callback")
        h.tap("Remove")
        h.assert(not shown(dialog), "button dialog stayed")
        region_only(refreshes, "button dialog")

        local InputDialog = require("ui/widget/inputdialog")
        local input
        input = InputDialog:new{ title = "Search this book", input = "", input_hint = "Word or phrase", buttons = { {
            { text = "Cancel", id = "close", callback = function() UIManager:close(input) end },
            { text = "Search", is_enter_default = true, callback = function() calls[#calls + 1] = input:getInputText() end },
        } } }
        show(input)
        input:onShowKeyboard()
        h.idle()
        h.type("кит")
        h.key("a")
        h.shot("input")
        calls = {}
        h.tap("Search")
        h.assert(table.concat(calls) == "китa", "input text: " .. table.concat(calls))
        h.tap("Cancel")
        h.assert(not shown(input), "input stayed")

        local MultiInputDialog = require("ui/widget/multiinputdialog")
        local many
        many = MultiInputDialog:new{ title = "Sign in", fields = { { hint = "Name" }, { hint = "Password", text_type = "password" } },
            buttons = { { { text = "Cancel", id = "close", callback = function() UIManager:close(many) end } } } }
        show(many)
        many:onShowKeyboard()
        h.idle()
        h.shot("multiinput")
        h.tap("Cancel")
        h.assert(not shown(many), "multi input stayed")

        local SpinWidget = require("ui/widget/spinwidget")
        local spin = show(SpinWidget:new{ title_text = "Line spacing", value = 3, value_min = 1, value_max = 9, ok_always_enabled = true,
            callback = function(s) calls = { s.value } end })
        h.shot("spin")
        h.tap("Apply")
        h.assert(calls[1] == 3 and not shown(spin), "spin value")

        local DateTimeWidget = require("ui/widget/datetimewidget")
        local when = show(DateTimeWidget:new{ hour = 12, min = 30, title_text = "Set time", callback = function() end })
        h.shot("datetime")
        close(when)

        local KeyValuePage = require("ui/widget/keyvaluepage")
        local page = show(KeyValuePage:new{ title = "Book details", kv_pairs = { { "Title", TITLE }, { "Pages", "312" }, { "Author", "" } } })
        h.shot("keyvalue")
        close(page)

        local TextViewer = require("ui/widget/textviewer")
        local viewer = show(TextViewer:new{ title = "Note", text = (TITLE .. ". "):rep(5) })
        h.shot("textviewer")
        close(viewer)

        local Menu = require("ui/widget/menu")
        local menu = show(Menu:new{ title = "Bookmarks", width = W - 100, height = H - 400,
            item_table = { { text = TITLE, mandatory = "12" }, { text = "Chapter 58, Brit", mandatory = "301" } } })
        h.shot("menu")
        close(menu)

        local ProgressbarDialog = require("ui/widget/progressbardialog")
        calls = {}
        local loader = ProgressbarDialog:new{ title = "Downloading", subtitle = TITLE, progress_max = 100,
            refresh_time_seconds = 0.1, cancel_callback = function() calls[#calls + 1] = "stopped" end }
        refreshes = h.watchRefreshes()
        loader:show()
        h.idle()
        h.wait(0.3)
        loader:reportProgress(62)
        h.shot("progress")
        region_only(refreshes, "loader")
        h.tap("progress_cancel")
        h.idle()
        h.shot("progress-stop")
        h.tap("ask_ok")
        h.idle()
        h.assert(calls[1] == "stopped" and not shown(loader), "loader cancel")

        local TrapWidget = require("ui/widget/trapwidget")
        local trap = show(TrapWidget:new{ text = "Translating… (tap to cancel)" })
        h.shot("trapwidget")
        close(trap)

        -- An error in our part leaves stock's widget, working.
        local notice = require("kandle/ui/notice")
        local strip = notice.strip
        notice.strip = function() error("thrown on purpose") end
        local stock = show(InfoMessage:new{ text = "Stock box" })
        notice.strip = strip
        h.shot("fallback-stock")
        h.assert(shown(stock) and stock.movable.dimen.y < H * 0.7, "no stock box after an error")
        close(stock)

        -- The words.
        local tidy = require("kandle/ui/notice").tidy
        for _, case in ipairs({
            { "Could not read /mnt/us/documents/My Book.epub because it is damaged", "Could not read because it is damaged" },
            { "Could not reach https://example.org/a/b today", "Could not reach today" },
            { "Saved to /mnt/us/koreader/clipboard today", "Saved to today" },
            { "Cannot open '/mnt/us/a b/c d'", "Cannot open" },
            { "/mnt/us/documents/a.epub is missing", "is missing" },
            { "Low battery level: 7 %\n\nDismiss battery level alert?", "Battery low\n\n7% left. Stop this reminder?" },
            { "Ном олдсонгүй: Алтан товч", "Ном олдсонгүй: Алтан товч" },
            { "Wi-Fi and/or USB", "Wi-Fi and/or USB" },
            { "x.lua:12: attempt to index a nil value", "Something went wrong" },
        }) do
            h.assert(tidy(case[1]) == case[2], "tidy " .. case[1] .. " -> " .. tostring(tidy(case[1])))
        end
        h.assert(tidy("") == nil and tidy(nil) == nil, "empty text")

        -- A very long text is built once, and its sheet stays on the screen.
        local logger = require("kandle/log")
        local info, lines = logger.info, 0
        logger.info = function(...) if ... == "message:" then lines = lines + 1 end return info(...) end
        local long = ("Урт өгүүлбэр үргэлжилнэ. "):rep(130)
        local huge = show(ConfirmBox:new{ text = long })
        h.assert(lines == 1, "long question logged " .. lines .. " times")
        h.assert(huge.movable.dimen.y >= 0, "sheet off the screen")
        h.shot("confirm-long")
        close(huge)
        lines = 0
        huge = show(InfoMessage:new{ text = long })
        h.assert(lines == 1, "long message logged " .. lines .. " times")
        h.assert(huge.text == long, "the text was not given back")
        close(huge)
        logger.info = info

        -- Over the keyboard a message takes the tap: no hidden key is pressed.
        local field
        field = InputDialog:new{ title = "Search this book", input = "кит", buttons = { {
            { text = "Cancel", id = "close", callback = function() UIManager:close(field) end },
        } } }
        show(field)
        field:onShowKeyboard()
        h.idle()
        local err = show(InfoMessage:new{ text = "No results in the document" })
        h.shot("strip-over-keyboard")
        h.tap(W / 2, H - 50)
        h.assert(not shown(err) and field:getInputText() == "кит", "the tap reached the keyboard: " .. field:getInputText())
        err = show(InfoMessage:new{ text = "No results in the document" })
        h.assert(err.movable.dimen.y == 0, "the strip is not at the top")
        h.wait(3.5)
        h.assert(not shown(err), "the strip over the keyboard stayed")
        local above = show(Notification:new{ text = "Too many hits" })
        h.shot("notification-over-keyboard")
        h.assert(above.frame.dimen.y == 0, "notification over the keyboard")
        close(above)
        close(field)

        -- A list anchored to something stays there.
        local anchored = show(ButtonDialog:new{ anchor = require("ui/geometry"):new{ x = 100, y = 300, w = 10, h = 10 },
            buttons = { { { text = "Define", callback = function() end } } } })
        h.shot("anchored")
        h.assert(anchored.movable.dimen.y < H / 2, "anchored dialog was moved")
        close(anchored)

        -- Safe mode has no patches: its message is a strip of our own.
        require("kandle/safemode").menuItem("file").callback()
        h.idle()
        local own = top()
        h.assert(own.toast and own.onKandleNoticeTap, "safe mode did not use the strip")
        h.shot("safemode-strip")
        h.tap(W / 2, H / 3)
        h.assert(not shown(own), "safe mode strip stayed")

        -- A real broken book from the Library.
        require("kandle/library").open(h.book("broken"))
        h.wait(1.5)
        h.shot("broken-book")
        h.log("broken", h.stack())
        h.wait(3)
        h.assert(not h.reader() and router.current(), "not back in the Library: " .. h.stack())

        -- In a book: the tap that sends the strip away turns the page too.
        require("kandle/library").open(h.book("moby"))
        h.wait(2)
        h.idle()
        h.assert(h.reader(), "no reader")
        local before = h.reader():getCurrentPage()
        local over = show(InfoMessage:new{ text = "No network" })
        h.shot("strip-on-page")
        h.tap(W * 0.85, H / 2)
        h.idle()
        h.assert(not shown(over), "the tap left the strip")
        h.assert(h.reader():getCurrentPage() > before, "the tap did not turn the page")
    end,
}
