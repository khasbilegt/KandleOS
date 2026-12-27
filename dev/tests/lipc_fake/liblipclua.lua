-- Stand-in for the Kindle's liblipclua (see world.lua): the calls KOReader makes on it, no others.
local world = require("world")
local handle = {}
function handle:get_string_property(source, prop) return world.get(source, prop) end
function handle:get_int_property(source, prop) return world.get_int(source, prop) end
function handle:set_string_property(source, prop, value)
    assert(type(value) == "string")
    world.set(source, prop, value)
end
function handle:set_int_property(source, prop, value)
    assert(type(value) == "number")
    world.set(source, prop, value)
end
function handle:close() end
return { init = function() return setmetatable({}, { __index = handle }) end }
