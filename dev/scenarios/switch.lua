-- books: dune
-- portable: yes
-- Settings > Start-up and an immediate restart, both ways, under the real supervisor (dev/session_test.py):
-- the first run is in app mode and chooses KandleOS, the second was started by the hook and chooses Amazon's
-- system, the third was tapped in Amazon's library again and closes.
local function count()
    local file = io.open("/out/runs", "r")
    local n = file and file:read("*n") or 0
    if file then file:close() end
    return n
end

local STEPS = {
    { app = true, was = "amazon", choose = "kandleos", leave = "reboot" },
    { app = false, was = "kandleos", choose = "amazon", leave = "reboot" },
    { app = true, was = "amazon", leave = "stock" },
}

return {
    setup = function()
        local n = count() + 1
        local file = assert(io.open("/out/runs", "w"))
        file:write(n, "\n"); file:close()
        -- The harness writes one result for each run.
        local exit = os.exit
        os.exit = function(code, close) -- luacheck: ignore
            local result = io.open("/out/result.txt", "r")
            local all = assert(io.open("/out/results", "a"))
            all:write(n, " code ", tostring(code), " ", result and result:read("*l") or "no result", "\n")
            all:close()
            if result then result:close() end
            exit(code, close)
        end
    end,
    run = function(h)
        local startup, router = require("kandle/startup"), require("kandle/router")
        local step = h.assert(STEPS[count()], "started once too often")
        h.wait(4); h.idle(40)
        h.assert(startup.app() == step.app, "app mode: " .. tostring(startup.app()))
        h.assert(startup.current() == step.was, "starts with " .. startup.current())
        h.settings()
        if step.choose then
            h.tap("start_up"); h.idle()
            h.tap("start_" .. step.choose); h.idle()
            h.assert(startup.current() == step.choose, "not chosen: " .. startup.current())
            h.tap("back"); h.idle()
            h.assert(router.current().kandle_screen == "settings", h.stack())
        end
        h.tap("leave"); h.idle()
        h.tap(step.leave); h.idle()
        h.quits(function() h.tap("yes") end)
    end,
}
