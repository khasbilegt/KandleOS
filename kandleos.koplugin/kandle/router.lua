--- Opens screens by name. Files in screens/ call router.register(name, factory).
--- factory(params) returns a Screen (kandle/ui/screen) or a sheet.
local UIManager = require("ui/uimanager")
local Geom = require("ui/geometry")
local lfs = require("libs/libkoreader-lfs")
local units = require("kandle/units")
local log = require("kandle/log")
local fields = require("kandle/ui/fields")

local router = {}
local factories = {}
local stack = {}
local broken = false

router.START = "home"
router.TABS = { library = true, home = true }

function router.register(name, factory)
    factories[name] = factory
end

function router.registered(name) return factories[name] ~= nil end

local function make(name, params)
    local factory = factories[name]
    if not factory then
        factory = require("kandle/ui/placeholder")
    end
    local ok, widget = log.try("screen " .. name, factory, params or {}, name)
    if not ok or not widget or widget.failed then return end
    widget.kandle_screen = name
    widget.kandle_params = params
    return widget
end

local function notify(text)
    log.try("notify", function()
        local InfoMessage = require("ui/widget/infomessage")
        UIManager:show(InfoMessage:new{ text = text, timeout = 3 })
    end)
end

-- Supervised there is no KOReader to show: a restart is on its way.
local function notify_stock()
    if require("kandle/system").supervised() then return end
    notify(require("kandle/gettext")("Something went wrong"))
end

--- After a screen or sheet comes or goes, a tap or two on the way must not act on what is now there:
--- KOReader passes a double tap on as two taps.
local function settle()
    log.try("settle", function() require("device").input:inhibitInputUntil(0.4) end)
end
router.settle = settle -- for a screen that changes what it shows by itself

local function remove(widget, refresh)
    for i = #stack, 1, -1 do
        if stack[i] == widget then table.remove(stack, i) end
    end
    if not UIManager:isWidgetShown(widget) then return end
    -- A sheet refreshes only its own regions.
    if widget.is_sheet then refresh = nil end
    UIManager:close(widget, refresh)
end

--- Closes every open sheet.
function router.closeSheets()
    for i = #stack, 1, -1 do
        if stack[i] and stack[i].is_sheet then remove(stack[i]) end
    end
end

--- Pushes a screen or sheet. Returns it, or nil if it could not be built (the current one stays).
--- A screen closes any open sheets first; a sheet stacks on what is there.
function router.open(name, params)
    local widget = make(name, params)
    if not widget then return end
    for _, w in ipairs(stack) do fields.hide(w) end
    if not widget.is_sheet then router.closeSheets() end
    table.insert(stack, widget)
    UIManager:show(widget, not widget.is_sheet and "ui" or nil)
    require("kandle/app_state").confirm_start()
    settle()
    return widget
end

--- The confirm sheet for leaving ("stock", "reboot" or "off"). Should it fail to build, the way out still
--- works: the request is made without asking.
function router.leave(action)
    if router.open("power", { action = action }) then return end
    log.try("system " .. action, function() require("kandle/system").request(action) end)
end

