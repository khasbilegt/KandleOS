--- The on-screen keyboard in the printed-page design (design/lib/kandle.py, `keyboard`). The class, its
--- input and its callers are KOReader's; the layouts, sizes and keys are ours. Any error while the keys
--- are built leaves KOReader's keyboard, until the next start.
return function(tools)
    local log = require("kandle/log")
    local theme = require("kandle/theme")
    local units = require("kandle/units")
    local Text = require("kandle/ui/text")
    local icons = require("kandle/icons")
    local layouts = require("kandle/keyboard_layouts")
    local _ = require("kandle/gettext")
    local Device = require("device")
    local Geom = require("ui/geometry")
    local GestureRange = require("ui/gesturerange")
    local UIManager = require("ui/uimanager")
    local BottomContainer = require("ui/widget/container/bottomcontainer")
    local InputContainer = require("ui/widget/container/inputcontainer")
    local WidgetContainer = require("ui/widget/container/widgetcontainer")
    local time = require("ui/time")
    local util = require("util")
    local Screen = Device.screen

    local SETTING = "kandle_keyboard_layout"
    local TOP, ROW, ROW_GAP, BOTTOM = 16, 54, 6, 14 -- 264 units in all, the same for every layout and page
    local broken = false

    -- One key ------------------------------------------------------------------------------------------

    --- key: what harness and KOReader's focus know it by; char: what it types.
    local Key = InputContainer:extend{
        key = nil, char = nil, kind = "char", label = nil, icon = nil, size = 21,
        solid = false, lit = false, w = 0, h = 0, reach_x = 0, reach_y = 0, keyboard = nil,
    }

    function Key:init()
        self.dimen = Geom:new{ x = 0, y = 0, w = self.w, h = self.h }
        if self.label then
            -- A long translation gets smaller type, then an ellipsis.
            local room = (self.w - units.u(8)) / units.scale()
            local words = { text = self.label, size = self.size, weight = 600, lh = 24 }
            self.text = Text:new(words)
            while self.text.natural > units.u(room) and words.size > 13 do
                self.text:free()
                words.size = words.size - 1
                self.text = Text:new(words)
            end
            if self.text.natural > units.u(room) then
                self.text:free()
                words.width = room
                self.text = Text:new(words)
            end
        end
        self.ges_events = {}
        for name, ges in pairs{ TapSelect = "tap", HoldSelect = "hold", HoldReleaseKey = "hold_release",
                                PanReleaseKey = "pan_release", SwipeKey = "swipe" } do
            self.ges_events[name] = { GestureRange:new{ ges = ges, range = self.dimen } }
        end
    end

    function Key:getSize() return Geom:new{ w = self.w, h = self.h } end

    function Key:paintTo(bb, x, y)
        self.x, self.y = x, y
        -- The gaps belong to the keys beside them.
        self.dimen.x, self.dimen.y = x - self.reach_x, y - self.reach_y
        self.dimen.w, self.dimen.h = self.w + 2 * self.reach_x, self.h + 2 * self.reach_y
        local r, bw = units.u(theme.size.radius), math.max(1, units.u(theme.size.border))
        local dark = self.solid ~= (self.pressed == true)
        local ink = theme.color("ink")
        local fg = dark and theme.color("paper") or ink
        bb:paintRoundedRect(x, y, self.w, self.h, ink, r)
        if not dark then
            bb:paintRoundedRect(x + bw, y + bw, self.w - 2 * bw, self.h - 2 * bw,
                theme.color(self.lit and "sel" or "paper"), r - bw)
        end
        if self.focused then bb:paintBorder(x + 2 * bw, y + 2 * bw, self.w - 4 * bw, self.h - 4 * bw, bw, fg) end
        if self.icon then
            local mask, px = icons.mask(self.icon, 24)
            if mask then
                bb:colorblitFrom(mask, x + math.floor((self.w - px) / 2), y + math.floor((self.h - px) / 2),
                    0, 0, px, px, fg)
            end
        elseif self.text then
            local line = self.text.widgets[1]
            line.widget.fgcolor = fg
            self.text:paintTo(bb, x + math.floor((self.w - self.text.dimen.w) / 2),
                y + math.floor((self.h - self.text.dimen.h) / 2))
        end
    end

    function Key:free()
        if self.text then self.text:free() end
    end

    --- Shown pressed, then let go: two quick refreshes of the key alone.
    function Key:flash()
        if not self.x or G_reader_settings:isFalse("flash_keyboard") then return end
        local rect = Geom:new{ x = self.x, y = self.y, w = self.w, h = self.h }
        for _, pressed in ipairs{ true, false } do
            self.pressed = pressed
            UIManager:widgetRepaint(self, self.x, self.y)
            UIManager:setDirty(nil, "fast", rect)
            if pressed then
                UIManager:forceRePaint()
                UIManager:yieldToEPDC()
            end
        end
    end

    function Key:press()
        local keyboard, kind = self.keyboard, self.kind
        if kind == "shift" then
            -- On the letters one Shift holds for one letter; a long press locks it.
            keyboard.release_shift = not keyboard.shiftmode
            keyboard:setLayer("Shift")
        elseif kind == "layer" then
            keyboard.shiftmode, keyboard.release_shift = false, false
            keyboard:setLayer("Sym")
        elseif kind == "globe" then
            keyboard:kandleSwitch()
        else
            self:flash()
            if kind == "delete" then
                keyboard:delChar()
            elseif kind == "action" then
                if self.closes then
                    keyboard:onCloseWithKey()
                else
                    keyboard:addChar("\n")
                end
            else
                keyboard:addChar(self.char)
                if keyboard.shiftmode and not keyboard.symbolmode and keyboard.release_shift then
                    keyboard:setLayer("Shift")
                end
            end
        end
    end

    function Key:onTapSelect()
        Device:performHapticFeedback("KEYBOARD_TAP")
        self.keyboard.ignore_first_hold_release, self.keyboard.kandle_held = false, false
        if not log.try("keyboard key", self.press, self) then self.keyboard:kandleGiveUp() end
        return true
    end

    function Key:onSwipeKey() return self:onTapSelect() end

    function Key:onHoldSelect()
        local keyboard = self.keyboard
        if self.kind ~= "shift" and self.kind ~= "delete" then return true end
        Device:performHapticFeedback("LONG_PRESS")
        keyboard.kandle_held = true -- the release must not press it again, nor the key that replaces it
        local ok = log.try("keyboard hold", function()
            if self.kind == "delete" then return keyboard:delToStartOfLine() end
            keyboard.release_shift = false
            if keyboard.shiftmode then
                keyboard:initLayer()
                keyboard:_refresh(false)
            else
                keyboard:setLayer("Shift")
            end
        end)
        if not ok then keyboard:kandleGiveUp() end
        return true
    end

    function Key:onHoldReleaseKey()
        local keyboard = self.keyboard
        if keyboard.kandle_held or keyboard.ignore_first_hold_release then
            keyboard.kandle_held, keyboard.ignore_first_hold_release = false, false
            return true
        end
        return self:onTapSelect()
    end

    Key.onPanReleaseKey = Key.onHoldReleaseKey

    function Key:onFocus() self.focused = true return true end
    function Key:onUnfocus() self.focused = false return true end

    -- The board ----------------------------------------------------------------------------------------

    local Board = WidgetContainer:extend{ keyboard = nil }

    function Board:getSize() return self.dimen end

    function Board:paintTo(bb, x, y)
        self.dimen.x, self.dimen.y = x, y
        local keyboard = self.keyboard
        if keyboard.kandle and not log.try("keyboard paint", self.draw, self, bb, x, y) then
            -- Not in the middle of a repaint: the next turn of the loop.
            UIManager:nextTick(function() keyboard:kandleGiveUp() end)
        end
    end

    function Board:draw(bb, x, y)
        bb:paintRect(x, y, self.dimen.w, self.dimen.h, theme.color("paper"))
        -- On a screen of ours a hairline parts the keys from what is above; sheets and dialogs have their own.
        local parent = self.keyboard.inputbox.parent
        if parent and parent.kandle_screen and not parent.is_sheet then
            -- As wide as the status bar's where there is one.
            local w = parent.kandle_status and self.dimen.w or units.u(theme.size.content)
            bb:paintRect(x + math.floor((self.dimen.w - w) / 2), y, w, math.max(1, units.u(1)), theme.color("ink"))
        end
        for _, key in ipairs(self) do key:paintTo(bb, x + key.left, y + key.top) end
    end

    --- The words on the black key, and whether it only puts the keyboard away.
    local function action(keyboard)
        local input = keyboard.inputbox
        if input.kandle_action then return input.kandle_action end
        if not input.enter_callback then return _("Enter") end
        local parent = input.parent
        if parent and parent.buttons then -- a dialog of KOReader's: its own key that Enter stands for
            for _i, row in ipairs(parent.buttons) do
                for _j, button in ipairs(row) do
                    if button.is_enter_default then
                        -- A long translation would shrink to nothing in the key.
                        local probe = Text:new{ text = button.text, size = 19, weight = 600 }
                        local fits = probe.natural <= units.u(116 - 8)
                        probe:free()
                        return fits and button.text or _("Enter")
                    end
                end
            end
            return _("Done"), true
        end
        local screen = parent and parent.kandle_screen
        if screen == "reader_search" then return _("Search") end
        if screen == "reader_note" then return _("Save") end
        return _("Done")
    end

    --- A password starts in English, and what the globe does there is not remembered.
    local function language(keyboard)
        local input = keyboard.inputbox
        local lang = keyboard.kandle_lang
        if not lang and input.is_password_type then lang = "en" end
        if not lang then
            lang = G_reader_settings:readSetting(SETTING) or "en"
        end
        return layouts[lang] and lang ~= "symbols" and lang or "en"
    end

    --- The four rows, each a list of { kind, w, gap before the next, ... }, in units.
    local function rows(keyboard, lang)
        local letters = layouts[lang]
        local symbols, shifted = keyboard.symbolmode, keyboard.shiftmode
        local page = symbols and layouts.symbols or letters
        local cap = page.cap or (page.span - (page.cols - 1) * page.gap) / page.cols
        local out = {}
        for i, chars in ipairs((shifted and page.upper or page.rows)) do
            local row = { gap = page.gap }
            for _, char in ipairs(util.splitToChars(chars)) do
                row[#row + 1] = { key = char, char = char, label = char, w = cap }
            end
            if i == 3 then
                local side = (page.span - #row * cap - (#row + 1) * page.gap) / 2
                local shift = { key = "Shift", kind = "shift", w = side }
                if symbols then
                    shift.label, shift.size = shifted and "123" or "#+=", 17
                else
                    shift.icon = "shift"
                    shift.lit = shifted and keyboard.release_shift == true
                    shift.solid = shifted and keyboard.release_shift ~= true
                end
                table.insert(row, 1, shift)
                row[#row + 1] = { key = "Delete", kind = "delete", icon = "delete", w = side }
            end
            out[i] = row
        end
        local label, closes = action(keyboard)
        out[4] = { gap = 5,
            { key = symbols and "ABC" or "123", kind = "layer", label = symbols and letters.abc or "123", size = 17, w = 72 },
            { key = "Globe", kind = "globe", icon = "globe", w = 72 },
            { key = " ", char = " ", label = _("Space"), size = 17, w = letters.span - 72 - 72 - 48 - 116 - 4 * 5 },
            { key = "?", char = "?", label = "?", w = 48 },
            { key = "Action", kind = "action", label = label, size = 19, w = 116, solid = true, closes = closes },
        }
        return out
    end

    local function build(keyboard)
        units.init(Screen:getWidth(), Screen:getHeight())
        keyboard:free()
        local lang = language(keyboard)
        local board = Board:new{ keyboard = keyboard,
            dimen = Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = units.u(TOP + 4 * ROW + 3 * ROW_GAP + BOTTOM) } }
        keyboard.layout = {}
        for i, row in ipairs(rows(keyboard, lang)) do
            local width = (#row - 1) * row.gap
            for _, spec in ipairs(row) do width = width + spec.w end
            local x = (Screen:getWidth() / units.scale() - width) / 2
            local y = TOP + (i - 1) * (ROW + ROW_GAP)
            local line = {}
            for _, spec in ipairs(row) do
                local gap, w = row.gap, spec.w
                spec.keyboard = keyboard
                spec.left, spec.top = units.u(x), units.u(y)
                spec.w, spec.h = units.u(x + w) - spec.left, units.u(y + ROW) - spec.top
                x = x + w + gap
                spec.reach_x, spec.reach_y = math.floor(units.u(gap) / 2), math.floor(units.u(ROW_GAP) / 2)
                local key = Key:new(spec)
                table.insert(board, key)
                table.insert(line, key)
            end
            keyboard.layout[i] = line
        end
        keyboard[1] = BottomContainer:new{ dimen = Screen:getSize(), board }
        keyboard.dimen = board.dimen
        keyboard.kandle_built = lang .. "\0" .. action(keyboard)
    end

    --- Gives this keyboard back to KOReader, and every one after it.
    local function give_up(keyboard)
        broken = true
        for _, field in ipairs{ "kandle", "kandle_dressed", "kandle_built", "kandle_lang", "dimen" } do
            keyboard[field] = nil
        end
        keyboard[1], keyboard.layout = nil, nil
    end

    -- KOReader's class ---------------------------------------------------------------------------------

    local Keyboard = require("ui/widget/virtualkeyboard")
    --- Ours failed with the keyboard already made: KOReader's takes its place, on its letters.
    function Keyboard:kandleGiveUp()
        if not self.kandle then return end
        give_up(self)
        self.keyboard_layer, self.shiftmode, self.symbolmode = nil, false, false
        self:init()
        UIManager:setDirty("all", "ui")
    end

    function Keyboard:kandleSwitch()
        self:onSwitchingKeyboardLayout()
        local lang, order = language(self), layouts.order
        local next_lang = order[(util.arrayContains(order, lang) or 0) % #order + 1]
        if self.inputbox.is_password_type then
            self.kandle_lang = next_lang
        else
            G_reader_settings:saveSetting(SETTING, next_lang)
        end
        -- To the letters: on the second page the change would not show.
        self.shiftmode, self.symbolmode, self.release_shift = false, false, false
        self:initLayer()
        self:_refresh(false)
    end

    tools.wrap("ui/widget/virtualkeyboard", "init", function(original)
        return function(self, ...)
            if not broken then
                local ok = log.try("keyboard", function()
                    if self.uwrap_func then
                        self.uwrap_func()
                        self.uwrap_func = nil
                    end
                    -- KOReader and the scenarios take a window with KEYS for the keyboard.
                    self.KEYS = {}
                    self.shiftmode_keys, self.symbolmode_keys = {}, {}
                    self.utf8mode_keys, self.umlautmode_keys = {}, {}
                    self.min_layer, self.max_layer = 1, 4
                    self.width = Screen:getWidth()
                    self.kandle, self.kandle_dressed = true, true
                    self:initLayer(self.keyboard_layer)
                    if not self.kandle then return end -- given up while building
                    self.height = self.dimen.h
                    self.tap_interval_override =
                        time.ms(G_reader_settings:readSetting("ges_tap_interval_on_keyboard_ms", 0))
                    self:registerKeyEvents()
                end)
                if ok then return end
                give_up(self)
            end
            return original(self, ...)
        end
    end)

    tools.wrap("ui/widget/virtualkeyboard", "addKeys", function(original)
        return function(self, ...)
            if not self.kandle then return original(self, ...) end
            if not log.try("keyboard", build, self) then
                self:kandleGiveUp()
            end
        end
    end)

    -- The screen a field is on is named only after its keyboard was made: look again as it comes up.
    tools.wrap("ui/widget/virtualkeyboard", "onShow", function(original)
        return function(self, ...)
            if self.kandle then
                log.try("keyboard show", function()
                    if self.kandle_built ~= language(self) .. "\0" .. action(self) then self:initLayer() end
                end)
            end
            return original(self, ...)
        end
    end)

    -- No flash as it comes and goes.
    tools.wrap("ui/widget/virtualkeyboard", "_refresh", function(original)
        return function(self, want_flash, ...)
            if self.kandle then want_flash = false end
            return original(self, want_flash, ...)
        end
    end)
end
