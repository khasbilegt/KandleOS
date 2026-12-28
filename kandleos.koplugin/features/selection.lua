--- The pill over selected text or a held word (Explain, Translate, Ask, Highlight, Note; with the AI off only
--- the last two) and over a tapped highlight (Add note, Remove highlight): compact and centred, in a little
--- white of its own, clear of the words it is about. Over a selection its two ends have handles to drag
--- (kandle/ui/select_handles.lua); the pill is away meanwhile. A highlight that has a note opens the note instead
--- (screens/reader_note_view.lua).
local UIManager = require("ui/uimanager")
local Event = require("ui/event")
local InputContainer = require("ui/widget/container/inputcontainer")
local GestureRange = require("ui/gesturerange")
local Geom = require("ui/geometry")
local Device = require("device")
local Canvas = require("kandle/ui/canvas")
local Box = require("kandle/ui/box")
local Tap = require("kandle/ui/tap")
local Text = require("kandle/ui/text")
local Icon = require("kandle/ui/icon")
local SelectHandles = require("kandle/ui/select_handles")
local page_lines = require("kandle/ui/page_lines")
local hooks = require("kandle/hooks")
local passage = require("kandle/passage")
local selection_drag = require("kandle/selection_drag")
local selection_ends = require("kandle/selection_ends")
local textutil = require("kandle/textutil")
local router = require("kandle/router")
local log = require("kandle/log")
local theme = require("kandle/theme")
local units = require("kandle/units")
local _ = require("kandle/gettext")

local MAX_W = 504 -- units: the widest a pill may be
local AROUND = 8 -- white beside a pill
-- The looks, the first that fits is taken; each with its ground is 64 high, two lines of type.
-- row: the icon beside the label; else above it, for words too long for any row.
local LOOKS = {
    { row = true, h = 48, pad = 18, gap = 8, icon = 22, size = 17, around = 8 },           -- as drawn in Highlighted
    { row = true, h = 48, pad = 5, gap = 6, icon = 20, size = 17, around = 8, fill = true }, -- SelectDone: as wide as the text
    { h = 60, pad = 14, icon = 22, size = 15, around = 2 },
}

local function safe(fn)
    return function(...) log.try("selection", fn, ...) end
end

--- A label's own width in units.
local function label_width(label, size)
    local probe = Text:new{ text = label, size = size, weight = 600 }
    local w = probe.natural / units.scale()
    probe:free()
    return math.ceil(w)
end

local function icon_size(look, action)
    -- The cross is drawn a little smaller beside its words.
    return look.row and action.icon == "close" and 20 or look.icon
end

--- The cells' widths in units, and their sum.
local function widths(look, actions)
    local out, sum = {}, 0
    for i, action in ipairs(actions) do
        local label, icon = label_width(action.label, look.size), icon_size(look, action)
        out[i] = 2 * look.pad + (look.row and icon + look.gap + label or math.max(icon, label))
        sum = sum + out[i]
    end
    return out, sum
end

--- One bordered bar, each cell as wide as what is in it. Returns the widget, its width and height, and
--- the look it took. Words too long for every look are cut short.
local function pill(actions, on_tap)
    local look, cells, sum
    for _i, each in ipairs(LOOKS) do
        look = each
        cells, sum = widths(look, actions)
        if sum <= MAX_W - 3 then break end
    end
    if look.fill then
        for i = 1, #cells do cells[i] = cells[i] + (MAX_W - 3 - sum) / #cells end
        sum = MAX_W - 3
    elseif sum > MAX_W - 3 then
        -- The narrow cells keep their width; the others share what is left.
        local room, open = MAX_W - 3, #cells
        local order = {}
        for i = 1, #cells do order[i] = i end
        table.sort(order, function(a, b) return cells[a] < cells[b] end)
        for _i, i in ipairs(order) do
            cells[i] = math.min(cells[i], room / open)
            room, open = room - cells[i], open - 1
        end
        sum = MAX_W - 3 - room
    end
    local w, h = sum + 3, look.h
    local bar = Canvas:new{ w = w, h = h }
    bar:add(0, 0, Box:new{ w = w, h = h, radius = theme.size.radius, border = theme.size.border,
                           border_color = theme.color("ink"), fill = theme.color("paper") })
    local x, inner = 1.5, h - 3
    for i, action in ipairs(actions) do
        local cw, icon = cells[i], icon_size(look, action)
        local tap = Tap:new{ id = action.id, label = action.label, w = cw, h = inner, on_tap = on_tap(action) }
        local natural = label_width(action.label, look.size)
        if look.row then
            local lw = math.min(natural, cw - icon - look.gap - 8)
            local left = (cw - icon - look.gap - lw) / 2
            tap:add(left, (inner - icon) / 2, Icon:new{ name = action.icon, size = icon })
            tap:add(left + icon + look.gap, (inner - 22) / 2,
                    Text:new{ text = action.label, size = look.size, weight = 600, lh = 22, width = lw })
        else
            local top = (inner - icon - 4 - 18) / 2
            tap:add((cw - icon) / 2, top, Icon:new{ name = action.icon, size = icon })
            tap:add(4, top + icon + 4, Text:new{ text = action.label, size = look.size, weight = 600, lh = 18,
                                                 width = cw - 8, align = "center" })
        end
        bar:add(x, 1.5, tap)
        if i > 1 then bar:add(x, 1.5, Box:new{ w = 1, h = inner, fill = theme.color("ink") }) end
        x = x + cw
    end
    return bar, w, h, look
