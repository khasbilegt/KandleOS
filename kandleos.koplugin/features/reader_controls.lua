--- Our controls in place of KOReader's reader menu and bottom panel (screens/reader_controls.lua).
--- Both hooks always take over, so no tap or swipe in a book reaches the stock menus.
local hooks = require("kandle/hooks")
local log = require("kandle/log")

local sheet, question

local function shown(widget)
    return widget ~= nil and require("ui/uimanager"):isWidgetShown(widget)
end

--- The controls could not be built, or a key failed. They are the only way out of a book, so offer
--- one in KOReader's plainest dialog. Never router.fail: supervised, that would loop through restarts.
local function failed()
    local UIManager = require("ui/uimanager")
    local ConfirmBox = require("ui/widget/confirmbox")
    local _ = require("kandle/gettext")
    if shown(question) then return end
    question = ConfirmBox:new{
        text = _("The book controls did not work. Close the book?"),
        ok_text = _("Close the book"),
        cancel_text = _("Keep reading"),
        ok_callback = function()
            UIManager:nextTick(function()
                local reader = require("apps/reader/readerui").instance
                if reader then reader:onHome() end
            end)
        end,
    }
    UIManager:show(question)
end

--- Our screens are laid out upright only: in a book turned to landscape (by KOReader, earlier) the keys,
--- the way out among them, would be off the screen.
local function upright()
    local Screen = require("device").screen
    if Screen:getRotationMode() % 2 == 0 then return end
    local reader = require("apps/reader/readerui").instance
    reader:handleEvent(require("ui/event"):new("SetRotationMode", Screen.DEVICE_ROTATED_UPRIGHT))
end

--- One tap may ask twice (bottom panel, then menu): the second finds the sheet, or the question, up.
local function open()
    if shown(sheet) or shown(question) then return end
    log.try("turn upright", upright)
    sheet = require("kandle/router").open("reader_controls", { on_error = failed })
    if not sheet then failed() end
end

local function take_over()
    log.try("reader controls", open)
    return true
end

hooks.set("reader_menu", function(_menu, _tab, do_not_show)
    -- KOReader's menu search builds the menu without showing it, then reads it.
    if do_not_show then return false end
    return take_over()
end)
hooks.set("reader_config", take_over)
