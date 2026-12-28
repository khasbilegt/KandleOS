-- books: dune
-- With two strikes recorded the plugin must change nothing.
return {
    setup = function()
        local path = require("datastorage"):getSettingsDir() .. "/kandleos_strikes"
        local f = assert(io.open(path, "w"))
        f:write("2\n")
        f:close()
    end,
    run = function(h)
        h.log("stack", h.stack())
        h.assert(not package.loaded["kandle/compat"], "compat was loaded")
        h.assert(not package.loaded["kandle/router"], "router was loaded")
        h.shot("safe-mode")
    end,
}
