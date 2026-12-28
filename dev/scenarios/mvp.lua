-- books: dune
-- portable: yes
-- The whole MVP under the supervisor, by taps: Library with one book, read, sleep, wake, close, progress,
-- Settings, restart into Amazon's system. The supervisor's files land in the --out directory.
local ffi = require("ffi")
pcall(ffi.cdef, "int setenv(const char *, const char *, int);")
local RUN = os.getenv("KANDLEOS_RUN_DIR") or "/out" -- dev/session_test.py: the supervisor's own directory

local function read(name)
    local f = io.open(RUN .. "/kandleos." .. name, "r")
    if not f then return nil end
    local text = f:read("*l")
    f:close()
    return text
end

--- The strings set directly in a canvas.
local function words(canvas)
    local list = {}
    for _, w in ipairs(canvas) do list[#list + 1] = type(w.text) == "string" and w.text or nil end
    return list
end

local function has(list, text)
    for _, s in ipairs(list) do
        if s == text then return true end
    end
    return false
end

return {
    setup = function(h)
        ffi.C.setenv("KANDLEOS_SUPERVISED", "1", 1)
        ffi.C.setenv("KANDLEOS_RUN_DIR", RUN, 1)
        for _, name in ipairs({ "beat", "touched", "action" }) do os.remove(RUN .. "/kandleos." .. name) end
        -- reader.lua ends with os.exit: check there what the supervisor would find.
        local exit = os.exit
        os.exit = function(code, close) -- luacheck: ignore
            local f = io.open("/out/result.txt", "r")
            local result = f and f:read("*l")
            if f then f:close() end
            local got = ("code %s, action %s"):format(tostring(code), tostring(read("action")))
            h.log("leaving:", got)
            if result == "ok" and not (code == 0 and read("action") == "stock") then
                f = assert(io.open("/out/result.txt", "w"))
                f:write("left with " .. got, "\n")
                f:close()
            end
            exit(code, close)
        end
    end,
    run = function(h)
        local UIManager = require("ui/uimanager")
        local Device = require("device")
        local router = require("kandle/router")
        local function screen() return router.current() and router.current().kandle_screen end

        h.wait(4); h.idle(40)
        h.assert(screen() == "home", "did not start at Home: " .. h.stack())
        h.assert(read("beat"), "no beat with Home up")
        h.shot("0-home")
        h.tap("tab_library"); h.idle()
        h.assert(screen() == "library", "no Library: " .. h.stack())
        h.assert(h.find("book_1") and not h.find("book_2"), "not one book")
        local title = h.find("book_1").kandle_label
        h.assert(h.find("book_1").canvas[1].read == 0, "the book is not new")
        h.shot("1-library")

        h.tap("book_1"); h.wait(2); h.idle()
        local reader = h.assert(h.reader(), "book did not open: " .. h.stack())
        h.assert(not router.current(), "Library left under the book: " .. h.stack())
        h.assert(read("touched"), "no mark after the tap")
        -- Well into the book, then one page by tapping.
        reader:handleEvent(require("ui/event"):new("GotoPercent", 40)); h.idle()
        local before = reader:getCurrentPage()
        h.tap(1000, 800); h.idle()
        local page = reader:getCurrentPage()
        h.assert(page > before, "a tap did not turn the page")
        h.shot("2-reader")

        h.suspend()
        local top = UIManager._window_stack[#UIManager._window_stack].widget
        h.assert(top.name == "ScreenSaver" and top[1][1] and top[1][1].at, "not our lockscreen: " .. h.stack())
        local lock = words(top[1][1])
        h.assert(has(lock, title), "lockscreen title: " .. table.concat(lock, " | "))
        h.shot("3-asleep")
        h.resume(); h.idle()
        h.assert(not Device.screen_saver_mode, "still asleep: " .. h.stack())
        h.assert(h.reader() == reader and reader:getCurrentPage() == page, "not on the same page")
        h.shot("4-awake")

        reader:onHome(); h.wait(2); h.idle(40)
        h.assert(not h.reader() and screen() == "home", "not back at Home: " .. h.stack())
        h.tap("tab_library"); h.idle()
        local read_so_far = h.find("book_1").canvas[1].read
        h.assert(read_so_far > 0 and read_so_far < 1, "no progress: " .. tostring(read_so_far))
        h.shot("5-library-progress")

        h.settings()
        h.assert(screen() == "settings", "no Settings: " .. h.stack())
        h.shot("6-settings")
        h.tap("leave"); h.idle()
        h.tap("stock"); h.idle()
        h.shot("7-asking")
        h.assert(not read("action"), "left without asking")
        h.wait(1)
        h.quits(function() h.tap("yes") end)
    end,
}
