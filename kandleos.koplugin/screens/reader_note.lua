--- A note on a selection or on a highlight, and a question to the AI about a selection: a sheet above the
--- keyboard with the words, a field and Cancel. Save (or Ask) is the keyboard's key, or one beside Cancel
--- while the keyboard is away. Nothing is written or sent before it.
--- "reader_note" params: quote, text, save(text), closed()
--- "reader_ask" params: session, history, back() -> bool (Cancel); see screens/reader_ai.lua.
local UIManager = require("ui/uimanager")
local InputText = require("ui/widget/inputtext")
local Device = require("device")
local Geom = require("ui/geometry")
local Sheet = require("kandle/ui/sheet")
local overlay = require("kandle/ui/reader_overlay")
local Text = require("kandle/ui/text")
local TextField = require("kandle/ui/text_field")
local Tap = require("kandle/ui/tap")
local Box = require("kandle/ui/box")
local key = require("kandle/ui/key")
local fonts = require("kandle/fonts")
local router = require("kandle/router")
local log = require("kandle/log")
local theme = require("kandle/theme")
local units = require("kandle/units")
local _ = require("kandle/gettext")

local KEYBOARD = 320 -- units, no less than ours: a question's layout is chosen by it, and used should KOReader not tell the height yet
local CONTENT = 276 -- units from the heading's ground to the keyboard
local LOW_CONTENT = 169 -- the same for a question on a low screen: one line of the words, one of the field
local TALLEST = 0.8 -- of the screen's height: what a question's sheet and its keyboard may take

local function safe(fn)
    return function(...) log.try("note", fn, ...) end
end

--- TextField with three lines of room; Enter still saves. Black on white in every theme.
local NoteField = TextField:extend{ h = 112 }