--- Swaps the top screen.
function router.replace(name, params)
    local old = stack[#stack]
    local widget = router.open(name, params)
    if widget and old then remove(old) end
    return widget
end

--- Switches to a top-level place: drops everything above.
function router.tab(name, params)
    local old = {}
    for i, w in ipairs(stack) do old[i] = w end
    local widget = router.open(name, params)
    if widget then
        for i = #old, 1, -1 do remove(old[i]) end
    end
    return widget
end

--- Closes the top screen (or the given one). A tab at the bottom stays; any other screen there gives way to
--- the start screen, or to the book it was opened over.
function router.back(widget)
    widget = widget or stack[#stack]
    if not widget then return end
    if #stack == 1 and router.TABS[widget.kandle_screen] then return end
    if #stack == 1 and stack[1] == widget and not widget.is_sheet and not require("apps/reader/readerui").instance then
        router.tab(router.START)
        return
    end
    local screen = not widget.is_sheet
    remove(widget, "ui")
    settle()
    -- What was under a screen may be out of date: books added, another order chosen.
    local under = stack[#stack]
    if screen and under and under.onUncover then
        local ok, err = log.try("uncover", under.onUncover, under)
        if not ok then router.fail(under, err) end
    end
end

function router.current() return stack[#stack] end

--- Called by screens as they are closed by anyone.
function router.forget(widget)
    for i = #stack, 1, -1 do
        if stack[i] == widget then table.remove(stack, i) end
    end
end

function router.clear()
    for i = #stack, 1, -1 do remove(stack[i]) end
end

--- Rebuilds every open screen, e.g. after a theme change.
function router.refresh(mode)
    for _, w in ipairs(stack) do
        if w.rebuild then w:rebuild(mode) end
    end
end

--- A screen threw while painting or handling input: leave KandleOS screens for the stock ones.
function router.fail(widget, err)
    log.err("screen failed:", widget and widget.kandle_screen or "?", err)
    broken = true
    require("kandle/app_state").failed()
    UIManager:nextTick(function()
        router.clear()
        notify_stock()
        UIManager:setDirty("all", "full")
    end)
end

local MOBI = { azw = true, azw3 = true, mobi = true, prc = true }
local checked = {}
-- The book being opened, until its first page is up.
local pending

local function id_of(path, mtime, size) return ("%s|%s|%s"):format(path, tostring(mtime), tostring(size)) end

--- Back among the files with a book still pending: KOReader could not open it. Remembered until the
--- next start, so a passing fault does not shut a good book out for good.
local function gave_up()
    if not pending then return end
    local path = pending
    pending = nil
    log.try("failed open", function()
        -- A password that was not given is no fault of the file.
        if path:lower():match("%.pdf$") or path:lower():match("%.djvu$") then
            local document = require("document/documentregistry"):openDocument(path)
            local locked = document and document.is_locked
            if document then document:close() end
            if locked then return end
        end
        local attr = lfs.attributes(path)
        if attr then checked[id_of(path, attr.modification, attr.size)] = false end
    end)
end

--- Amazon's copy protection, read from the file's own header (PalmDOC encryption type, or KFX).
local function protected(path)
    local f = io.open(path, "rb")
    if not f then return false end
    local head, locked = f:read(82) or "", false
    if head:sub(1, 8) == "\234DRMION\238" then
        locked = true
    elseif #head == 82 and head:sub(61, 68) == "BOOKMOBI" then
        local a, b, c, d = head:byte(79, 82)
        f:seek("set", ((a * 256 + b) * 256 + c) * 256 + d + 12)
        local kind = f:read(2)
        locked = kind ~= nil and #kind == 2 and kind ~= "\0\0"
    end
    f:close()
    return locked
end

--- False for a book KOReader cannot open. Only what is certain counts: no engine takes the file,
--- or it is copy protected.
function router.readable(book)
    local id = id_of(book.path, book.mtime, book.size)
    if book.broken then return false end
    if checked[id] == nil then
        local ok, result = log.try("readable", function()
            if not require("document/documentregistry"):hasProvider(book.path) then return false end
            local ext = book.path:match("%.([^%.]+)$")
            return not (ext and MOBI[ext:lower()] and protected(book.path))
        end)
        checked[id] = not ok or result
    end
    return checked[id]
end

--- A book's status line, in the lists.
function router.status(book)
    if not router.readable(book) then return require("kandle/gettext")("Cannot open here") end
    return require("kandle/library").progress(book)
end

local function repaint(screen, rect)
    local ok, err = screen:compose()
    if not ok then return router.fail(screen, err) end
    UIManager:setDirty(screen, "ui", rect and Geom:new{
        x = screen.dimen.x + units.u(rect[1]), y = screen.dimen.y + units.u(rect[2]),
        w = units.u(rect[3]), h = units.u(rect[4]),
    })
end

--- A book was tapped. No pop-up: the screen says "Opening" at once, then the page comes.
--- The screen draws that word from self.opening (the path) and self.opening_from (`from`, else the
--- path), and lists in self.status_rects[from] the rectangle it changes, in units.
function router.read(screen, path, from)
    if screen.opening then return end
    if lfs.attributes(path, "mode") ~= "file" then
        require("kandle/library").refresh()
        return screen:rebuild()
    end
    screen.opening, screen.opening_from = path, from or path
    pending = path
    repaint(screen, screen.status_rects and screen.status_rects[screen.opening_from])
    -- Only now: a list laid out around the keyboard keeps its rows.
    require("kandle/ui/fields").hide(screen)
    -- Painted now: KOReader closes our screens before it starts on the file.
    UIManager:forceRePaint()
    UIManager:nextTick(function()
        -- seamless: KOReader's own "Opening file" box stays invisible.
        local ok = log.try("open", function()
            require("apps/reader/readerui"):showReader(path, nil, true, nil, function() pending = nil end)
        end)
        -- Still on top: KOReader did not take the book.
        if UIManager:isWidgetShown(screen) and (not ok or UIManager:getTopmostVisibleWidget() == screen) then
            screen.opening, screen.opening_from = nil, nil
            screen:rebuild()
        end
    end)
end

--- The file manager was just shown (start, or back from a book): put the Library on top.
function router.on_file_manager()
    if broken then return end
    gave_up()
    router.clear()
    if not router.open(router.START) then
        require("kandle/app_state").failed()
        notify_stock()
    end
end

return router
