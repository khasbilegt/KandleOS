--- The first drag over the words of an EPUB: the marks that touch the words are taken with them, and a
--- finger that stays in the corner of the page goes on to the next one. KOReader's own way did that at
--- once, so that the last words of a page could not be taken without moving it.
local Geom = require("ui/geometry")
local UIManager = require("ui/uimanager")
local log = require("kandle/log")
local page_lines = require("kandle/ui/page_lines")
local word_marks = require("kandle/word_marks")

local drag = {}

local CORNER = 1 / 8 -- of the screen, as in KOReader
local STAY = 0.6     -- seconds in the corner before the page moves
local STEP = 1 / 3   -- of the screen: what was read last stays in sight

--- Whether the page can be moved while text stays selected: one page of an EPUB at a time.
function drag.can_move(highlighter)
    local ui = highlighter.ui
    return ui.rolling ~= nil and ui.document:getVisiblePageCount() == 1
end

--- "next" or "back" when pos is in the corner that leads there.
function drag.corner(pos)
    local Screen = require("device").screen
    local w, h = Screen:getWidth(), Screen:getHeight()
    if pos.x > w * (1 - CORNER) and pos.y > h * (1 - CORNER) then return "next" end
    if pos.x < w * CORNER and pos.y < h * CORNER then return "back" end
end

--- Moves the page under a selection by a part of the screen. The book is a scroll meanwhile;
--- ReaderHighlight:clear puts the page back. False, and nothing changes, at either end of the book.
function drag.move(highlighter, where, share)
    if not drag.can_move(highlighter) then return false end
    local ui, view = highlighter.ui, highlighter.view
    local document = ui.document
    local from = document:getCurrentPos()
    -- The last page may begin below where a scroll can go: on would be back. As ReaderRolling:_gotoPos counts.
    local most = document.info.doc_height - ui.dimen.h + view.footer:getHeight()
    if where == "next" and from >= most or where == "back" and from <= 0 then return false end
    local start = highlighter.selected_text_start_xpointer
    local function height() return start and document:getScreenPositionFromXPointer(start) end
    local before = height()
    if view.view_mode ~= "scroll" then
        local Event = require("ui/event")
        local page = document:getXPointer()
        highlighter.restore_page_mode_func = function()
            ui:handleEvent(Event:new("SetViewMode", "page"))
            ui.rolling:onGotoXPointer(page, start)
        end
        ui:handleEvent(Event:new("SetViewMode", "scroll"))
    end
    from = document:getCurrentPos()
    local by = math.floor(view.dimen.h * (share or STEP))
    ui.rolling:_gotoPos(from + (where == "next" and by or -by))
    -- KOReader selects from the point where the finger came down: that has moved with the text.
    if before and highlighter.hold_pos then highlighter.hold_pos.y = highlighter.hold_pos.y - before + height() end
    UIManager:setDirty(highlighter.dialog, "ui")
    return document:getCurrentPos() ~= from
end

--- KOReader's table for the text between two places, drawn as selected.
function drag.select(document, pos0, pos1)
    local text = document:getTextFromXPointers(pos0, pos1, true)
    return text and { text = text, pos0 = pos0, pos1 = pos1,
                      sboxes = document:getScreenBoxesFromPositions(pos0, pos1, true) }
end

--- Takes the marks into what KOReader has selected.
local function complete(highlighter, one)
    local selected = highlighter.selected_text
    if not selected or type(selected.pos0) ~= "string" or type(selected.pos1) ~= "string" then return end
    local document = highlighter.ui.document
    local pos0, pos1 = word_marks.around(document, selected.pos0, selected.pos1, one)
    -- Also when there are no marks: looking for them took away what was drawn as selected.
    highlighter.selected_text = drag.select(document, pos0, pos1) or selected
end

function drag.stop(highlighter)
    if highlighter.kandle_stay then UIManager:unschedule(highlighter.kandle_stay) end
    highlighter.kandle_stay = nil
end

--- A word is held.
function drag.held(highlighter)
    drag.stop(highlighter)
    highlighter.kandle_moved, highlighter.kandle_out, highlighter.kandle_lines = nil, nil, nil
    local selected = highlighter.selected_text
    highlighter.kandle_plain = selected
    highlighter.kandle_word = selected and selected.text
    if not highlighter.ui.rolling or not selected then return end
    log.try("whole word", complete, highlighter, true)
    if highlighter.selected_text ~= selected then UIManager:setDirty(highlighter.dialog, "ui") end
end

--- The finger moves. over(pos): KOReader's own handler.
function drag.moved(highlighter, pos, over)
    if not highlighter.ui.rolling or not highlighter.hold_pos then return over(pos) end
    if drag.can_move(highlighter) then
        local corner = drag.corner(pos)
        if not corner then
            drag.stop(highlighter)
            -- A finger that came down in a corner has to leave it first.
            highlighter.kandle_out, highlighter.kandle_moved = true, nil
        elseif highlighter.kandle_moved then
            return true -- the text moved under a finger that stays: it means nothing by that
        elseif highlighter.kandle_out and not highlighter.kandle_stay then
            highlighter.kandle_stay = function()
                highlighter.kandle_stay = nil
                if not highlighter.ui.document or not highlighter.hold_pos or not highlighter.selected_text then return end
                local ok, moved = log.try("move the page", drag.move, highlighter, corner)
                highlighter.kandle_out = nil
                if ok and not moved then return end -- the end of the book: the finger still selects
                highlighter.kandle_moved, highlighter.kandle_lines = true, nil
                local selected = highlighter.selected_text
                highlighter.selected_text = drag.select(highlighter.ui.document, selected.pos0, selected.pos1) or selected
            end
            UIManager:scheduleIn(STAY, highlighter.kandle_stay)
        end
    end
    -- KOReader compares the words with those before, to refresh only when they change: its own words.
    local shown, plain = highlighter.selected_text, highlighter.kandle_plain
    highlighter.selected_text = plain
    local own = highlighter.allow_corner_scroll
    if drag.can_move(highlighter) then highlighter.allow_corner_scroll = false end
    -- Measured once: it takes away what is drawn as selected, and KOReader draws that again.
    highlighter.kandle_lines = highlighter.kandle_lines or page_lines.get(highlighter.ui)
    local _exact, y, x = page_lines.nearest(highlighter.kandle_lines, pos.x, pos.y)
    local result = over(Geom:new{ x = x, y = y, w = 0, h = 0 })
    highlighter.allow_corner_scroll = own
    local now = highlighter.selected_text
    highlighter.kandle_plain = now
    if now and plain and shown and now.text == plain.text and shown.pos0 then
        -- KOReader drew its own words as selected again.
        highlighter.selected_text = drag.select(highlighter.ui.document, shown.pos0, shown.pos1) or shown
    elseif now then
        log.try("marks", complete, highlighter, now.text == highlighter.kandle_word)
    end
    return result
end

return drag
