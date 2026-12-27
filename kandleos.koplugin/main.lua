-- KandleOS. SPDX-License-Identifier: AGPL-3.0-or-later (see LICENSE).
local source = debug.getinfo(1, "S").source
local root = source:match("^@(.*)/[^/]*$") or "."
if not root:match("^/") and not root:match("^%./") then root = "./" .. root end

-- PluginLoader restores package.path after loading, so resolve our modules ourselves.
if not package.loaded["kandle/env"] then
    table.insert(package.loaders, function(name)
        if not name:match("^kandle/") then return end
        local chunk, err = loadfile(root .. "/" .. name .. ".lua")
        return chunk or ("\n\t" .. tostring(err))
    end)
    package.loaded["kandle/env"] = { root = root }
end

local WidgetContainer = require("ui/widget/container/widgetcontainer")
local safemode = require("kandle/safemode")

local KandleOS = WidgetContainer:extend{ name = "kandleos", is_doc_only = false }

-- Runs once per process: PluginLoader caches the module.
local safe_reason = safemode.begin(root)
if not safe_reason then
    require("kandle/app").start(root)
end

function KandleOS:init()
    if self.ui and self.ui.menu then self.ui.menu:registerToMainMenu(self) end
end

function KandleOS:addToMainMenu(menu_items)
    if safe_reason then
        menu_items.kandleos = safemode.menuItem(safe_reason)
    else
        menu_items.kandleos = require("kandle/app").menuItem()
    end
end

-- A clean quit is not a failed start.
function KandleOS:onRestart()
    if safe_reason then return end
    require("kandle/app_state").quit()
    -- A question still out ends with us (its process would end by itself too).
    local ai = package.loaded["kandle/ai"]
    if ai then pcall(ai.stop) end
end

-- "Exit" ends with code 0, which the supervisor would count as a crash: ask for Amazon's system.
-- An Exit with a callback is not the person's (our own quit, an update install).
function KandleOS:onExit(callback)
    self:onRestart()
    local system = require("kandle/system")
    if not callback and system.supervised() then system.write("action", "stock") end
end

return KandleOS
