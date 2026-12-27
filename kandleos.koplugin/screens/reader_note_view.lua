--- The note of a highlight, to read (designs AiNote, AiNoteLong), route "reader_note_view": a sheet away
--- from the highlight with the marked words in one line, the note, and Edit, Remove and Close. A long note
--- turns pages.
--- params: reader, boxes (the highlight on the screen), quote, text, edit(), remove(), closed()
local UIManager = require("ui/uimanager")
local Geom = require("ui/geometry")
local Sheet = require("kandle/ui/sheet")
local TextSheet = require("kandle/ui/text_sheet")
local Text = require("kandle/ui/text")
local pager = require("kandle/ui/pager")
local router = require("kandle/router")
local log = require("kandle/log")
local units = require("kandle/units")
local _ = require("kandle/gettext")

local CW, LINE, INDENT = TextSheet.CW, TextSheet.LINE, TextSheet.INDENT
local BODY_Y = 116 -- units from the sheet's first to the note: the heading, the marked words

local NoteView = TextSheet:extend{ page = 1 }

local function paged_height(lines) return BODY_Y + lines * LINE + 56 + TextSheet.KEYS end

--- The note's lines, page by page. An answer saved as a note keeps its marks for bold: not shown.
function NoteView:paginate()
    local all = {}
    for n, text in ipairs(self.paragraphs((self.params.text:gsub("%*%*", "")))) do
        all[n] = { text = text, indent = n == 1 and 0 or INDENT }
    end
    return self:pages_of(all, self.per_page)
end

function NoteView:init()
    local params = self.params
    self.reader = params.reader
    self:place(params.reader, params.boxes)
    self.per_page = self:lines_that_fit(paged_height)
    self.pages = self:paginate()
    local need = #self.pages > 1 and paged_height(self.per_page)
        or BODY_Y + #(self.pages[1] or {}) * LINE + TextSheet.KEYS
    self.edge = self:ground(need)
    Sheet.init(self)
end

function NoteView:turn(n)
    self.page = n
    if self:compose() then UIManager:setDirty(self, "ui", self.body_area) end
end

function NoteView:edit()
    self:close()
    self.params.edit()
end

--- Asked first; "Cancel" leaves the note open.
function NoteView:remove()
    self.asking = router.open("reader_bookmark_remove", {
        question = _("Remove this note and its highlight?"),
        -- Over a sheet at the bottom the question takes its whole place: nothing of it shows half.
        edge = self.dock == "bottom" and self.edge or nil,
        lines = self.text_lines,
        remove = function()
            self:close()
            self.params.remove()
        end,
    })
end

function NoteView:build(canvas)
    local x = (canvas.w - CW) / 2
    local top = self:first_y()
    canvas:add(x, top + 16, Text:new{ text = _("Note"), family = "serif", italic = true, weight = 500,
        size = 30, lh = 48 })
    canvas:add(x, top + 76, Text:new{ text = "\226\128\156" .. (self.params.quote or "") .. "\226\128\157",
        family = "serif", italic = true, size = 19, lh = LINE, width = CW })
    self:draw_lines(canvas, x, top + BODY_Y, self.pages[self.page] or {})
    if #self.pages > 1 then
        local foot = top + BODY_Y + self.per_page * LINE + 8
        local w = #self.pages > 9 and 230 or 200
        canvas:add(x + CW - w, foot, pager{ page = self.page, pages = #self.pages, w = w,
            on_page = function(n) self:guarded("note page", function() self:turn(n) end) end })
        self.body_area = Geom:new{ x = 0, y = units.u(top + BODY_Y), w = self.screen_dimen.w,
                                   h = units.u(self.per_page * LINE + 8 + 48) }
    end
    self:draw_keys(canvas, x, self:keys_y(canvas), {
        { id = "note_edit", label = _("Edit"), run = NoteView.edit },
        { id = "note_remove", label = _("Remove"), run = NoteView.remove },
        { id = "note_close", label = _("Close"), run = NoteView.close },
    })
end

function NoteView:onCloseWidget()
    Sheet.onCloseWidget(self)
    if self.params.closed then log.try("note view closed", self.params.closed) end
end

--- Asleep or turned, the question goes with the note.
function NoteView:dismiss()
    if self.asking then self.asking:close() end
    self:close()
end

function NoteView:onSuspend() self:dismiss() end
function NoteView:onSetDimensions() self:dismiss() end
NoteView.onScreenResize = NoteView.onSetDimensions

router.register("reader_note_view", function(params) return NoteView:new{ params = params } end)