function NoteField:init()
    TextField.init(self)
    local face = fonts.face("serif", 21)
    self.input:free()
    self.input = InputText:new{
        text = self.text, hint = "\226\128\137" .. self.hint, face = face, parent = self.window, focused = false,
        width = units.u(self.w - 28), height = math.ceil(face.size * 1.3) * 3, scroll = false,
        bordersize = 0, padding = 0, margin = 0,
        enter_callback = function()
            if self.on_enter then log.try("enter", self.on_enter, self:getText()) end
        end,
    }
    local slot = self.tap.canvas[#self.tap.canvas] -- the widget that stands for the input
    self.tap = Tap:new{ id = self.id, w = self.w, h = self.h, on_tap = function() self:showKeyboard() end }
    self.tap:add(0, 0, Box:new{ w = self.w, h = self.h, radius = theme.size.radius, border = theme.size.border,
                                border_color = self.ink, fill = self.paper })
    self.tap:add(14, (self.h - self.input:getSize().h / units.scale()) / 2, slot)
    self[1] = self.tap
end

--- The sheet is told when its keyboard comes and goes.
local function telling(field)
    function field:showKeyboard()
        TextField.showKeyboard(self)
        self.window:setTyping(true)
    end
    function field:hideKeyboard()
        TextField.hideKeyboard(self)
        self.window:setTyping(self:keyboardVisible())
    end
    return field
end
telling(NoteField)
local LowField = telling(TextField:extend{})

--- typing: the keyboard is up, or about to come up, and has the Save key.
local Note = Sheet:extend{ typing = true, content = CONTENT }

function Note:init()
    units.init(Device.screen:getWidth(), Device.screen:getHeight())
    local height = Device.screen:getHeight() / units.scale()
    if self.asking and KEYBOARD + CONTENT > TALLEST * height then self.low, self.content = true, LOW_CONTENT end
    local Field = self.low and LowField or NoteField
    self.field = Field:new{ window = self, id = "note_field", w = 504, text = self.params.text or "",
        hint = self.asking and _("Your question") or _("Your note"), on_enter = safe(function() self:save() end) }
    -- What the keyboard's black key says.
    if self.asking then self.field.input.kandle_action = _("Ask") end
    local keyboard = self.field:keyboardHeight() / units.scale()
    if keyboard <= 0 then keyboard = KEYBOARD end
    self.content_top = math.max(0, math.floor(height - keyboard - self.content))
    -- The ground ends between two lines of the book's page; the words stay on the keyboard.
    local reader = require("apps/reader/readerui").instance
    local _upper, edge = overlay.edges(reader, nil, height - self.content_top)
    self.edge = math.max(0, edge)
    self.dock = "bottom"
    Sheet.init(self)
end

function Note:save()
    if self.closing then return end -- Enter twice: KOReader calls a moment after each
    local text = self.field:getText()
    if self.asking then return self:send(text) end
    self:close()
    self.params.save(text)
end

function Note:setTyping(typing)
    if self.typing == typing or self.closing then return end
    self.typing = typing
    if not self:compose() then return end
    -- Only the Save key came or went.
    local top = units.u(self.content_top + 16)
    UIManager:setDirty(self, "ui", Geom:new{ x = 0, y = top, w = self.screen_dimen.w, h = units.u(48) })
end

function Note:build(canvas)
    local top = self.content_top
    local x = (canvas.w - 504) / 2
    canvas:add(x, top + 16, Text:new{ text = self.asking and _("Ask") or _("Note"), family = "serif", italic = true,
        weight = 500, size = 30, lh = 48 })
    if not self.typing then
        canvas:add(x + 280, top + 16, key{ id = "note_save", label = self.asking and _("Ask") or _("Save"), w = 108,
            primary = true,
            on_tap = safe(function() self:save() end) })
    end
    canvas:add(x + 396, top + 16, key{ id = "note_cancel", label = _("Cancel"), w = 108,
        on_tap = safe(function() self:cancel() end) })
    local quote = self.asking and self.params.session.text or self.params.quote or ""
    canvas:add(x, top + (self.low and 72 or 76), Text:new{ text = "\226\128\156" .. quote .. "\226\128\157",
        family = "serif", italic = true, size = 19, lh = 28, width = 504, lines = self.low and 1 or 2 })
    canvas:add(x, top + (self.low and 108 or 144), self.field)
end

function Note:cancel() self:close() end

function Note:onShow()
    Sheet.onShow(self)
    UIManager:nextTick(safe(function()
        if UIManager:isWidgetShown(self) then self.field:showKeyboard() end
    end))
end

--- A tap on the page must not throw away what was typed: only Cancel does that.
function Note:onKandleSheetTap(arg, ges)
    if self.field:getText() ~= (self.params.text or "") and not self.field:keyboardVisible() then return true end
    return Sheet.onKandleSheetTap(self, arg, ges)
end

function Note:onCloseWidget()
    self.closing = true
    Sheet.onCloseWidget(self)
    if self.params.closed then log.try("note closed", self.params.closed) end
end

function Note:onSetDimensions() self:close() end
Note.onScreenResize = Note.onSetDimensions

router.register("reader_note", function(params) return Note:new{ params = params } end)

--- A question: nothing typed asks nothing. Cancel goes back to where Ask was tapped; anything else that
--- closes the sheet lets the selection go.
local Ask = Note:extend{ asking = true }

function Ask:init()
    Note.init(self)
    self.params.session.mark()
end

function Ask:send(text)
    local question = text:match("^%s*(.-)%s*$")
    if question == "" then return self.field:showKeyboard() end
    local params = self.params
    self.handover = true
    self:close()
    if not router.open("reader_ai", { session = params.session, kind = "ask", question = question,
                                      history = params.history, back = params.back }) then
        params.session.closed()
    end
end

function Ask:cancel()
    local params = self.params
    self.handover = true
    self:close()
    local ok, there = log.try("ask cancel", params.back or params.session.bar)
    if not (ok and there) then params.session.closed() end
end

function Ask:onCloseWidget()
    self.closing = true
    Sheet.onCloseWidget(self)
    if not self.handover then log.try("ask closed", self.params.session.closed) end
end

function Ask:onSuspend() self:close() end

router.register("reader_ask", function(params) return Ask:new{ params = params } end)
