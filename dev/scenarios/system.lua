-- books: moby
-- The supervisor's side, played here. KANDLE_CASE picks how KandleOS is left (run each):
--   stock (default): beat, tap, request from a book;  exit: KOReader's "Exit";  restart: "Restart KOReader";
--   page: only a page turned by tapping;  tap: a tap throws in a book;  build: the start screen throws;  load: a feature file does not load.
-- Supervised files and the exit code land in the --out directory.
local case = os.getenv("KANDLE_CASE") or "stock"
local CODE = { stock = 0, exit = 0, restart = 85, page = 0, tap = 1, build = 1, load = 1 }
local WORD = { stock = "stock", exit = "stock", page = "stock" }

local ffi = require("ffi")
pcall(ffi.cdef, "int setenv(const char *, const char *, int);")

local function read(name)
    local f = io.open("/out/kandleos." .. name, "r")
    if not f then return nil end
    local text = f:read("*l")
    f:close()
    return text
end

local function put(name, text)
    local f = assert(io.open("/out/" .. name, "w"))
    f:write(text, "\n")
    f:close()
end

return {
    setup = function(h)
        ffi.C.setenv("KANDLEOS_SUPERVISED", "1", 1)
        ffi.C.setenv("KANDLEOS_RUN_DIR", "/out", 1)
        for _, name in ipairs({ "beat", "touched", "action" }) do os.remove("/out/kandleos." .. name) end
        -- Old strikes must not matter here.
        local settings = require("datastorage"):getSettingsDir()
        local f = assert(io.open(settings .. "/kandleos_strikes", "w"))
        f:write("2\n")
        f:close()

        -- reader.lua ends with os.exit: check there what the supervisor would find.
        local exit = os.exit
        os.exit = function(code, close) -- luacheck: ignore
            local DocSettings = require("docsettings")
            local percent = DocSettings:open(h.book("moby")):readSetting("percent_finished")
            local got = ("code %s, action %s, percent %s"):format(tostring(code), tostring(read("action")), tostring(percent))
            h.log("leaving:", got)
            local good = code == CODE[case] and read("action") == WORD[case]
            if case == "stock" or case == "tap" then good = good and percent and percent > 0 end
            if case == "tap" then good = good and not read("touched") end
            if case == "build" or case == "load" then good = good and not read("beat") end
            -- A failure the harness already reported stays.
            local before = io.open("/out/result.txt", "r")
            local failed = before and before:read("*l") ~= "ok"
            if before then before:close() end
            if not failed then put("result.txt", good and "ok" or case .. ": " .. got) end
            exit(code == 85 and 0 or code, close) -- the emulator wrapper would start 85 again
        end

        if case == "build" then
            package.preload["kandle/library"] = function()
                return setmetatable({}, { __index = function()
                    return function() error("thrown on purpose while building the start screen") end
                end })
            end
        elseif case == "load" then
            local dofile_ = dofile
            dofile = function(path, ...) -- luacheck: ignore
                if path:match("features/lockscreen%.lua$") then error("thrown on purpose at load") end
                return dofile_(path, ...)
            end
        end
    end,
    run = function(h)
        if case == "build" or case == "load" then error("a failed start is still running") end
        local UIManager = require("ui/uimanager")
        local Event = require("ui/event")
        local router = require("kandle/router")
        local system = require("kandle/system")

        h.assert(read("beat"), "no beat with the first screen up")
        h.assert(not read("touched"), "touched before any tap")

        local thrown = false
        local S = require("kandle/ui/screen"):extend{}
        function S:build(canvas)
            local Tap = require("kandle/ui/tap")
            canvas:add(0, 0, Tap:new{ id = "open", w = 600, h = 100, on_tap = function()
                require("kandle/library").open(h.book("moby"))
            end })
            canvas:add(0, 100, Tap:new{ id = "throw", w = 600, h = 100, on_tap = function()
                thrown = true
                error("thrown on purpose from a tap")
            end })
        end
        router.register("probe", function() return S:new{} end)
        router.open("probe")
        h.idle()

        -- A tap that throws is no proof of a working screen.
        if case == "tap" or case == "page" then
            require("kandle/library").open(h.book("moby"))
        else
            h.tap("open")
            h.assert(read("touched"), "no mark after a tap")
        end
        h.wait(2)
        h.idle()
        h.assert(h.reader(), "no reader")
        if case == "page" then
            -- Booted into a book: turning a page is the only tap there is.
            h.assert(not read("touched"), "touched before any tap")
            h.tap(1000, 800)
            h.assert(read("touched"), "a page turn was not marked")
        end
        h.swipe("west")
        UIManager:broadcastEvent(Event:new("GotoViewRel", 5))
        h.idle()

        local first = tonumber(read("beat"))
        h.wait(11)
        h.assert(tonumber(read("beat")) > first, "beat stopped at " .. first)

        h.quits(function()
            if case == "stock" or case == "page" then
                system.request("stock")
            elseif case == "exit" then
                UIManager:broadcastEvent(Event:new("Exit"))
            elseif case == "restart" then
                UIManager:broadcastEvent(Event:new("Restart"))
            else
                router.open("probe")
                h.idle()
                h.tap("throw")
                h.assert(thrown, "the throwing tap did not run")
                h.assert(not read("touched"), "a throwing tap was marked")
            end
        end)
    end,
}
