--- Every pop-up of KOReader in the printed-page design. KOReader's classes stay: each wrapper lets the
--- stock init run and then changes what it looks like, so callbacks, timeouts and dismissal are stock's,
--- and an error here leaves the stock widget as it was.
return function(tools)
    local root = require("kandle/env").root
    local log = require("kandle/log")
    local notice = require("kandle/ui/notice")
    local ask = require("kandle/ui/ask_sheet")
    local Text = require("kandle/ui/text")
    local theme = require("kandle/theme")
    local units = require("kandle/units")
    local _ = require("kandle/gettext")
    local Device = require("device")
    local Font = require("ui/font")
    local UIManager = require("ui/uimanager")
    local VerticalGroup = require("ui/widget/verticalgroup")
    local VerticalSpan = require("ui/widget/verticalspan")
    local Screen = Device.screen
    -- What stays of KOReader's dialogs is white whatever our theme: restyle those in black on white.
    local Blitbuffer = require("ffi/blitbuffer")
    local BLACK, WHITE, GREY = Blitbuffer.COLOR_BLACK, Blitbuffer.COLOR_WHITE, Blitbuffer.Color8(0x99)

    -- KOReader's widgets die on a face that does not load: then its own font.
    local function font(name)
        local path = root .. "/fonts/" .. name .. ".ttf"
        if Font:getFace(path, 16) then return path end
        log.warn("font missing:", name)
        return "NotoSans-Regular.ttf"
    end
    local REGULAR, STRONG = font("Commissioner-Regular"), font("Commissioner-SemiBold")
    local TITLE = font("Piazzolla-MediumItalic")

    -- KOReader's UI font names, ours while one of its pop-ups is laid out.
    local FACES = {
        cfont = REGULAR, ffont = REGULAR, smallffont = REGULAR, infofont = REGULAR, smallinfofont = REGULAR,
        x_smallinfofont = REGULAR, xx_smallinfofont = REGULAR, infont = REGULAR, smallinfofontbold = STRONG,
        pgfont = REGULAR,
        tfont = TITLE, smalltfont = TITLE, x_smalltfont = TITLE,
    }

    local function pack(...) return { n = select("#", ...), ... } end

    local function quietly(original)
        return function(...)
            local saved = {}
            for name, path in pairs(FACES) do
                saved[name] = Font.fontmap[name]
                Font.fontmap[name] = path
            end
            local result = pack(pcall(original, ...))
            for name in pairs(FACES) do Font.fontmap[name] = saved[name] end
            if not result[1] then error(result[2], 0) end
            return unpack(result, 2, result.n)
        end
    end

    --- after(module, method, fn): the stock method, then fn(self, ...) whose errors are only logged.
    local function after(module, method, fn)
        tools.wrap(module, method, function(original)
            return function(self, ...)
                local result = pack(original(self, ...))
                log.try("notices " .. module, fn, self, ...)
                return unpack(result, 1, result.n)
            end
        end)
    end

    local function head(text)
        if type(text) ~= "string" or #text <= 200 then return text end
        local cut = 200
        while cut > 1 and (text:byte(cut + 1) or 0) >= 128 and (text:byte(cut + 1) or 0) < 192 do cut = cut - 1 end
        return text:sub(1, cut)
    end

    local function dressed(module, dress)
        tools.wrap(module, "init", function(original)
            return function(self, ...)
                if self.kandle_in_init then return original(self, ...) end
                local full = self.text
                self.kandle_in_init, self.text = true, head(full)
                local ok, err = pcall(original, self, ...)
                self.kandle_in_init, self.text = nil, full
                if not ok then error(err, 0) end
                if not log.try("notices " .. module, dress, self) and head(full) ~= full then
                    self:free()
                    return original(self, ...) -- stock's own box, with all of the words
                end
            end
        end)
    end

    local function quiet(module, method)
        tools.wrap(module, method, quietly)
    end

    local function screen_size() return Screen:getSize() end

    --- Night: what stays of KOReader's dialogs is turned over as a whole. (With KOReader's own night mode
    --- on as well, theme.color already answers in reverse and the screen does the turning.)
    local function dark() return theme.hex("paper") == "#000000" end

    --- Is what lies under `widget` a page or a screen, with no dialog, sheet or keyboard?
    local function over_a_page(widget)
        local stack = UIManager._window_stack
        for i = #stack, 1, -1 do
            local below = stack[i].widget
            if below ~= widget and not below.toast then
                if below.kandle_screen then return not below.is_sheet end
                local reader = package.loaded["apps/reader/readerui"]
                local files = package.loaded["apps/filemanager/filemanager"]
                return (reader ~= nil and below == reader.instance) or (files ~= nil and below == files.instance)
            end
        end
        return true
    end

    --- Over a dialog, a sheet or the keyboard the strip stands at the top, clear of their keys.
    local function to_top(widget, strip)
        local TopContainer = require("ui/widget/container/topcontainer")
        strip.under = true
        widget[1] = TopContainer:new{ dimen = screen_size(), widget.movable or strip }
    end

    -- A plain message: the strip -------------------------------------------------------------

    local function strip_of(self, lines)
        local words = notice.tidy(self.text)
        if words == nil then return end
        local MovableContainer = require("ui/widget/container/movablecontainer")
        local movable = MovableContainer:new{ unmovable = true, notice.strip(words, lines) }
        return movable
    end

    dressed("ui/widget/infomessage", function(self)
        if self.kandle_blank then self.kandle_blank, self.invisible = nil, false end
        local movable = strip_of(self, self.force_one_line and 1 or 2)
        if not movable then
            -- "Opening file": nothing at all.
            self.kandle_blank, self.invisible = true, true
            return
        end
        self.movable = movable
        self[1] = ask.dock(movable)
    end)

    tools.wrap("ui/widget/infomessage", "onShow", function(original)
        return function(self, ...)
            if self.kandle_blank and not self.show_delay then
                if self.timeout then
                    self._timeout_func = function()
                        self._timeout_func = nil
                        UIManager:close(self)
                    end
                    UIManager:scheduleIn(self.timeout, self._timeout_func)
                end
                return true
            end
            -- Nobody waits for it: it must not take the tap meant for the page.
            local passive = false
            log.try("notice", function()
                if self.movable and self.movable[1] and self.movable[1].kandle_strip and not over_a_page(self) then
                    to_top(self, self.movable[1])
                end
                self.toast = false
                passive = self.dismissable ~= false and not self.dismiss_callback and not self.show_delay
                    and not self.is_infomessage and not self.kandle_sticky
                if not passive then return end
                notice.dismissPassive(self)
                notice.track(self)
                -- Over a dialog or the keyboard the tap only closes it: it must not press a hidden key.
                if over_a_page(self) then self.toast, self.flush_events_on_show = true, false end
            end)
            local result = original(self, ...)
            if passive and not self.timeout then
                self._timeout_func = function()
                    self._timeout_func = nil
                    -- A job may have taken it as its way to be stopped since it was shown.
                    if not self.dismiss_callback and not self.kandle_sticky then UIManager:close(self) end
                end
                UIManager:scheduleIn(notice.seconds, self._timeout_func)
            end
            return result
        end
    end)

    -- Trapper takes a message already on screen as its "tap to stop": it must stay, and catch the tap.
    for _, method in ipairs({ "dismissablePopen", "dismissableRunInSubprocess" }) do
        tools.wrap("ui/trapper", method, function(original)
            return function(self, job, widget, ...)
                if type(widget) == "table" then widget.toast, widget.kandle_sticky = false, true end
                return original(self, job, widget, ...)
            end
        end)
    end

    after("ui/widget/notification", "init", function(self)
        local words = notice.tidy(self.text) or ""
        local strip = notice.strip(words, 1)
        self.frame = strip
        self[1] = ask.dock(strip)
        -- Stock's 2 s is a little short to read.
        if rawget(self, "timeout") == nil then self.timeout = notice.seconds end
    end)

    tools.wrap("ui/widget/notification", "onShow", function(original)
        return function(self, ...)
            log.try("notice", function()
                if self.frame.kandle_strip and not over_a_page(self) then
                    to_top(self, self.frame)
                end
            end)
            return original(self, ...)
        end
    end)

    after("ui/widget/trapwidget", "init", function(self)
        if not self.text or not self.frame then return end
        local words = notice.tidy(self.text)
        if not words then return end
        local strip = notice.strip(words, 2)
        self.frame = strip
        self[1] = ask.dock(strip)
    end)

    -- A question: the sheet ------------------------------------------------------------------

    --- words (kept apart, so ConfirmBox can find its added widgets at their end), a gap, the keys.
    local function sheet(text, rows, added)
        local w, px = ask.content()
        local words = VerticalGroup:new{ align = "left" }
        ask.words(words, notice.tidy(text) or "", w)
        for i, widget in ipairs(added or {}) do
            if i == 1 then table.insert(words, VerticalSpan:new{ width = units.u(12) }) end
            -- KOReader's widgets paint black: on the Night sheet they keep a white ground.
            if theme.current().id == "night" then
                local FrameContainer = require("ui/widget/container/framecontainer")
                widget = FrameContainer:new{ background = WHITE, bordersize = 0, widget }
            end
            table.insert(words, widget)
        end
        local group = VerticalGroup:new{
            align = "left", words, VerticalSpan:new{ width = units.u(32) }, ask.keys(rows, w),
            -- Short words must not narrow the column.
            require("ui/widget/horizontalspan"):new{ width = px },
        }
        local MovableContainer = require("ui/widget/container/movablecontainer")
        return MovableContainer:new{ unmovable = true, ask.frame(group) }, words
    end

    local function close(self) UIManager:close(self) end

    dressed("ui/widget/confirmbox", function(self)
        local rows = {}
        for i, stock_row in ipairs(self.other_buttons or {}) do
            local row = {}
            for j, button in ipairs(stock_row) do
                row[j] = { id = ("ask_other_%d_%d"):format(i, j), label = button.text, on_tap = function()
                    if button.callback then button.callback() end
                    if self.keep_dialog_open then return end
                    close(self)
                end }
            end
            rows[#rows + 1] = row
        end
        -- As in the drawing: the action bordered on the left, the safe way out solid on the right.
        local last = {}
        if not self.no_ok_button then
            last[#last + 1] = { id = "ask_ok", label = self.ok_text, on_tap = function()
                self.ok_callback()
                if self.keep_dialog_open then return end
                close(self)
            end }
        end
        last[#last + 1] = { id = "ask_cancel", label = self.cancel_text, primary = true, on_tap = function()
            self.cancel_callback()
            close(self)
        end }
        table.insert(rows, self.other_buttons_first and 1 or #rows + 1, last)
        local _, px = ask.content()
        self.text_widget_width = px
        local movable, words = sheet(self.text, rows, self._added_widgets)
        -- addWidget takes the added widgets off the end of text_group before it builds again.
        self.text_group = words
        self.movable = movable
        self[1] = ask.dock(movable)
    end)

    dressed("ui/widget/multiconfirmbox", function(self)
        local function choice(n)
            local text_func = self["choice" .. n .. "_text_func"]
            return { id = "ask_choice" .. n, label = text_func and text_func() or self["choice" .. n .. "_text"],
                     disabled = self["choice" .. n .. "_enabled"] == false, on_tap = function()
                self["choice" .. n .. "_callback"]()
                close(self)
            end }
        end
        local rows = {
            { choice(1), choice(2) },
            { { id = "ask_cancel", label = self.cancel_text, primary = true, on_tap = function()
                self.cancel_callback()
                close(self)
            end } },
        }
        local movable = sheet(self.text, rows)
        -- Stock reads the sheet's size as self[1][1].dimen.
        self[1] = ask.dock(movable)
    end)

    -- A sheet must not lie under a strip.
    for _, module in ipairs({ "ui/widget/confirmbox", "ui/widget/multiconfirmbox", "ui/widget/buttondialog",
                              "ui/widget/inputdialog" }) do
        tools.wrap(module, "onShow", function(original)
            return function(self, ...)
                log.try("notices", notice.dismissPassive, self)
                if original then return original(self, ...) end
            end
        end)
    end

    -- Loader ---------------------------------------------------------------------------------

    local function progress_area(self) return self.kandle_sheet and self.kandle_sheet.dimen end

    after("ui/widget/progressbardialog", "init", function(self)
        local w, px = ask.content()
        local group = VerticalGroup:new{ align = "left" }
        local function line(text, size, color)
            table.insert(group, Text:new{ text = text, size = size, lh = size + 8, width = w, color = color })
        end
        if self.title then line(notice.tidy(self.title) or "", 17) end
        if self.subtitle then line(notice.tidy(self.subtitle) or "", 15, theme.color("soft")) end
        local bar = self.progress_bar
        if bar then
            bar.width, bar.height = px, units.u(8)
            bar.margin_h, bar.margin_v, bar.radius, bar.bordersize = 0, 0, 0, 0
            bar.bgcolor, bar.fillcolor = theme.color("tint"), theme.color("ink")
            table.insert(group, VerticalSpan:new{ width = units.u(12) })
            table.insert(group, bar)
        end
        if self.cancel_callback then
            -- Stock's own button does the asking.
            local stock = self[1][1][#self[1][1]]
            local button = stock.buttons[1][1]
            table.insert(group, VerticalSpan:new{ width = units.u(16) })
            table.insert(group, ask.keys({ { { id = "progress_cancel", label = button.text, on_tap = button.callback } } }, w))
        end
        -- The text is shorter than the column: hold the sheet at full width.
        table.insert(group, require("ui/widget/horizontalspan"):new{ width = px })
        self.kandle_sheet = ask.frame(group)
        self[1] = ask.dock(self.kandle_sheet)
    end)

    local function sheet_region(self)
        local area = progress_area(self)
        if area then return area end
        local size, screen = self.kandle_sheet:getSize(), screen_size()
        return require("ui/geometry"):new{ x = 0, y = screen.h - size.h, w = size.w, h = size.h }
    end

    for method, fn in pairs({
        show = function(self) UIManager:show(self, "ui", sheet_region(self)) end,
        close = function(self) UIManager:close(self, "ui", sheet_region(self)) end,
        redrawProgressbar = function(self)
            UIManager:setDirty(self, function() return "ui", sheet_region(self) end)
            UIManager:forceRePaint()
        end,
    }) do
        tools.wrap("ui/widget/progressbardialog", method, function(original)
            return function(self, ...)
                if not self.kandle_sheet then return original(self, ...) end
                return fn(self)
            end
        end)
    end

    -- Stock's heavier dialogs keep their parts and get our type, a flat full-width frame and the bottom edge.

    local picking = false -- a spin or date widget is building its title
    tools.wrap("ui/widget/titlebar", "init", function(original)
        return function(self, ...)
            log.try("notices titlebar", function()
                units.init(Screen:getWidth(), Screen:getHeight())
                local fonts = require("kandle/fonts")
                if not self.title_face then self.title_face = fonts.face("serif", 24, 500, true) end
                self.subtitle_face = fonts.face("sans", 15)
                self.info_text_face = fonts.face("sans", 17)
                if picking then
                    -- On the same margin as the keys below, with no line under it.
                    self.title_h_padding, self.with_bottom_line = require("ui/size").padding.default, false
                elseif self.align == "left" and self.width == Screen:getWidth() and not self.left_icon then
                    self.title_h_padding, self.with_bottom_line = units.u(theme.size.margin), false
                end
            end)
            return original(self, ...)
        end
    end)

    -- Buttons that did not ask for a face: Commissioner, never bold.
    tools.wrap("ui/widget/button", "init", function(original)
        return function(self, ...)
            log.try("notices button", function()
                if not self.text and not self.text_func then return end
                if rawget(self, "text_font_bold") == nil then self.text_font_bold = false end
                if rawget(self, "text_font_face") ~= nil or self.menu_style then return end
                self.text_font_face = STRONG
                if rawget(self, "text_font_size") == nil then
                    units.init(Screen:getWidth(), Screen:getHeight())
                    local factor = Screen:scaleBySize(10000) / 10000
                    self.text_font_size = (units.u(17) - 0.5) / factor
                end
            end)
            return original(self, ...)
        end
    end)

    -- A grid of buttons becomes bordered keys with white space between them.
    tools.wrap("ui/widget/buttontable", "init", function(original)
        return function(self, ...)
            log.try("notices buttontable", function()
                units.init(Screen:getWidth(), Screen:getHeight())
                if rawget(self, "sep_width") == nil then self.sep_width = units.u(8) end
            end)
            local Size = require("ui/size")
            local stock_padding = Size.padding.buttontable
            log.try("notices buttontable", function() Size.padding.buttontable = math.max(stock_padding, units.u(11)) end)
            local result = pack(pcall(original, self, ...))
            Size.padding.buttontable = stock_padding
            if not result[1] then error(result[2], 0) end
            log.try("notices buttontable", function()
                local border, radius = math.max(1, units.u(1.5)), units.u(theme.size.radius)
                local white = WHITE
                local function key(button)
                    local frame = button.frame
                    local inner = button.label_container and button.label_container.dimen
                    if not frame or not inner or frame.bordersize ~= 0 then return end
                    -- The border comes out of the padding and the label's room: the key keeps its size.
                    frame.bordersize, frame.radius = border, radius
                    frame.color = button.enabled == false and GREY or BLACK
                    frame.padding_top = math.max(0, frame.padding_top - border)
                    frame.padding_bottom = math.max(0, frame.padding_bottom - border)
                    inner.w = inner.w - 2 * border
                end
                for _, row in ipairs(self.container) do
                    if row.background then row.background = white end
                    for _, item in ipairs(row) do
                        if item.frame then key(item) elseif item.background then item.background = white end
                    end
                end
            end)
            return unpack(result, 2, result.n)
        end
    end)

    tools.wrap("ui/widget/checkbutton", "init", function(original)
        return function(self, ...)
            log.try("notices checkbutton", function()
                units.init(Screen:getWidth(), Screen:getHeight())
                self.face = require("kandle/fonts").face("sans", 17)
                self.checkmark_face = self.face
            end)
            return original(self, ...)
        end
    end)

    -- A thin, rounded field in our own dialogs' sheets (the frame is rebuilt at every keystroke).
    tools.wrap("ui/widget/inputtext", "initTextBox", function(original)
        return function(self, ...)
            local ours = self.parent and self.parent.kandle_input
            if ours then
                log.try("notices inputtext", function() self.bordersize = math.max(1, units.u(1.5)) end)
            end
            local result = pack(original(self, ...))
            if ours then
                log.try("notices inputtext", function()
                    if self._frame_textwidget then self._frame_textwidget.radius = units.u(theme.size.radius) end
                end)
            end
            return unpack(result, 1, result.n)
        end
    end)

    --- Square corners, no border, the 3 rule as the first thing inside the frame.
    local function flatten(frame, group, width)
        frame.radius, frame.bordersize = 0, 0
        table.insert(group, 1, ask.rule(width, 8, BLACK))
        if group.resetLayout then group:resetLayout() end
    end

    -- Button dialogs (and ButtonDialogTitle, which is this class).
    tools.wrap("ui/widget/buttondialog", "init", function(original)
        return function(self, ...)
            -- A list that stands beside what it belongs to stays there, in our type.
            local anchored = self.anchor ~= nil
            local ok = log.try("notices buttondialog", function()
                local _, px = ask.content()
                local fonts = require("kandle/fonts")
                local Size = require("ui/size")
                if not anchored then
                    self.width = px + 2 * Size.border.window + 2 * Size.padding.button
                    self.shrink_unneeded_width = false
                end
                self.info_face = fonts.face("serif", 19)
                self.info_padding, self.info_margin = 0, 0
                self.title_face = fonts.face("serif", 24, 500, true)
            end)
            local result = original(self, ...)
            if ok and not anchored then
                log.try("notices buttondialog", function()
                    local frame = self.movable[1]
                    local group = frame[1]
                    local inner = group:getSize().w
                    local side = math.floor((Screen:getWidth() - inner) / 2)
                    frame.padding_left, frame.padding_right = side, Screen:getWidth() - inner - side
                    frame.padding_bottom = units.u(require("kandle/ui/ask_sheet").KEY_GAP - 2)
                    local separator = group[2]
                    if separator and separator.background and separator.dimen then
                        separator.background, separator.dimen.h = WHITE, units.u(12)
                    end
                    flatten(frame, group, inner)
                    self.movable.ges_events = {}
                    self[1] = ask.dock(self.movable)
                end)
            end
            log.try("notices night", function() self.movable[1].invert = dark() end)
            return result
        end
    end)
    tools.wrap("ui/widget/buttondialog", "onCloseWidget", function(original)
        return function(self)
            if not self.movable or not self.movable.dimen then return original(self) end
            UIManager:setDirty(nil, function() return "ui", self.movable.dimen end)
        end
    end)

    -- Text entry: a full-width sheet standing on the keyboard.
    local function input_before(self)
        local _, px = ask.content()
        self.input_face = require("kandle/fonts").face("serif", 19)
        self.kandle_input = not self.fullscreen
        if not self.fullscreen then
            local Size = require("ui/size")
            local around = rawget(self, "input_padding") or Size.padding.default
            around = around + (rawget(self, "input_margin") or Size.margin.default) + units.u(1.5)
            self.width, self.text_width, self.border_size = Screen:getWidth(), px - 2 * around, 0
            self.button_padding = units.u(theme.size.margin)
        end
    end

    local function input_after(self, multi)
        if self.fullscreen then return end
        local frame = self.dialog_frame
        -- The keys stand clear of the keyboard, as on every sheet that ends in them.
        table.insert(frame[1], require("ui/widget/verticalspan"):new{
            width = units.u(require("kandle/ui/ask_sheet").KEY_GAP - 18) })
        flatten(frame, frame[1], self.width)
        frame.invert = dark()
        local content = not multi and self.movable or frame
        if not multi and self.movable then self.movable.ges_events = {} end
        local BottomContainer = require("ui/widget/container/bottomcontainer")
        self[1] = BottomContainer:new{ dimen = self[1].dimen, content }
    end

    for _, module in ipairs({ "ui/widget/inputdialog", "ui/widget/multiinputdialog" }) do
        local multi = module:match("multi") ~= nil
        tools.wrap(module, "init", function(original)
            return function(self, ...)
                -- MultiInputDialog runs InputDialog's init first: only the outer one dresses.
                local outer = multi or not self.kandle_multi
                if multi then self.kandle_multi = true end
                local ok = outer and log.try("notices input", input_before, self)
                local result = quietly(original)(self, ...)
                if ok then log.try("notices input", input_after, self, multi) end
                return result
            end
        end)
    end

    -- Number and date pickers.
    local function dock_picker(self, frame, group, content)
        local inner = group:getSize().w
        local side = math.floor((Screen:getWidth() - inner) / 2)
        frame.padding_left, frame.padding_right = side, Screen:getWidth() - inner - side
        frame.padding_bottom = units.u(require("kandle/ui/ask_sheet").KEY_GAP - 2)
        flatten(frame, group, inner)
        frame.invert = dark()
        if self.movable then self.movable.ges_events = {} end
        self[1] = ask.dock(content)
    end

    for _, module in ipairs({ "ui/widget/spinwidget", "ui/widget/datetimewidget" }) do
        local spin = module:match("spin") ~= nil
        tools.wrap(module, spin and "update" or "createLayout", function(original)
            return function(self, ...)
                log.try("notices picker", function()
                    local _, px = ask.content()
                    self.width = px + 2 * require("ui/size").padding.default
                end)
                picking = true
                local ok, result = pcall(function(...) return pack(quietly(original)(self, ...)) end, ...)
                picking = false
                if not ok then error(result, 0) end
                log.try("notices picker", function()
                    if spin then
                        dock_picker(self, self.spin_frame, self.vgroup, self.movable)
                    else
                        dock_picker(self, self.date_frame, self.date_frame[1], self.date_frame)
                    end
                end)
                return unpack(result, 1, result.n)
            end
        end)
    end

    -- Windows that only need our type and square corners.
    quiet("ui/widget/menu", "init")
    quiet("ui/widget/menu", "updateItems")
    after("ui/widget/menu", "init", function(self)
        if self[1] and self[1].radius then self[1].radius = 0 end
        if self[1] then self[1].invert = dark() end
    end)
    quiet("ui/widget/keyvaluepage", "init")
    quiet("ui/widget/keyvaluepage", "_populateItems")
    tools.wrap("ui/widget/textviewer", "init", function(original)
        return function(self, ...)
            log.try("notices textviewer", function()
                units.init(Screen:getWidth(), Screen:getHeight())
                self.width, self.height = Screen:getWidth(), Screen:getHeight()
                self.button_padding = units.u(16)
            end)
            local result = pack(quietly(original)(self, ...))
            log.try("notices textviewer", function()
                self.frame.radius, self.frame.bordersize, self.frame.invert = 0, 0, dark()
            end)
            return unpack(result, 1, result.n)
        end
    end)
    -- A missing dictionary, said shortly (it arrives as a search result).
    tools.wrap("apps/reader/modules/readerdictionary", "startSdcv", function(original)
        return function(self, ...)
            local result = pack(original(self, ...))
            log.try("notices dictionary", function()
                local gettext = require("gettext")
                local long = {
                    [gettext([[No dictionaries installed. Please search for "Dictionary support" in the KOReader Wiki to get more information about installing new dictionaries.]])]
                        = _("No dictionary is installed"),
                    [gettext("There are no enabled dictionaries.\nPlease check the 'Dictionary settings' menu.")]
                        = _("No dictionary is turned on"),
                }
                for _, r in ipairs(result[1] or {}) do
                    if long[r.definition] then r.definition = long[r.definition] end
                end
            end)
            return unpack(result, 1, result.n)
        end
    end)
end
