--- Wires the modules together once per process.
local lfs = require("libs/libkoreader-lfs")
local log = require("kandle/log")

local app = {}

local function load_dir(root, sub)
    local dir = root .. "/" .. sub
    if lfs.attributes(dir, "mode") ~= "directory" then return true end
    local files, ok = {}, true
    for entry in lfs.dir(dir) do
        if entry:match("^[^.].*%.lua$") then table.insert(files, entry) end
    end
    table.sort(files)
    for _, file in ipairs(files) do
        ok = log.try(sub .. "/" .. file, dofile, dir .. "/" .. file) and ok
    end
    return ok
end

function app.start(root)
    local ok = log.try("start", function()
        local screens = load_dir(root, "screens")
        local features = load_dir(root, "features")
        log.try("defaults", require("kandle/defaults"))
        require("kandle/compat").install()
        assert(screens and features, "some files did not load")
        -- Reading a key that version 0.5 left open seals it.
        require("ui/uimanager"):scheduleIn(5, function()
            log.try("stored key", function() require("kandle/ai/store").key() end)
        end)
    end)
    -- Supervised, half a KandleOS is a failed start, not something to run.
    if not ok and require("kandle/system").supervised() then require("kandle/app_state").failed() end
end

function app.menuItem()
    local _ = require("kandle/gettext")
    return {
        text = _("KandleOS Library"),
        sorting_hint = "tools",
        callback = function() require("kandle/router").tab("library") end,
    }
end

return app
