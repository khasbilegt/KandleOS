--- The one text field: KOReader's InputText and keyboard in the design's frame.
--- A widget that keeps its text: create it once and add the same one in every build.
---   self.field = self.field or TextField:new{ window = self, id, w = 504, text, hint, lead = "search",
---                                             on_change = fn(text), on_enter = fn(text),
---                                             secret = true,   -- hides the text, with Show / Hide at the right
---                                             quiet_hint = true, -- the hint in small italics, as on an unused field
---                                             on_keyboard = fn() }   -- the keyboard came or went
---   canvas:add(48, 88, self.field)
local Widget = require("ui/widget/widget")
local UIManager = require("ui/uimanager")
local InputText = require("ui/widget/inputtext")
local Device = require("device")
local Geom = require("ui/geometry")
local Box = require("kandle/ui/box")
local Icon = require("kandle/ui/icon")
local Tap = require("kandle/ui/tap")
local Text = require("kandle/ui/text")
local fonts = require("kandle/fonts")
local log = require("kandle/log")
local theme = require("kandle/theme")
local units = require("kandle/units")
local _ = require("kandle/gettext")

local TextField = Widget:extend{
    window = nil, id = "field", w = 504, h = 56, text = "", hint = "", lead = nil,
    on_change = nil, on_enter = nil, on_keyboard = nil, secret = nil, quiet_hint = nil,
    pad = 14, lead_size = 24, gap = 12, -- before the icon, the icon, and between it and the text
}

local TOGGLE = 72 -- units at the right for Show / Hide

-- Show or Hide, whichever the field's state calls for.
local Toggle = Widget:extend{ field = nil }

function Toggle:getSize() return self.field.words.password:getSize() end
function Toggle:paintTo(bb, x, y) self.field.words[self.field.input.text_type]:paintTo(bb, x, y) end

-- The InputText sits behind this: text and key events always reach it, gestures only while typing.
local Slot = Widget:extend{ field = nil }

function Slot:getSize() return self.field.input:getSize() end
function Slot:paintTo(bb, x, y)
    local field = self.field
    field.input:paintTo(bb, x, y)
    if field.words_hint and field:getText() == "" then
        field.words_hint:paintTo(bb, x, y + math.floor((self:getSize().h - field.words_hint.dimen.h) / 2))
    end
end

function Slot:handleEvent(event)
    if event.handler == "onGesture" then
        local ges = event.args[1].ges
        if ges == "swipe" and self.field:swiped(event.args[1]) then return true end
        -- A hold would open KOReader's clipboard dialog over our page.
        if not self.field:keyboardVisible() or ges:match("^hold") then return end
    end
    return self.field.input:handleEvent(event)
end

function TextField:init()
    assert(self.window, "a text field needs its screen or sheet")
    -- InputText paints black on white; a dark theme inverts the whole field afterwards.
    self.ink, self.paper = require("ffi/blitbuffer").Color8(0), require("ffi/blitbuffer").Color8(0xff)
    local left = self.pad + (self.lead and self.lead_size + self.gap or 0)
    local face = fonts.face("serif", 21)
    local last = self.text
    local right = self.secret and TOGGLE or 14
    self.input = InputText:new{
        -- A thin space keeps the cursor, drawn at the left edge, off the placeholder's first letter.
        text = self.text, hint = self.hint ~= "" and not self.quiet_hint and "\226\128\137" .. self.hint or "", face = face, parent = self.window, focused = false,
        text_type = self.secret and "password" or "text", show_password_toggle = false,
        width = units.u(self.w - left - right), height = math.ceil(face.size * 1.3), scroll = false,
        bordersize = 0, padding = 0, margin = 0,
        enter_callback = function()
            self:hideKeyboard()
            if self.on_enter then log.try("enter", self.on_enter, self:getText()) end
        end,
        edit_callback = function()
            local now = self.input and self.input:getText()
            if now and now ~= last then
                last = now
                if self.on_change then log.try("change", self.on_change, now) end
            end
        end,
    }
    if self.quiet_hint then
        self.words_hint = Text:new{ text = self.hint, family = "serif", italic = true, size = 19, lh = 28, indent = 3,
                                    width = self.w - left - right, color = require("ffi/blitbuffer").Color8(0x33) }
    end
    self.tap = Tap:new{ id = self.id, w = self.w, h = self.h, on_tap = function() self:showKeyboard() end }
    self.tap:add(0, 0, Box:new{ w = self.w, h = self.h, radius = theme.size.radius, border = theme.size.border,
                                border_color = self.ink, fill = self.paper })
    if self.lead then
        self.tap:add(self.pad, (self.h - self.lead_size) / 2,
                     Icon:new{ name = self.lead, size = self.lead_size, color = self.ink })
    end
    self.tap:add(left, (self.h - self.input:getSize().h / units.scale()) / 2, Slot:new{ field = self })
    if self.secret then
        self.words = {}
        for kind, label in pairs({ password = _("Show"), text = _("Hide") }) do
            self.words[kind] = Text:new{ text = label, size = 17, weight = 600, lh = 22, width = TOGGLE, align = "center",
                                         color = self.ink }
        end
        local toggle = Tap:new{ id = self.id .. "_show", w = TOGGLE, h = self.h,
                                on_tap = function() self:reveal(self.input.text_type == "password") end }
        toggle:add(0, (self.h - 22) / 2, Toggle:new{ field = self })
        self.tap:add(self.w - TOGGLE, 0, toggle)
    end
    self[1] = self.tap
    self.window.kandle_fields = self.window.kandle_fields or {}
    self.window.kandle_fields[self] = true
