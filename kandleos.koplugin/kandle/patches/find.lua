--- KOReader's search window, result list and bookmark list give way to ours. Should ours not open,
--- theirs do.
return function(tools)
    local function ours(name, params)
        local log = require("kandle/log")
        local ok, widget = log.try("open " .. name, function() return require("kandle/router").open(name, params) end)
        return ok and widget ~= nil
    end
    local search = "apps/reader/modules/readersearch"
    tools.wrap(search, "onShowFulltextSearchInput", function(original)
        return function(self, search_string, ...)
            if ours("reader_search", { query = search_string }) then return end
            return original(self, search_string, ...)
        end
    end)
    tools.wrap(search, "onShowFindAllResults", function(original)
        return function(self, not_cached, ...)
            -- not_cached: KOReader has results of its own to show, from a search we did not start.
            if not not_cached and ours("reader_search") then return end
            return original(self, not_cached, ...)
        end
    end)
    tools.wrap("apps/reader/modules/readerbookmark", "onShowBookmark", function(original)
        return function(self, ...)
            if ours("reader_bookmarks") then return true end
            return original(self, ...)
        end
    end)
end
