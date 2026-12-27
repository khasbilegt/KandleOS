-- Userpatch run by dev/run.py inside the emulator. Loads a scenario and drives the UI.
local scenario_path = os.getenv("KANDLE_SCENARIO")
if not scenario_path then return end

local Device = require("device")
local Event = require("ui/event")
local Geom = require("ui/geometry")
local UIManager = require("ui/uimanager")
local lfs = require("libs/libkoreader-lfs")
local time = require("ui/time")

local h = { out = "/out", books_dir = "/root/books", time = time }
local Screen = Device.screen

local function log(...)
    io.stdout:write("HARNESS ", table.concat({ ... }, " "), "\n")
    io.stdout:flush()
end
h.log = function(...)
    local t = {}
    for i = 1, select("#", ...) do t[i] = tostring((select(i, ...))) end
    log(unpack(t))
end

function h.wait(seconds) coroutine.yield(seconds or 0.3) end

local function busy()
    local library = package.loaded["kandle/library"]
    if library and library.busy() then return true end
    local horizon = time.now() + time.s(0.4)
    for _, task in ipairs(UIManager._task_queue) do
        if task.time <= horizon and not (task.action == h._step) then return true end
    end
    return false
end

function h.idle(timeout)
    local quiet, waited = 0, 0
    while waited < (timeout or 20) do
        h.wait(0.15)
        waited = waited + 0.15
        quiet = busy() and 0 or quiet + 1
        if quiet >= 3 then break end
    end
    UIManager:forceRePaint()
end

local function search(widget, match, seen, depth)
    if type(widget) ~= "table" or seen[widget] or depth > 30 then return end
    seen[widget] = true
    if match(widget) then return widget end
    for i = #widget, 1, -1 do
        local found = search(widget[i], match, seen, depth + 1)
        if found then return found end
    end
    for _, key in ipairs({ "movable", "buttontable", "layout", "button_table" }) do
        local found = search(rawget(widget, key), match, seen, depth + 1)
        if found then return found end
    end
end

--- Topmost widget with this kandle_id, or whose label/text equals `key`.
function h.find(key)
    local function match(w)
        local dimen = rawget(w, "dimen")
        return dimen and dimen.w and dimen.w > 0
            and (rawget(w, "kandle_id") == key or rawget(w, "kandle_label") == key or rawget(w, "text") == key)
    end
    for i = #UIManager._window_stack, 1, -1 do
        local found = search(UIManager._window_stack[i].widget, match, {}, 0)
        if found then return found end
    end
end

local function send(ges)
    ges.time = time.now()
    UIManager:sendEvent(Event:new("Gesture", ges))
    UIManager:forceRePaint()
end

local function point(a, b)
    if type(a) == "string" then
        local widget = h.find(a)
        assert(widget, "no widget: " .. a)
        return math.floor(widget.dimen.x + widget.dimen.w / 2), math.floor(widget.dimen.y + widget.dimen.h / 2)
    end
    return a, b
end

function h.tap(a, b)
    local x, y = point(a, b)
    send({ ges = "tap", pos = Geom:new{ x = x, y = y, w = 0, h = 0 } })
    h.wait(0.3)
end

--- To Settings, as a reader gets there: the status bar opens the panel, its last button is Settings.
function h.settings()
    h.tap("status_bar"); h.idle()
    h.tap("quick_settings"); h.idle()
end

function h.hold(a, b)
    local x, y = point(a, b)
    send({ ges = "hold", pos = Geom:new{ x = x, y = y, w = 0, h = 0 } })
    h.wait(0.6)
    send({ ges = "hold_release", pos = Geom:new{ x = x, y = y, w = 0, h = 0 } })
    h.wait(0.3)
end

--- direction: "north", "south", "east", "west"; x, y is the start point (default: screen centre).
function h.swipe(direction, x, y)
    local w, height = Screen:getWidth(), Screen:getHeight()
    x, y = x or w / 2, y or height / 2
    send({ ges = "swipe", direction = direction, distance = w / 2,
           pos = Geom:new{ x = x, y = y, w = 0, h = 0 } })
    h.wait(0.3)
end

--- Any other gesture: h.gesture("two_finger_swipe", x, y, { direction = "east", distance = 400 }).
function h.gesture(kind, x, y, fields)
    local ges = { ges = kind, pos = Geom:new{ x = math.floor(x), y = math.floor(y), w = 0, h = 0 } }
    for name, value in pairs(fields or {}) do ges[name] = value end
    send(ges)
    h.wait(0.5)
end

--- Text as a physical keyboard or the system would send it.
function h.type(text)
    UIManager:sendEvent(Event:new("TextInput", text))
    h.wait(0.5)
