--- A highlight is underlined in ink, as drawn, not in KOReader's grey. A tap where highlights overlap
--- takes the first of them that has a note, or the first, instead of KOReader's list to choose from. A word held is a selection like
--- any other: our pill, not the dictionary. What the first drag takes: kandle/selection_drag.
local log = require("kandle/log")

--- The line under one box of a highlight. The page is drawn black on white and turned over as a whole
--- afterwards (Night, KOReader's night mode), so the line is always painted black.
local function underline(bb, rect)
    local black = require("ffi/blitbuffer").COLOR_BLACK
    local thick = require("kandle/units").u(2)
    -- Inside the line's own box: a sheet that ends between two lines then cuts no underline.
    bb:paintRect(rect.x, rect.y + rect.h - thick, rect.w, thick, black)
end

return function(tools)
    tools.wrap("apps/reader/modules/readerview", "drawHighlightRect", function(original)
        return function(self, bb, x, y, rect, drawer, color, ...)
            -- With no drawer KOReader paints no line of its own, only its note mark.
            if drawer == "underscore" and log.try("underline", underline, bb, rect) then drawer = nil end
            original(self, bb, x, y, rect, drawer, color, ...)
        end
    end)

    tools.wrap("apps/reader/modules/readerhighlight", "onHold", function(original)
        return function(self, ...)
            local result = original(self, ...)
            require("kandle/selection_drag").held(self)
            return result
        end
    end)

    tools.wrap("apps/reader/modules/readerhighlight", "onHoldPan", function(original)
        return function(self, arg, ges, ...)
            local more, called = { ... }, false
            local function over(pos)
                called = true
                local changed = setmetatable({ pos = pos }, { __index = ges })
                return original(self, arg, changed, unpack(more))
            end
            local ok, result = log.try("drag", require("kandle/selection_drag").moved, self, ges.pos, over)
            if not ok and not called then return over(ges.pos) end
            return not ok or result
        end
    end)

    tools.wrap("apps/reader/modules/readerhighlight", "clear", function(original)
        return function(self, ...)
            require("kandle/selection_drag").stop(self)
            return original(self, ...)
        end
    end)

    tools.wrap("apps/reader/modules/readerhighlight", "onHoldRelease", function(original)
        return function(self, ...)
            require("kandle/selection_drag").stop(self)
            if require("kandle/hooks").has("highlight_menu") and not self.select_mode then
                -- KOReader would look a word up, or say of a scan that it cannot read it.
                self.is_word_selection = false
                -- A gesture may have chosen translation, Wikipedia and the like for a long press.
                if G_reader_settings:readSetting("default_highlight_action", "ask") ~= "ask" then
                    G_reader_settings:delSetting("default_highlight_action")
                end
            end
            return original(self, ...)
        end
    end)

    -- No second meaning, and no icon, for a finger that stays.
    tools.wrap("apps/reader/modules/readerhighlight", "_resetHoldTimer", function(original)
        return function(self, clear, ...)
            return original(self, clear or require("kandle/hooks").has("highlight_menu"), ...)
        end
    end)

    tools.wrap("apps/reader/modules/readerhighlight", "showChooseHighlightDialog", function(original)
        return function(self, highlights, ...)
            if require("kandle/hooks").has("highlight_tap") and #highlights > 1 then
                local index = highlights[1]
                for _i, each in ipairs(highlights) do
                    local anno = self.ui.annotation.annotations[each]
                    if anno and anno.note then
                        index = each
                        break
                    end
                end
                self:showHighlightNoteOrDialog(index)
                return true
            end
            return original(self, highlights, ...)
        end
    end)
end