end

--- params: reader, boxes (the words on the screen), actions, closed(), ends (kandle/selection_ends; without
--- them the bar has no handles), move(where, share) to go "next" or "back" in the book with the words still
--- selected, nil where that cannot be, and mark() to draw them selected again.
local Bar = InputContainer:extend{ modal = true, is_sheet = true }

-- However a finger leaves the screen: a drag that is not told would never end.
local LIFTS = { "pan_release", "hold_release", "swipe", "multiswipe", "two_finger_tap", "two_finger_swipe",
                "two_finger_pan_release", "two_finger_hold_release", "two_finger_hold_pan_release", "pinch",
                "spread", "rotate" }

function Bar:init()
    local screen = Device.screen
    units.init(screen:getWidth(), screen:getHeight())
    self.screen_dimen = Geom:new{ x = 0, y = 0, w = screen:getWidth(), h = screen:getHeight() }
    self.ges_events = {
        KandleBarTap = { GestureRange:new{ ges = "tap", range = self.screen_dimen } },
        KandleBarSwipe = { GestureRange:new{ ges = "swipe", range = self.screen_dimen } },
        KandleBarHold = { GestureRange:new{ ges = "hold", range = self.screen_dimen } },
    }
    self.lines = page_lines.get(self.params.reader)
    if self.params.ends then self:initHandles() end
    self:compose()
end

function Bar:initHandles()
    local function on(event, ges)
        self.ges_events[event] = { GestureRange:new{ ges = ges, range = self.screen_dimen } }
    end
    on("KandleBarTouch", "touch")
    on("KandleBarPan", "pan")
    on("KandleBarHoldPan", "hold_pan")
    self.ges_events.KandleBarSwipe = nil
    for _i, ges in ipairs(LIFTS) do on("KandleBarLift_" .. ges, ges) end
    self.handles = SelectHandles:new{
        ends = self.params.ends, lines = self.lines, white = self.params.reader.paging ~= nil,
        -- The words under the bar change: from the page up.
        refresh = function(region)
            if region then UIManager:setDirty(self.params.reader.dialog, "ui", region) end
        end,
        corner = self.params.move and selection_drag.corner,
        move = function(where) return self:move(where) end,
        started = function() self:refreshAll() end,
        stopped = function()
            self:compose()
            self:refreshAll()
        end,
    }
end

--- Another part of the book under the bar: what was measured on the screen is measured again. False at either
--- end of the book.
function Bar:move(where, share)
    if not self.params.move(where, share) then return false end
    self.lines = page_lines.get(self.params.reader)
    self.handles.lines = self.lines
    self.params.mark()
    self:compose()
    return true
end

--- All that the bar and its handles are drawn on, in one: the screen is refreshed once, not three times.
function Bar:extent(regions)
    local all = self.ground
    for _i, region in ipairs(regions or {}) do all = all:combine(region) end
    return all
end

--- The bar and its handles, as they are now.
function Bar:refreshAll()
    UIManager:setDirty(self.params.reader.dialog, "ui", self:extent(self.handles:regions()))
end

