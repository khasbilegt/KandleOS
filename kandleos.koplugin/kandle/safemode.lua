--- Two starts in a row that never reached a working screen, or a file named SAFE, disable KandleOS.
--- Not under the supervisor (kandle/system).
local DataStorage = require("datastorage")
local log = require("kandle/log")

local safemode = {}
local LIMIT = 2

local function counter_path()
    return DataStorage:getSettingsDir() .. "/kandleos_strikes"
end

local function exists(path)
    local f = io.open(path, "r")
    if f then f:close() return true end
    return false
end

local function read()
    local f = io.open(counter_path(), "r")
    if not f then return 0 end
    local n = tonumber(f:read("*l")) or 0
    f:close()
    return n
end

local function write(n)
    local f = io.open(counter_path(), "w")
    if f then
        f:write(n, "\n")
        f:close()
    end
end

--- Returns nil to start normally, else "file" or "strikes". Must run before anything is patched.
function safemode.begin(root)
    -- The supervisor counts failed starts and owns safe mode; bare KOReader would only look hung to it.
    if require("kandle/system").supervised() then return end
    if exists(root .. "/SAFE") or exists(DataStorage:getDataDir() .. "/SAFE") then
        log.warn("safe mode: SAFE file")
        return "file"
    end
    local n = read()
    if n >= LIMIT then
        log.warn("safe mode after", n, "failed starts")
        return "strikes"
    end
    write(n + 1)
end

function safemode.succeeded()
    os.remove(counter_path())
end

function safemode.menuItem(reason)
    local _ = require("kandle/gettext")
    return {
        text = _("KandleOS is in safe mode"),
        sorting_hint = "tools",
        callback = function()
            local text = _("Remove the file named SAFE, then restart.")
            if reason == "strikes" then
                safemode.succeeded()
                text = _("KandleOS will try again at the next start.")
            end
            -- Nothing is patched in safe mode: our strip, or stock's box if that fails.
            if not log.try("notice", function() require("kandle/ui/notice").show(text) end) then
                local UIManager = require("ui/uimanager")
                UIManager:show(require("ui/widget/infomessage"):new{ text = text })
            end
        end,
    }
end

return safemode
