--- Nothing on top of the page: no "Opening file" window, loading bar, rerendering icons or messages, and
--- no flash when a book opens or closes. A wait over two seconds gets one line in the foot.
local page = require("kandle/page_foot")
local log = require("kandle/log")

local function preparing(self, percent)
    local time = require("ui/time")
    local now = time.now()
    -- 0 starts a new piece of work: count again, in case the last one never said it was done.
    if not self.kandle_wait_from or percent == 0 then
        self.kandle_wait_from, self.kandle_waiting = now, nil
    elseif not self.kandle_waiting and now - self.kandle_wait_from >= time.s(page.PREPARING_AFTER) then
        self.kandle_waiting = true
        page.paintWaiting(require("kandle/gettext")("Preparing the book"))
    end
end

return function(tools)
    -- "seamless" makes the Opening window invisible and shows the book with a "ui" refresh, no flash.
    tools.wrap("apps/reader/readerui", "showReaderCoroutine", function(original)
        return function(self, file, provider)
            return original(self, file, provider, true)
        end
    end)

    tools.wrap("apps/reader/readerui", "onClose", function(original)
        return function(self, full_refresh, ...)
            if full_refresh == false then return original(self, full_refresh, ...) end
            local result = original(self, false, ...)
            require("ui/uimanager"):setDirty(nil, "partial")
            return result
        end
    end)

    -- Called with a fraction while crengine works, and with nothing when it is done.
    local broken = false -- once ours fails, KOReader's bar is back for the rest of the session
    tools.wrap("apps/reader/modules/readerrolling", "showEngineProgress", function(original)
        return function(self, percent)
            if broken then return original(self, percent) end
            if not percent then
                self.kandle_wait_from, self.kandle_waiting = nil, nil
                return original(self, percent)
            end
            broken = not log.try("preparing", preparing, self, percent)
        end
    end)
    -- Saving the cache happens while the book closes: nothing to say.
    tools.wrap("apps/reader/modules/readerrolling", "handleEngineCallback", function(original)
        return function(self, ev, ...)
            if type(ev) == "string" and ev:match("^OnSaveCacheFile") then return self:showEngineProgress() end
            return original(self, ev, ...)
        end
    end)

    -- "Styles have changed, reload?" Reload without asking, and without a window or flash.
    tools.wrap("apps/reader/modules/readerrolling", "showSuggestReloadConfirmBox", function(original)
        return function(self, ...)
            local ok = log.try("reload", function()
                require("ui/uimanager"):scheduleIn(0.5, function()
                    if self.ui.document then self.ui:reloadDocument(nil, true) end
                end)
            end)
            if not ok then return original(self, ...) end
        end
    end)

    -- The partial rerendering icons in the top left corner.
    tools.wrap("apps/reader/modules/readerflipping", "getRollingRenderingStateIconWidget", function()
        return function() end
    end)
    -- Never painted, the icon has no rectangle, and a refresh of "nothing" is one of the whole screen.
    tools.wrap("apps/reader/modules/readerflipping", "getRefreshRegion", function(original)
        return function(self)
            local ok, region = pcall(original, self)
            if ok and region then return region end
            return require("ui/geometry"):new{ x = 0, y = 0, w = 1, h = 1 }
        end
    end)

    -- Amazon's spinner, on a Kindle.
    tools.wrap("apps/reader/modules/readeractivityindicator", "onStartActivityIndicator", function()
        return function() return true end
    end)
end
