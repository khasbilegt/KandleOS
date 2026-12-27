--- Three windows a book itself can bring up: a picture, the password question, and the engine's page
--- for a file it cannot read. And no cover from a locked PDF.
local log = require("kandle/log")

--- KOReader's full screen picture keeps its ways of zooming and moving; its keys become one "Close".
local function dress_picture(viewer)
    if viewer.with_title_bar or not viewer.fullscreen then return end
    local units = require("kandle/units")
    local theme = require("kandle/theme")
    local key = require("kandle/ui/key")
    local Screen = require("device").screen
    units.init(Screen:getWidth(), Screen:getHeight())
    local close = key{ id = "picture_close", label = require("kandle/gettext")("Close"), w = theme.size.content,
        on_tap = function() viewer:onClose() end }
    local Span = require("ui/widget/verticalspan")
    local over, under = units.u(16), units.u(require("kandle/ui/sheet").KEY_GAP)
    viewer.button_container = require("ui/widget/container/centercontainer"):new{
        dimen = require("ui/geometry"):new{ w = viewer.width, h = over + close:getSize().h + under },
        require("ui/widget/verticalgroup"):new{ Span:new{ width = over }, close, Span:new{ width = under } },
    }
    viewer.main_frame.background = theme.color("paper")
    viewer.buttons_visible = true
    viewer:update()
    viewer.kandle_dressed = true
end

--- KOReader's question with our words. The sheet and its keys are dressed by patches/notices.lua.
local function ask_password(reader, document, try_again)
    local _ = require("kandle/gettext")
    local UIManager = require("ui/uimanager")
    local InputDialog = require("ui/widget/inputdialog")
    local InputText = require("ui/widget/inputtext")
    local dialog
    local function show_label()
        return dialog and dialog._input_widget.text_type == "text" and _("Hide") or _("Show")
    end
    -- KOReader's check box for showing the password is a key of ours instead.
    local toggle = InputText.show_password_toggle
    InputText.show_password_toggle = false
    local ok, err = pcall(function()
        dialog = InputDialog:new{
            title = try_again and _("Wrong password") or _("This book is locked"),
            input_hint = "\226\128\137" .. _("Password"), -- off the cursor
            text_type = "password",
            buttons = { {
                { text = _("Cancel"), id = "close", callback = function()
                    reader:closeDialog()
                    coroutine.resume(reader._coroutine)
                end },
                { text = show_label(), id = "show", callback = function()
                    local input = dialog._input_widget
                    input.text_type = input.text_type == "password" and "text" or "password"
                    input:setText(input:getText(), true)
                    local button = dialog.button_table:getButtonById("show")
                    button:setText(show_label(), button.width)
                    UIManager:setDirty(dialog, "ui")
                end },
                { text = _("Open"), id = "open", is_enter_default = true, callback = function()
                    local success = reader:onVerifyPassword(document)
                    reader:closeDialog()
                    if success then
                        coroutine.resume(reader._coroutine, success)
                    else
                        reader:unlockDocumentWithPassword(document, true)
                    end
                end },
            } },
        }
    end)
    InputText.show_password_toggle = toggle
    if not ok then error(err, 0) end
    dialog.kandle_dressed = true
    reader.password_dialog = dialog
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

return function(tools)
    -- A locked PDF has no page to draw a cover from: KOReader's own extraction would throw.
    tools.wrap("document/pdfdocument", "getCoverPageImage", function(original)
        return function(self, ...)
            if self.is_locked then return end
            return original(self, ...)
        end
    end)

    tools.wrap("ui/widget/imageviewer", "init", function(original)
        return function(self, ...)
            local result = original(self, ...)
            log.try("picture", dress_picture, self)
            return result
        end
    end)

    tools.wrap("apps/reader/readerui", "unlockDocumentWithPassword", function(original)
        return function(self, document, try_again)
            if not log.try("password", ask_password, self, document, try_again) then
                return original(self, document, try_again)
            end
        end
    end)

    -- A damaged book opens as KOReader's page of error text. Close it before that is painted.
    tools.wrap("apps/reader/readerui", "init", function(original)
        return function(self, ...)
            local result = original(self, ...)
            log.try("damaged book", function()
                if not require("kandle/shelf").errorTitle(self.document:getProps().title) then return end
                local file = self.document.file
                require("ui/uimanager"):nextTick(function()
                    log.try("damaged book", function()
                        if require("apps/reader/readerui").instance ~= self then return end
                        self:onHome()
                        -- It was never read: not the book to resume.
                        require("readhistory"):removeItemByPath(file)
                        require("kandle/router").tab("home")
                        require("kandle/ui/notice").show(require("kandle/gettext")("This book cannot be opened here"))
                    end)
                end)
            end)
            return result
        end
    end)
end
