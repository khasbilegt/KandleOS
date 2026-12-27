local logger = require("logger")

local log = {}
function log.info(...) logger.info("KandleOS:", ...) end
function log.warn(...) logger.warn("KandleOS:", ...) end
function log.err(...) logger.err("KandleOS:", ...) end

--- Calls fn; on error logs it and returns false.
function log.try(what, fn, ...)
    local ok, a, b = xpcall(fn, debug.traceback, ...)
    if not ok then
        log.err(what, "failed:", a)
        return false, a
    end
    return true, a, b
end

return log
