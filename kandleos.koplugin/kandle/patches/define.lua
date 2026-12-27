--- No "Searching dictionary" box and no offer of a fuzzy search: the Define sheet says what was found.
return function(tools)
    local dictionary = "apps/reader/modules/readerdictionary"
    tools.wrap(dictionary, "showLookupInfo", function(original)
        return function(self, ...)
            if self.is_wiki or not require("kandle/hooks").has("define") then return original(self, ...) end
        end
    end)
    tools.wrap(dictionary, "showNoResultsDialog", function(original)
        return function(self, ...)
            if self.is_wiki or not require("kandle/hooks").has("define") then return original(self, ...) end
            return false
        end
    end)
end
