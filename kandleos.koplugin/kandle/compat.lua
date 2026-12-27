--- With kandle/patches/, the only place that overrides KOReader classes. Every override checks its target exists and
--- falls back to the stock behaviour. Never capture a FileManager or ReaderUI instance here.
local hooks = require("kandle/hooks")
local log = require("kandle/log")

local compat = {}
local installed = false

local function wrap(module, method, wrapper, may_be_missing)
    local ok, class = pcall(require, module)
    if not ok or type(class) ~= "table" then return log.warn("no module", module) end
    local original = class[method]
    if type(original) ~= "function" then
        if not may_be_missing then return log.warn("no method", module, method) end
        original = function() end
    end
    class[method] = wrapper(original)
end

--- Stock method unless the hook takes over.
local function hooked(name, stock_result)
    return function(original)
        return function(self, ...)
            local handled, result = hooks.run(name, self, ...)
            if handled then
                if result ~= nil then return result end
                return stock_result
            end
            return original(self, ...)
        end
    end
end

--- Runs `before`, then the stock method.
local function preceded(before)
    return function(original)
        return function(self, ...)
            log.try("compat", before, self, ...)
            return original(self, ...)
        end
    end
end

--- Shows the hook's widget the way Screensaver:show would, gesture lock included.
--- orig_dimen: the screen size before we turned it upright, if we did.
function compat.showScreensaver(screensaver, widget, orig_dimen)
    local Device = require("device")
    local UIManager = require("ui/uimanager")
    local ScreenSaverWidget = require("ui/widget/screensaverwidget")
    local lock
    if Device:isTouchDevice() and G_reader_settings:readSetting("screensaver_delay") == "gesture" then
        lock = require("ui/widget/screensaverlockwidget"):new{ ui = screensaver.ui, orig_dimen = orig_dimen }
    end
    local holder = ScreenSaverWidget:new{
        widget = widget,
        background = require("kandle/theme").color("paper"),
        covers_fullscreen = true,
    }
    holder.modal = true
    holder.dithered = true
    Device.screen_saver_mode = true
    UIManager:setIgnoreTouchInput(false)
    screensaver.screensaver_widget = holder
    -- White first, as stock does before its own pictures: one refresh leaves a ghost of the page in the greys.
    if Device:hasEinkScreen() then
        log.try("lockscreen flash", function()
            local Screen = Device.screen
            Screen:clear()
            Screen:refreshFull(0, 0, Screen:getWidth(), Screen:getHeight())
        end)
    end
    UIManager:show(holder, "full")
    if lock then
        screensaver.screensaver_lock_widget = lock
        UIManager:show(lock)
    end
    return true
end

--- Runs the screensaver hook upright, as stock does for its own pictures.
--- Returns true when the hook's widget is up; otherwise the rotation is as it was.
local function lockscreen(screensaver)
    local Device = require("device")
    local Screen = Device.screen
    local rotation = Screen:getRotationMode()
    local orig_dimen
    Device.orig_rotation_mode = nil
    if rotation % 2 == 1 then
        orig_dimen = { w = Screen:getWidth(), h = Screen:getHeight() }
        Device.orig_rotation_mode = rotation -- ScreenSaverWidget restores it on close.
        Screen:setRotationMode(Screen.DEVICE_ROTATED_UPRIGHT)
    end
    require("kandle/units").init(Screen:getWidth(), Screen:getHeight())
    local handled, widget = hooks.run("screensaver", screensaver)
    if handled and widget then
        local ok, shown = log.try("lockscreen", compat.showScreensaver, screensaver, widget, orig_dimen)
        if ok and shown then return true end
    end
    if Device.orig_rotation_mode then
        Screen:setRotationMode(rotation)
        Device.orig_rotation_mode = nil
    end
    return false
end

function compat.install()
    if installed then return end
    installed = true

    -- FileManager is shown at start and after every book; the start screen goes on top before the first paint.
    wrap("apps/filemanager/filemanager", "onShow", function(original)
        return function(self, ...)
            local result = original(self, ...)
            log.try("home", function() require("kandle/router").on_file_manager() end)
            return result
        end
    end, true)

    -- Exit relies on an empty window stack: our screens and sheets must go with the stock ones.
    local function close_ours() require("kandle/router").clear() end
    wrap("apps/filemanager/filemanager", "onClose", preceded(close_ours))
    wrap("apps/reader/readerui", "onClose", preceded(function(reader)
        log.try("close sheets", close_ours)
        if reader.highlight then require("kandle/selection_drag").stop(reader.highlight) end
        require("kandle/snapshot").save(reader)
    end))
    wrap("apps/reader/readerui", "init", function(original)
        return function(self, ...)
            local result = original(self, ...)
            log.try("reader opened", function() require("kandle/app_state").reader_opened() end)
            return result
        end
    end)

    -- Screensaver:show comes before the Suspend event, so the snapshot is taken here.
    wrap("ui/screensaver", "setup", function(original)
        return function(self, ...)
            log.try("snapshot", function()
                local reader = require("apps/reader/readerui").instance
                if reader then require("kandle/snapshot").save(reader) end
            end)
            local result = original(self, ...)
            hooks.run("screensaver_setup", self, ...)
            return result
        end
    end)
    -- The hook returns a full-screen widget; showing and closing it stays KOReader's business.
    wrap("ui/screensaver", "show", function(original)
        return function(self, ...)
            if self.ui and hooks.has("screensaver") then
                local ok, shown = log.try("lockscreen", lockscreen, self)
                if ok and shown then return end
            end
            return original(self, ...)
        end
    end)

    -- A tap something answered, in a book too.
    wrap("ui/widget/container/inputcontainer", "onGesture", function(original)
        return function(self, ev)
            local handled = original(self, ev)
            if handled and ev.ges == "tap" then hooks.run("tap") end
            return handled
        end
    end)

    wrap("apps/reader/modules/readermenu", "onShowMenu", hooked("reader_menu", true))
    wrap("apps/reader/modules/readerconfig", "onShowConfigMenu", hooked("reader_config", true))
    wrap("apps/reader/modules/readerhighlight", "onShowHighlightMenu", hooked("highlight_menu", true))
    wrap("apps/reader/modules/readerhighlight", "showHighlightNoteOrDialog", hooked("highlight_tap", true))
    wrap("apps/reader/modules/readerdictionary", "showDict", hooked("define", true))

    -- One file per KOReader part that is replaced: kandle/patches/<name>.lua returns function(tools).
    local dir = require("kandle/env").root .. "/kandle/patches"
    local names = {}
    for file in require("libs/libkoreader-lfs").dir(dir) do
        local name = file:match("^([%w_]+)%.lua$")
        if name then table.insert(names, name) end
    end
    table.sort(names)
    for _, name in ipairs(names) do
        log.try("patch " .. name, function()
            require("kandle/patches/" .. name)({ wrap = wrap, hooked = hooked, preceded = preceded })
        end)
    end
end

return compat