end

--- Taps a key of the on-screen keyboard.
function h.key(char)
    for i = #UIManager._window_stack, 1, -1 do
        local keyboard = UIManager._window_stack[i].widget
        if keyboard.KEYS then
            local found = search(keyboard, function(w) return rawget(w, "key") == char and w.dimen end, {}, 0)
            h.assert(found, "no key " .. char)
            h.tap(math.floor(found.dimen.x + found.dimen.w / 2), math.floor(found.dimen.y + found.dimen.h / 2))
            return
        end
    end
    error("no keyboard", 2)
end

--- Records every refresh; returns the list, which the caller may empty.
function h.watchRefreshes()
    local list = {}
    local original = UIManager._refresh
    UIManager._refresh = function(self, mode, region, dither)
        if mode then
            list[#list + 1] = { mode = mode, whole = not region or (region.w >= Screen:getWidth() and region.h >= Screen:getHeight()),
                                region = region }
        end
        return original(self, mode, region, dither)
    end
    return list
end

function h.shot(name)
    UIManager:forceRePaint()
    Screen:shot(h.out .. "/" .. name .. ".png")
    log("shot", name)
end

function h.assert(condition, message)
    if not condition then error(message or "assertion failed", 2) end
    return condition
end

function h.stack()
    local names = {}
    for _, window in ipairs(UIManager._window_stack) do
        local w = window.widget
        table.insert(names, rawget(w, "kandle_screen") or w.name or w.id or (rawget(w, "text") and "text:" .. w.text) or "?")
    end
    return table.concat(names, " > ")
end

function h.suspend() UIManager.event_handlers.Suspend(); h.wait(0.6) end
function h.resume() UIManager.event_handlers.Resume(); h.wait(0.6) end
function h.reader() return require("apps/reader/readerui").instance end

--- Full path of the fixture whose file name starts with `name.`
function h.book(name)
    for entry in lfs.dir(h.books_dir) do
        -- Not the sidecar folder, which is named like the book.
        if entry:match("^(.-)%.[^.]+$") == name and not entry:match("%.sdr$") then return h.books_dir .. "/" .. entry end
    end
    error("no book " .. name, 2)
end

--- Fake reading history. opts: percent, pages, ago (seconds), data (the kandleos DocSettings table), status.
function h.seed(name, opts)
    local file = h.book(name)
    local doc_settings = require("docsettings"):open(file)
    if opts.percent then doc_settings:saveSetting("percent_finished", opts.percent) end
    if opts.pages then doc_settings:saveSetting("doc_pages", opts.pages) end
    if opts.data then doc_settings:saveSetting("kandleos", opts.data) end
    if opts.status then doc_settings:saveSetting("summary", { status = opts.status }) end
    doc_settings:flush()
    require("readhistory"):addItem(file, os.time() - (opts.ago or 60))
end

local function report(text)
    local f = io.open(h.out .. "/result.txt", "w")
    f:write(text, "\n")
    f:close()
end

--- fn must make KOReader quit: the run passes if the process ends, fails if it is still here.
function h.quits(fn)
    report("ok")
    fn()
    h.wait(5)
    error("still running: " .. h.stack())
end

local function finish(err)
    report(err or "ok")
    if err then log("FAILED", err) end
    UIManager:quit(err and 1 or 0)
    -- A screen left on the stack would keep the loop alive.
    UIManager:scheduleIn(1, function() os.exit(err and 1 or 0) end)
end

local ok, scenario = pcall(dofile, scenario_path)
if not ok then return finish("cannot load scenario: " .. tostring(scenario)) end
if scenario.setup then
    local setup_ok, err = pcall(scenario.setup, h)
    if not setup_ok then return finish("setup: " .. tostring(err)) end
end

-- The statistics plugin reports its first-run import when history was seeded.
local function dismiss_first_run_popups()
    local popups = {}
    for _, window in ipairs(UIManager._window_stack) do
        local text = window.widget.text
        if type(text) == "string" and (text:match("^Conversion complete") or text:match("^Book info cache")) then table.insert(popups, window.widget) end
    end
    for _, popup in ipairs(popups) do UIManager:close(popup, "ui") end
end

local co = coroutine.create(function()
    h.idle()
    dismiss_first_run_popups()
    h.idle()
    scenario.run(h)
end)
h._step = function()
    local resumed, delay = coroutine.resume(co)
    if not resumed then return finish(debug.traceback(co, tostring(delay))) end
    if coroutine.status(co) == "dead" then return finish() end
    UIManager:scheduleIn(delay, h._step)
end
UIManager:scheduleIn(1, h._step)
