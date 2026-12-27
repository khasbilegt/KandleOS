-- books: moby fieldnotes
-- portable: yes
-- Our controls over an EPUB and a PDF, by gestures, under the supervisor's environment: one sheet, never
-- KOReader's menus; scrub, bookmark, keys, a broken build, the way out, and on to Amazon's system.
local ffi = require("ffi")
pcall(ffi.cdef, "int setenv(const char *, const char *, int);")
local RUN = "/out"

local function read(name)
    local f = io.open(RUN .. "/kandleos." .. name, "r")
    if not f then return nil end
    local text = f:read("*l")
    f:close()
    return text
end

return {
    setup = function(h)
        ffi.C.setenv("KANDLEOS_SUPERVISED", "1", 1)
        ffi.C.setenv("KANDLEOS_RUN_DIR", RUN, 1)
        for _, name in ipairs({ "beat", "touched", "action" }) do os.remove(RUN .. "/kandleos." .. name) end
        h.seed("moby", { percent = 0.4, ago = 60 })
        h.seed("fieldnotes", { percent = 0.1, ago = 600 })
        -- The corner actions as a Kindle has them saved, the light's among them (no light in the emulator).
        local DataStorage = require("datastorage")
        local gestures = require("luasettings"):open(DataStorage:getSettingsDir() .. "/gestures.lua")
        gestures:saveSetting("gesture_fm", {})
        gestures:saveSetting("gesture_reader", {
            tap_top_left_corner = { toggle_page_flipping = true },
            tap_top_right_corner = { toggle_bookmark = true },
            tap_left_bottom_corner = { toggle_frontlight = true },
        })
        gestures:saveSetting("custom_multiswipes", {})
        gestures:flush()
    end,
    run = function(h)
        local UIManager = require("ui/uimanager")
        local Screen = require("device").screen
        local router = require("kandle/router")
        local W, H = Screen:getWidth(), Screen:getHeight()

        local function screen() return router.current() and router.current().kandle_screen end
        local function sheets()
            local n = 0
            for _, window in ipairs(UIManager._window_stack) do
                if window.widget.kandle_screen == "reader_controls" then n = n + 1 end
            end
            return n
        end
        local function no_stock(when)
            local reader = h.reader()
            h.assert(not reader.menu.menu_container, "stock top menu " .. when .. ": " .. h.stack())
            h.assert(not reader.config.config_dialog, "stock bottom panel " .. when .. ": " .. h.stack())
        end
        local opens = {
            ["tap top"] = function() h.tap(W / 2, math.floor(H * 0.05)) end,
            ["tap bottom"] = function() h.tap(W / 2, math.floor(H * 0.92)) end,
            -- Below the top strip, which is the quick panel's.
            ["swipe down"] = function() h.swipe("south", W / 2, math.floor(H * 0.09)) end,
            ["swipe up"] = function() h.swipe("north", W / 2, math.floor(H * 0.95)) end,
        }
        local function open(how)
            opens[how or "tap top"]()
            h.idle()
            h.assert(sheets() == 1, how .. ": " .. sheets() .. " sheets: " .. h.stack())
            no_stock(how or "tap top")
        end
        local function close()
            local page = h.reader():getCurrentPage()
            h.tap(W / 2, H / 2); h.idle()
            h.assert(h.reader():getCurrentPage() == page, "the closing tap turned the page")
            h.assert(sheets() == 0, "a tap on the page did not close: " .. h.stack())
        end
        -- No ground of the open controls may end inside a line of the page.
        local function whole_lines(when)
            h.idle()
            local lines = require("kandle/ui/page_lines").get(h.reader())
            for _, area in ipairs(router.current().areas) do
                local y = area.dock == "top" and area.dimen.h or area.dimen.y
                for _, l in ipairs(lines) do
                    h.assert(y <= l.top + 3 or y >= l.bottom - 3,
                             ("%s: the %s ground at %d cuts the line %d-%d"):format(when, area.dock, y, l.top, l.bottom))
                end
            end
            h.log(when, "lines", #lines)
        end
        local function top_widget() return UIManager._window_stack[#UIManager._window_stack].widget end
        local function scrub(f)
            local bar = h.find("reader_scrubber").dimen
            h.tap(math.floor(bar.x + bar.w * f), math.floor(bar.y + bar.h / 2))
            h.idle()
        end

        h.wait(4); h.idle(40)
        h.assert(screen() == router.START, "not at the start screen: " .. h.stack())

        local function read_book(name)
            require("kandle/library").open(h.book(name)); h.wait(2); h.idle(40)
        end

        --- Real taps all along the top and bottom edges, the corners among them: each opens the controls,
        --- and does nothing else.
        local function edges(tag)
            local reader = h.reader()
            local corner_x, corner_y = math.floor(W / 8), math.floor(H / 8)
            local xs = { 0, 20, corner_x - 1, corner_x + 1, math.floor(W / 4), math.floor(W / 2),
                         math.floor(3 * W / 4), W - corner_x - 1, W - corner_x + 1, W - 20, W - 1 }
            local ys = { 0, 20, math.floor(corner_y / 2), corner_y - 2,
                         H - corner_y + 2, H - math.floor(H / 13) + 2, H - 20, H - 1 }
            local page, marked, bad = reader:getCurrentPage(), reader.bookmark:isPageBookmarked(), {}
            for _, y in ipairs(ys) do
                for _, x in ipairs(xs) do
                    h.gesture("tap", x, y)
                    local ok = sheets() == 1 and reader:getCurrentPage() == page and not reader.view.flipping_visible
                        and reader.bookmark:isPageBookmarked() == marked
                    if not ok then
                        bad[#bad + 1] = ("%d,%d (sheets %d, page %d)"):format(x, y, sheets(), reader:getCurrentPage())
                    end
                    require("kandle/router").closeSheets()
                    if reader:getCurrentPage() ~= page then reader:handleEvent(require("ui/event"):new("GotoPage", page)) end
                    h.wait(0.45)
                end
            end
            h.assert(#bad == 0, tag .. ": no controls at " .. table.concat(bad, "; "))
            h.log(tag, "edge points", #xs * #ys)
        end

        local function through(tag, name, percent)
            read_book(name)
            local reader = h.assert(h.reader(), tag .. " did not open: " .. h.stack())
            reader:handleEvent(require("ui/event"):new("GotoPercent", percent)); h.idle()
            h.log(tag, "pages", reader.document:getPageCount(), "chapters", #reader.toc:getTocTicksFlattened())
            no_stock("on opening")
            for _, how in ipairs({ "tap top", "tap bottom", "swipe down", "swipe up" }) do
                open(how)
                close()
            end
            edges(tag)
            h.gesture("tap", 0, 0); h.idle()
            h.shot(tag .. "-0-from-the-corner")
            close()

            open("tap top")
            whole_lines(tag .. " opened")
            h.shot(tag .. "-1-controls-no-times")
            local before = reader:getCurrentPage()
            scrub(0.7)
            local page = reader:getCurrentPage()
            h.log(tag, "scrubbed", before, "->", page)
            local want = math.floor(0.7 * (reader.document:getPageCount() - 1) + 0.5) + 1
            h.assert(math.abs(page - want) <= math.max(1, want * 0.02) and page ~= before and sheets() == 1,
                     ("scrub went to %d, not %d"):format(page, want))
            whole_lines(tag .. " scrubbed")
            h.shot(tag .. "-2-scrubbed")

            h.assert(not reader.bookmark:isPageBookmarked(), "bookmarked already")
            h.tap("reader_bookmark"); h.idle()
            h.assert(reader.bookmark:isPageBookmarked() and sheets() == 1, "no bookmark")
            h.shot(tag .. "-3-bookmarked")
            h.tap("reader_bookmark"); h.idle()
            h.assert(not reader.bookmark:isPageBookmarked(), "bookmark stayed")
            h.tap("reader_bookmark"); h.idle()

            -- Times, with statistics that have seen enough of the book.
            local stats = h.assert(reader.statistics, "no statistics plugin")
            stats.settings.is_enabled, stats.avg_time, stats.book_read_pages = true, 40, 10
            close()
            open("tap top")
            h.shot(tag .. "-4-times")

            -- Our Contents and Type (reader_sheets checks them), then KOReader's own search and bookmarks:
            -- each above the page with the controls gone.
            for _, key in ipairs({ "contents", "type", "search", "bookmarks" }) do
                if sheets() == 0 then open("tap top") end
                h.tap("reader_" .. key); h.wait(1); h.idle()
                h.assert(sheets() == 0 and top_widget() ~= reader.dialog, key .. " opened nothing: " .. h.stack())
                no_stock("after " .. key)
                h.shot(tag .. "-5-" .. key)
                -- Close whatever it put up.
                while top_widget().name ~= "ReaderUI" do UIManager:close(top_widget()) end
                h.idle()
            end
            h.assert(h.reader() == reader, "left the book")
        end

        through("epub", "moby", 40)
        open("tap top")
        h.tap("reader_leave"); h.wait(2); h.idle(40)
        h.assert(not h.reader() and screen() == router.START and sheets() == 0, "not at the start screen: " .. h.stack())
        h.shot("start")
        h.settings()
        h.tap("leave"); h.idle()
        h.assert(h.find("stock"), "no way to Amazon's system from Settings")
        h.tap("cancel"); h.idle()
        router.tab(router.START); h.idle()

        -- The PDF is the other book.
        through("pdf", "fieldnotes", 10)
        local reader = h.reader()

        -- Controls that cannot be built: no stock menu, no restart, the page still turns.
        reader:handleEvent(require("ui/event"):new("GotoPage", 2)); h.idle()
        local ticks = reader.toc.getTocTicksFlattened
        reader.toc.getTocTicksFlattened = function() error("broken on purpose") end
        local function ask(how)
            opens[how](); h.idle()
            h.assert(sheets() == 0, "a broken sheet showed")
            no_stock("when broken")
            local n = 0
            for _, window in ipairs(UIManager._window_stack) do
                if window.widget.ok_text then n = n + 1 end
            end
            h.assert(n == 1, how .. ": " .. n .. " questions: " .. h.stack())
        end
        ask("tap top")
        h.shot("broken-1-question")
        h.tap("Keep reading"); h.idle()
        local page = reader:getCurrentPage()
        h.tap(W - 60, H / 2); h.idle()
        h.assert(h.reader() == reader and reader:getCurrentPage() > page, "the page does not turn")
        ask("swipe up")
        h.tap("Keep reading"); h.idle()
        reader.toc.getTocTicksFlattened = ticks

        -- A key that throws: same question, no restart.
        open("tap top")
        local toggle = reader.bookmark.onToggleBookmark
        reader.bookmark.onToggleBookmark = function() error("broken on purpose") end
        h.tap("reader_bookmark"); h.idle()
        reader.bookmark.onToggleBookmark = toggle
        h.assert(sheets() == 0 and top_widget().ok_text, "no question after a failed key: " .. h.stack())
        h.tap("Close the book"); h.wait(2); h.idle(40)
        h.assert(not h.reader() and screen() == router.START, "the question did not leave: " .. h.stack())
        h.assert(not read("action"), "something asked the supervisor: " .. tostring(read("action")))

        -- And the PDF again, out by our own key.
        read_book("fieldnotes")
        h.assert(h.reader() and h.reader().document.file:match("%.pdf$"), "not the PDF: " .. h.stack())
        open("tap top")
        h.tap("reader_leave"); h.wait(2); h.idle(40)
        h.assert(not h.reader() and screen() == router.START and sheets() == 0, "PDF: not at the start screen: " .. h.stack())

        h.settings()
        h.assert(screen() == "settings", "no Settings: " .. h.stack())
        h.shot("settings")
        h.tap("leave"); h.idle()
        h.tap("stock"); h.idle()
        h.wait(1)
        local exit = os.exit
        os.exit = function(code, close_) -- luacheck: ignore
            if read("action") ~= "stock" or code ~= 0 then
                local f = assert(io.open("/out/result.txt", "w"))
                f:write(("left with code %s, action %s"):format(tostring(code), tostring(read("action"))), "\n")
                f:close()
            end
            exit(code, close_)
        end
        h.quits(function() h.tap("yes") end)
    end,
}
