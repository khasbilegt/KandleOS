--- Our own strings, translated from l10n/<lang>.lua (a table of English -> translation).
local root = require("kandle/env").root

local strings
local function load_strings()
    local lang = G_reader_settings and G_reader_settings:readSetting("language") or "en"
    local chunk = loadfile(("%s/l10n/%s.lua"):format(root, tostring(lang):match("^%a+") or "en"))
    strings = chunk and chunk() or {}
end

return function(s)
    if not strings then load_strings() end
    return strings[s] or s
end