end

function TextField:getSize()
    return Geom:new{ w = units.u(self.w), h = units.u(self.h) }
end

function TextField:paintTo(bb, x, y)
    -- Turned over before and after, so the page shows through unchanged at the rounded corners.
    local dark = theme.hex("paper") == "#000000"
    local w, h = units.u(self.w), units.u(self.h)
    if dark then bb:invertRect(x, y, w, h) end
    self.tap:paintTo(bb, x, y)
    if dark then bb:invertRect(x, y, w, h) end
end

function TextField:handleEvent(event)
    return self.tap:handleEvent(event)
end

function TextField:getText() return self.input:getText() end

function TextField:setText(text)
    self.input:setText(text)
end

--- Shows a secret field's text, or hides it again.
function TextField:reveal(shown)
    if not self.secret then return end
    self.input.text_type = shown and "text" or "password"
    self.input:initTextBox()
    UIManager:setDirty(self.window, "ui", self.tap.dimen)
end

function TextField:keyboardVisible()
    return self.input:isKeyboardVisible() == true
end

function TextField:showKeyboard()
    -- The window must hear taps while the (modal) keyboard is on top of it.
    local came = not self:keyboardVisible()
    self.window.is_always_active = true
    self.input:focus()
    self.input:onShowKeyboard()
    UIManager:setDirty(self.window, "ui", self.tap.dimen)
    if came and self.on_keyboard then log.try("keyboard up", self.on_keyboard) end
end

function TextField:hideKeyboard()
    if not self:keyboardVisible() then return end
    self.window.is_always_active = false
    self.input:onCloseKeyboard()
    self.input:unfocus()
    -- The engine leaves the last letter typed readable until the next one.
    if self.secret and self.input.text_type == "password" then self.input:initTextBox() end
    Device:stopTextInput()
    UIManager:setDirty(self.window, "ui", self.tap.dimen)
    if self.on_keyboard then log.try("keyboard away", self.on_keyboard) end
end

--- Text that is longer than the field moves under a finger that goes up or down.
function TextField:swiped(ges)
    local box = self.input.text_widget
    if not self.tap.dimen:contains(ges.pos) or #box.vertical_string_list <= box.lines_per_page then return false end
    if ges.direction == "north" then
        self.input:scrollDown()
    elseif ges.direction == "south" then
        self.input:scrollUp()
    else
        return false
    end
    UIManager:setDirty(self.window, "ui", self.tap.dimen)
    return true
end

--- Pixels the keyboard takes from the bottom of the screen, for laying out above it.
function TextField:keyboardHeight()
    local keyboard = self.input.keyboard
    return keyboard and keyboard.dimen and keyboard.dimen.h or 0
end

return TextField