--- The ground, w by room units: above the words if there is room, else below, ending between two lines
--- of the page.
function Bar:place(boxes, w, room_units)
    local h, room = self.screen_dimen.h, units.u(room_units)
    local top, bottom
    for _i, box in ipairs(boxes) do
        top = math.min(top or box.y, box.y)
        bottom = math.max(bottom or box.y + box.h, box.y + box.h)
    end
    top, bottom = top or h / 2, bottom or h / 2
    local lines = self.lines
    local y0, y1
    if top >= room then
        y0, y1 = math.max(0, page_lines.clear_of(lines, top - room, -1)), top
    elseif h - bottom >= room then
        y0, y1 = bottom, math.min(h, page_lines.clear_of(lines, bottom + room, 1))
    else
        -- The words nearly fill the screen: the edge with more room, as little over them as can be.
        y0 = top > h - bottom and 0 or h - room
        y1 = y0 + room
    end
    -- The words may have gone off the screen, where a swipe has moved the book.
    if y0 < 0 or y1 > h then
        y0 = math.max(0, math.min(y0, h - room))
        y1 = y0 + room
    end
    local width = units.u(w)
    self.ground = Geom:new{ x = math.floor((self.screen_dimen.w - width) / 2), y = math.floor(y0),
                            w = width, h = math.ceil(y1 - y0) }
    self.dimen = self.ground
end

function Bar:compose()
    local scale = units.scale()
    local canvas = Canvas:new{ w = self.screen_dimen.w / scale, h = self.screen_dimen.h / scale }
    local bar, w, h, look = pill(self.params.actions, function(action)
        return safe(function() action.run(self) end)
    end)
    self:place(self.params.boxes, w + 2 * AROUND, h + 2 * look.around)
    local x, y = (canvas.w - w) / 2, (self.ground.y + self.ground.h / 2) / scale - h / 2
    canvas:add(x, y, bar)
    -- What a finger can press; the white round it belongs to the handles.
    self.keys = Geom:new{ x = units.u(x), y = units.u(y), w = units.u(w), h = units.u(h) }
    self[1] = canvas
end

function Bar:paintTo(bb)
    if self.handles and self.handles.dragging then
        log.try("paint handles", self.handles.paintTo, self.handles, bb)
        return
    end
    local d = self.ground
    bb:paintRect(d.x, d.y, d.w, d.h, theme.color("paper"))
    local ok, err = log.try("paint bar", self[1].paintTo, self[1], bb, 0, 0)
    if not ok then
        log.err("selection bar:", err)
        UIManager:nextTick(function() self:close() end)
    end
    if self.handles then log.try("paint handles", self.handles.paintTo, self.handles, bb) end
end

function Bar:onShow()
    UIManager:setDirty(self, "ui", self:extent(self.handles and self.handles:regions()))
end

--- keep: what follows still needs the selection.
function Bar:close(keep)
    self.keep = keep
    router.forget(self)
    if UIManager:isWidgetShown(self) then UIManager:close(self) end
end

function Bar:onKandleBarTap(_, ges)
    local on_handle = self.handles and (self.handles:release() or self.handles:hit(ges.pos, self.keys))
    if not on_handle and not self.ground:contains(ges.pos) then self:close() end
    return true
end
function Bar:onKandleBarSwipe() return true end

function Bar:onKandleBarTouch(_, ges)
    self.handles:touch(ges.pos, self.keys)
    return true
end
function Bar:onKandleBarHold(_, ges)
    if self.handles and not self.handles.held then self.handles:touch(ges.pos, self.keys) end
    return true
end
function Bar:onKandleBarPan(_, ges)
    self.handles:drag(ges.pos)
    return true
end
Bar.onKandleBarHoldPan = Bar.onKandleBarPan
for _i, ges in ipairs(LIFTS) do
    -- A swipe's own place is where it began.
    Bar["onKandleBarLift_" .. ges] = function(self, _, event)
        local held = self.handles:release(ges:find("^two") and self.handles.finger or event.end_pos or event.pos)
        -- To see the other end of a selection that is longer than the screen.
        if ges == "swipe" and not held and self.params.move then
            local on = event.direction == "north" or event.direction == "west"
            local back = event.direction == "south" or event.direction == "east"
            if on or back then log.try("swipe", self.move, self, on and "next" or "back", 2 / 3) end
        end
        return true
    end
end

function Bar:onSetDimensions() self:close() end

--- Before the sleep the page was read for the lockscreen: that took away what was drawn as selected.
function Bar:onResume()
    if not self.params.mark then return end
    self.params.mark()
    UIManager:setDirty(self.params.reader.dialog, "ui")
end

function Bar:onCloseWidget()
    router.forget(self)
    if self.handles then self.handles:free() end
    UIManager:setDirty(nil, "ui", self:extent(self.handles and self.handles.painted))
    if not self.keep and self.params.closed then log.try("bar closed", self.params.closed) end
end

router.register("selection_bar", function(params) return Bar:new{ params = params } end)

