-- Stand-in for KOReader's libopenlipclua (see world.lua): the calls frontend/device/kindle/device.lua makes.
local world = require("world")
local function hasharray(entries)
    local ha = { entries = entries or {} }
    function ha:add_hash() self.entries[#self.entries + 1] = {} end
    function ha:put_string(i, k, v) self.entries[i + 1][k] = v end
    ha.put_int = ha.put_string
    function ha:to_table() return self.entries end
    function ha:destroy() end
    return ha
end
local handle = {}
function handle:new_hasharray() return hasharray() end
function handle:access_hash_property(source, prop, input)
    return hasharray(world.hash(source, prop, input.entries))
end
function handle:get_string_property(source, prop) return world.get(source, prop) end
function handle:close() end
return { open_no_name = function() return setmetatable({}, { __index = handle }) end }