local function screen_boxes(highlighter, page, boxes)
    if not highlighter.ui.paging then return boxes end
    local out = {}
    for _i, box in ipairs(boxes) do
        out[#out + 1] = highlighter.view:pageToScreenTransform(page, box)
    end
    return out
end

local function note_dirty(highlighter)
    if highlighter.view.highlight.note_mark then UIManager:setDirty(highlighter.dialog, "ui") end
end

--- As BookmarkBrowser:editBookmarkNote saves one.
local function set_note(highlighter, anno, text)
    local value = text ~= "" and text or nil
    if value == anno.note then return end
    local had = anno.note ~= nil
    anno.note = value
    highlighter:writePdfAnnotation("content", anno, value or "")
    local change = { anno }
    if had ~= (value ~= nil) then
        change.nb_highlights_added = value and -1 or 1
        change.nb_notes_added = value and 1 or -1
    end
    highlighter.ui:handleEvent(Event:new("AnnotationsModified", change))
    note_dirty(highlighter)
end

--- A new underlined highlight of exactly what is selected. Returns the annotation.
local function save_selection(highlighter, selected)
    highlighter.selected_text = selected
    selected.drawer = "underscore"
    local index = highlighter:saveHighlight()
    highlighter:clear()
    if not highlighter.ui.paging then highlighter.ui.document:clearSelection() end
    UIManager:setDirty(highlighter.dialog, "ui")
    return index and highlighter.ui.annotation.annotations[index]
end

--- The highlight that already covers exactly what is selected.
local function saved_already(highlighter, selected)
    local ui = highlighter.ui
    local function same(anno)
        if not ui.paging then
            return ui.document:compareXPointers(anno.pos0, selected.pos0) == 0
                and ui.document:compareXPointers(anno.pos1, selected.pos1) == 0
        end
        local old, new = anno.pboxes or {}, selected.pboxes or {}
        if anno.pos0.page ~= selected.pos0.page or anno.pos1.page ~= selected.pos1.page or #old ~= #new then return false end
        for i, box in ipairs(old) do
            for _i, side in ipairs{ "x", "y", "w", "h" } do
                if math.abs(box[side] - new[i][side]) > 0.5 then return false end
            end
        end
        return #old > 0
    end
    for _i, anno in ipairs(ui.annotation.annotations) do
        if anno.drawer and anno.pos0 and anno.pos1 and same(anno) then return anno end
    end
end

--- Switched off in Settings, or broken: the bar is without it.
local function ai_on()
    local ok, on = log.try("ai enabled", function() return require("kandle/ai/store").enabled() end)
    return ok and on
end

--- What the AI's sheets need of a selection; see screens/reader_ai.lua.
local function session(highlighter, selected, boxes, text, bar, save, clear, mark)
    local props = highlighter.ui.doc_props or {}
    local before, after = passage.around(highlighter.ui, selected)
    local word = text:gsub("^%p+", ""):gsub("%p+$", "")
    -- Not every kind of document can be searched: without it the book is not offered to the AI.
    local document, search = highlighter.ui.document, nil
    if document.findAllText and document.findAllText ~= require("document/document").findAllText then
        search = function(query) return require("kandle/book_search").read(highlighter.ui, query) end
    end
    return {
        reader = highlighter.ui, boxes = boxes, text = text, before = before, after = after,
        -- One word is its own heading. A long run without spaces is not one.
        word = word ~= "" and not word:find("%s") and textutil.length(word) <= 30 and word or nil,
        -- Not the file's name when the book has no title.
        title = props.title or "", author = props.authors or "",
        save = save, closed = clear, bar = bar, mark = mark, search = search,
    }
end

hooks.set("highlight_menu", function(highlighter, index)
    local selected = highlighter.selected_text
    if index or not selected or not selected.pos0 or not selected.pos1 then return end
    local boxes = selected.sboxes or selected.pboxes
    if not boxes then return end
    local page = highlighter.hold_pos and highlighter.hold_pos.page
    local hold_pos = highlighter.hold_pos
    local function clear() highlighter:clear() end
    local util = require("util")
    -- A scan gives no words: there is nothing to ask about.
    local text = util.cleanupSelectedText(selected.text or "")
    local params

    --- Measuring where the page's lines are takes crengine's drawn selection away: put it back.
    local function mark()
        if highlighter.ui.paging then return end
        log.try("mark selection", function()
            highlighter.ui.document:getTextFromXPointers(selected.pos0, selected.pos1, true)
        end)
    end

    local function bar_again()
        local shown = router.open("selection_bar", params) ~= nil
        if shown then mark() end
        return shown
    end

    --- Words that are highlighted already keep their one highlight, and its note: the new one goes under it.
    local function save(note)
        local there = saved_already(highlighter, selected)
        if there then
            clear()
            local old = there.note or ""
            if old:find(note, 1, true) then return end
            return set_note(highlighter, there, old == "" and note or old .. "\n\n" .. note)
        end
        highlighter.hold_pos = hold_pos
        local anno = save_selection(highlighter, selected)
        if anno then set_note(highlighter, anno, note) end
    end

    local actions = {
        { id = "select_highlight", icon = "highlight", label = _("Highlight"), run = function(bar)
            if saved_already(highlighter, selected) then return bar:close() end
            bar:close(true)
            save_selection(highlighter, selected)
        end },
        { id = "select_note", icon = "note", label = _("Note"), run = function(bar)
            bar:close(true)
            local there = saved_already(highlighter, selected)
            local opened = router.open("reader_note", { quote = selected.text, text = there and there.note, closed = clear,
                save = function(text)
                    if there then return set_note(highlighter, there, text) end
                    if text ~= "" then save(text) end
                end })
            if not opened then clear() end
        end },
    }
    if text:find("%S") and ai_on() then
        local function open(bar, name, extra)
            bar:close(true)
            extra.session = session(highlighter, selected, params.boxes, text, bar_again, save, clear, mark)
            if not router.open(name, extra) then clear() end
        end
        table.insert(actions, 1, { id = "select_explain", icon = "explain", label = _("Explain"), run = function(bar)
            open(bar, "reader_ai", { kind = "explain" })
        end })
        table.insert(actions, 2, { id = "select_translate", icon = "translate", label = _("Translate"), run = function(bar)
            open(bar, "reader_ai", { kind = "translate" })
        end })
        table.insert(actions, 3, { id = "select_ask", icon = "ask", label = _("Ask"), run = function(bar)
            open(bar, "reader_ask", {})
        end })
    end
    params = { reader = highlighter.ui, boxes = screen_boxes(highlighter, page, boxes), actions = actions,
               closed = clear }
    local ok, ends = log.try("selection ends", selection_ends.new, highlighter, selected, page, function(new)
        selected, text = new, util.cleanupSelectedText(new.text)
        highlighter.selected_text = new
        params.boxes = screen_boxes(highlighter, page, new.sboxes)
    end)
    params.ends = ok and ends or nil
    params.mark = mark
    if params.ends and selection_drag.can_move(highlighter) then
        params.move = function(where, share)
            local moved = selection_drag.move(highlighter, where, share)
            selected.sboxes = highlighter.ui.document:getScreenBoxesFromPositions(selected.pos0, selected.pos1, true)
            params.boxes = selected.sboxes
            return moved
        end
    end
    return bar_again()
end)

hooks.set("highlight_tap", function(highlighter, index)
    local anno = highlighter.ui.annotation.annotations[index]
    if not anno then return end
    local boxes = highlighter:getHighlightVisibleBoxes(index)
    if not boxes then return end
    local page = highlighter.ui.paging and highlighter.ui.paging.current_page
    boxes = screen_boxes(highlighter, page, boxes)

    local function edit()
        router.open("reader_note", { quote = anno.text, text = anno.note,
            save = function(text) set_note(highlighter, anno, text) end })
    end
    local function remove()
        for i, other in ipairs(highlighter.ui.annotation.annotations) do
            if other == anno then
                highlighter:deleteHighlight(i)
                break
            end
        end
    end

    if anno.note and router.open("reader_note_view", {
        reader = highlighter.ui, boxes = boxes, quote = anno.text, text = anno.note, edit = edit, remove = remove,
    }) then
        return true
    end

    -- No note, or its sheet could not be built: the bar, so that the highlight stays in reach.
    local shown = router.open("selection_bar", { reader = highlighter.ui, boxes = boxes, actions = {
        { id = "highlight_note", icon = "note", label = anno.note and _("Note") or _("Add note"),
          run = function(bar)
              bar:close()
              edit()
          end },
        { id = "highlight_remove", icon = "close", label = _("Remove highlight"),
          run = function(bar)
              bar:close()
              if not anno.note then return remove() end
              router.open("reader_bookmark_remove",
                  { question = _("Remove this note and its highlight?"), remove = remove,
                    lines = page_lines.get(highlighter.ui) })
          end },
    } })
    return shown ~= nil
end)
