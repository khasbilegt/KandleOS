--- Lockscreen (design LockPicker), route "lock_style": the five styles as their drawn miniatures and the
--- three switches. A choice applies at once; only what changed is redrawn. Also route "send_photo" (design
--- SendPhoto): the receiver for one picture and the "if found" words, while the screen is up, as Add books.
local UIManager = require("ui/uimanager")
local Widget = require("ui/widget/widget")
local InputContainer = require("ui/widget/container/inputcontainer")
local GestureRange = require("ui/gesturerange")
local Geom = require("ui/geometry")
local time = require("ui/time")
local Screen_ = require("device").screen
local Screen = require("kandle/ui/screen")
local Canvas = require("kandle/ui/canvas")
local Tap = require("kandle/ui/tap")
local Text = require("kandle/ui/text")
local Box = require("kandle/ui/box")
local key = require("kandle/ui/key")
local rule = require("kandle/ui/rule")
local qr = require("kandle/ui/qr")
local choice_bar = require("kandle/ui/choice_bar")
local screen_head = require("kandle/ui/screen_head")
local hooks = require("kandle/hooks")
local icons = require("kandle/icons")
local lock_style = require("kandle/lock_style")
local log = require("kandle/log")
local router = require("kandle/router")
local theme = require("kandle/theme")
local units = require("kandle/units")
local wifi = require("kandle/update_wifi")
local radio = require("kandle/wifi")
local _ = require("kandle/gettext")

local M, CW = 48, 504
local TILE_W, TILE_H, COLUMN, ROW_STEP, GRID_Y = 138, 184, 183, 228, 88
local SWITCH_Y, SWITCH_H = 545, 60

-- The real lockscreen, until a tap ----------------------------------------------------------------------

local Preview = InputContainer:extend{ covers_fullscreen = true, lock = nil }

function Preview:init()
    self.dimen = Geom:new{ x = 0, y = 0, w = Screen_:getWidth(), h = Screen_:getHeight() }
    self.ges_events = { KandlePreviewTap = { GestureRange:new{ ges = "tap", range = self.dimen } },
                        KandlePreviewSwipe = { GestureRange:new{ ges = "swipe", range = self.dimen } } }
    self[1] = self.lock
end

function Preview:paintTo(bb, x, y)
    bb:paintRect(x, y, self.dimen.w, self.dimen.h, theme.color("paper"))
    self.lock:paintTo(bb, x, y)
end

function Preview:close()
    UIManager:close(self, "full")
    return true
end

Preview.onKandlePreviewTap = Preview.close
Preview.onKandlePreviewSwipe = Preview.close

function Preview:onSuspend() UIManager:close(self) end
function Preview:onShowingReader() UIManager:close(self) end

local function show_lockscreen()
    local reader = package.loaded["apps/reader/readerui"]
    local files = package.loaded["apps/filemanager/filemanager"]
    local ui = reader and reader.instance or files and files.instance
    if not ui then return end
    local handled, widget = hooks.run("screensaver", { ui = ui })
    if handled and widget then UIManager:show(Preview:new{ lock = widget }, "full") end
end

-- The picker --------------------------------------------------------------------------------------------

local NOTES = {
    candle = function() return _("The candle is as tall as what is left of your book.") end,
    cover = function() return _("The cover of the book you are reading.") end,
    quote = function() return _("Your highlights, one at a time.") end,
    photo = function()
        return lock_style.hasPhoto() and _("The photo you sent.") or _("No photo yet. Until then, the candle.")
    end,
    plain = function() return _("Words on paper, and nothing else.") end,
}

local SWITCHES = {
    { part = "title", name = function() return _("Title and author") end },
    { part = "progress", name = function() return _("Progress") end },
    { part = "found", name = function() return _("If found line") end },
}

local function place(i)
    return M + (i - 1) % 3 * COLUMN, GRID_Y + math.floor((i - 1) / 3) * ROW_STEP
end

local Picture = Widget:extend{ bb = nil }

function Picture:paintTo(bb, x, y)
    bb:blitFrom(self.bb, x, y, 0, 0, self.bb:getWidth(), self.bb:getHeight())
    if theme.compensate() then bb:invertRect(x, y, self.bb:getWidth(), self.bb:getHeight()) end
end

local Picker = Screen:extend{}

function Picker:tile(style, on)
    local name = _(style.name)
    local tap = Tap:new{ id = "lock_" .. style.id, label = name, w = TILE_W, h = 212,
                         on_tap = not on and function() self:pick(style.id) end or nil }
    local drawn = icons.art("lock_" .. style.id, TILE_W, TILE_H)
    if drawn then tap:add(0, 0, Picture:new{ bb = drawn }) end
    tap:add(0, 0, Box:new{ w = TILE_W, h = TILE_H, radius = theme.size.radius, border = on and 4 or 1.5,
                           border_color = theme.color("ink") })
    -- Under Night the frame is white on the miniature's white card: a dark line inside sets it off.
    if on then
        tap:add(4, 4, Box:new{ w = TILE_W - 8, h = TILE_H - 8, radius = 4, border = 3,
                               border_color = theme.color("paper") })
    end
    local label = Text:new{ text = name, size = 17, weight = on and 700 or 400, lh = 22 }
    local w = label.natural / units.scale()
    if w > TILE_W then
        label = Text:new{ text = name, size = 17, weight = on and 700 or 400, lh = 22, width = TILE_W }
        w = TILE_W
    end
    tap:add((TILE_W - w) / 2, TILE_H + 6, label)
    if on then tap:add((TILE_W - w) / 2, TILE_H + 27, Box:new{ w = w, h = 2, fill = theme.color("ink") }) end
    return tap
end

function Picker:build(canvas)
    screen_head(canvas, _("Lockscreen"), { back = _("Settings"), on_back = function() router.back(self) end })
    canvas:add(M + CW - 96, 11, key{ id = "show_it", label = _("Show it"), w = 96,
        on_tap = function() log.try("show lockscreen", show_lockscreen) end })

    local current = lock_style.current()
    for i, style in ipairs(lock_style.STYLES) do
        local x, y = place(i)
        canvas:add(x, y, self:tile(style, style.id == current))
    end

    local x, y = place(6)
    local note = Text:new{ text = NOTES[current](), family = "serif", italic = true, size = 17, lh = 22,
                           lines = 5, width = TILE_W, color = theme.color("soft") }
    local note_h = note:lineCount() * note.lh
    local top = y + math.max(0, (TILE_H - note_h - 12 - 48) / 2)
    canvas:add(x, top, note)
    canvas:add(x, top + note_h + 12, key{ id = "send_photo", label = _("Send a photo"), w = TILE_W,
        on_tap = function() router.open("send_photo") end })

    canvas:add(M, SWITCH_Y - 1, rule(CW))
    for i, switch in ipairs(SWITCHES) do
        local row = SWITCH_Y + (i - 1) * SWITCH_H
        canvas:add(M, row + 16, Text:new{ text = switch.name(), family = "serif", size = 21, lh = 28, width = 356 })
        local on = lock_style.shows(switch.part)
        canvas:add(M + CW - 132, row + 6, choice_bar{
            id = "lock_" .. switch.part, w = 132, h = 48, on = on and 1 or 2,
            cells = { { label = _("On") }, { label = _("Off") } },
            on_pick = function(choice) self:switch(i, choice == 1) end,
        })
        canvas:add(M, row + SWITCH_H - 1, rule(CW))
    end
    canvas:add(M, 740, Text:new{
        text = _("Change the \226\128\156if found\226\128\157 words on your phone, from the same page as photos."),
        family = "serif", italic = true, size = 15, lh = 20, lines = 2, width = CW, color = theme.color("soft"),
    })
end

--- Redraws, updating only `rects` ({ x, y, w, h } in units).
function Picker:change(rects)
    local ok, err = self:compose()
    if not ok then return router.fail(self, err) end
    for _i, r in ipairs(rects) do
        UIManager:setDirty(self, "ui", Geom:new{
            x = self.dimen.x + units.u(r[1]), y = self.dimen.y + units.u(r[2]), w = units.u(r[3]), h = units.u(r[4]) })
    end
end

function Picker:pick(id)
    local old = lock_style.current()
    lock_style.set(id)
    local rects = { { select(1, place(6)), select(2, place(6)), TILE_W, TILE_H + 12 } }
    for i, style in ipairs(lock_style.STYLES) do
        if style.id == id or style.id == old then
            local x, y = place(i)
            rects[#rects + 1] = { x, y, TILE_W, 216 } -- the underline ends below the tile's 212
        end
    end
    self:change(rects)
end

function Picker:switch(i, on)
    local part = SWITCHES[i].part
    if lock_style.shows(part) == on then return end
    lock_style.setShows(part, on)
    self:change({ { M + CW - 132, SWITCH_Y + (i - 1) * SWITCH_H + 6, 132, 48 } })
end

--- Back from Send a photo: the style may be another now.
function Picker:onUncover() self:rebuild() end
function Picker:onResume() self:rebuild() end

router.register("lock_style", function() return Picker:new{} end)

-- Send a photo ------------------------------------------------------------------------------------------

local IDLE = time.s(10 * 60)
local OFFLINE, LOST = 20, 5 -- seconds: waiting for Wi-Fi; without it before the server is given up
local QR = 261 -- units: the room for the code

local SendPhoto = Screen:extend{ view = "wifi" }

local function centred(canvas, y, words, o)
    o = o or {}
    local text = Text:new{
        text = words, family = o.family or "serif", size = o.size or 19, weight = o.weight, italic = o.italic,
        lh = o.lh or 28, lines = o.lines or 1, width = o.w or CW, align = "center",
    }
    canvas:add(M + (CW - (o.w or CW)) / 2, y, text)
    return text:lineCount() * text.lh
end

--- What the line over the code says.
function SendPhoto:hint()
    local state = self.state
    local item = state.items[#state.items]
    if item and item.status == "receiving" then
        return (item.percent or 0) >= 99 and _("Preparing your photo") or _("Receiving your photo")
    end
    if item and item.status == "failed" then return item.reason or _("Not added") end
    if state.words then return _("Your \226\128\156if found\226\128\157 words are saved.") end
    if state.connected then return _("Your phone is connected.") end
    return _("Point your phone\226\128\153s camera at this code.")
end

function SendPhoto:ready(canvas)
    local at = self.server
    local hint = self:hint()
    centred(canvas, 92, hint, { lines = 1 })
    self.shown = hint
    if not self.code or self.code.url ~= at.url then
        if self.code then self.code:free() end
        self.code = qr(at.url)
    end
    local side = self.code:getSize().w / units.scale()
    canvas:add(300 - side / 2, 144 + QR / 2 - side / 2, self.code)

    local label = { family = "sans", size = 17, weight = 600, lh = 22 }
    canvas:add(M, 444, rule(CW))
    centred(canvas, 468, _("Or type this address on your phone"), label)
    centred(canvas, 500, at.address, { family = "sans", size = 36, weight = 600, lh = 44 })
    if self.state.locked then
        centred(canvas, 592, _("Too many wrong codes. Leave and come back for a new one."), { w = 408, lines = 3 })
    else
        centred(canvas, 572, _("Then enter this code"), label)
        -- Spaced as the drawing has them.
        centred(canvas, 602, (tostring(at.code):gsub("(%d)", "%1 "):gsub(" $", "")),
                { family = "sans", size = 56, weight = 600, lh = 68 })
    end
    canvas:add(M, 700, rule(CW))
    canvas:add(M, 716, Text:new{
        text = _("Use the same Wi-Fi on both, and only one you trust: the phone page is not encrypted. It takes one photo and the \226\128\156if found\226\128\157 words, and closes when you leave this screen."),
        family = "serif", italic = true, size = 15, lh = 20, lines = 3, width = CW, color = theme.color("soft"),
    })
end

--- A heading, a sentence and at most one key.
function SendPhoto:say(canvas, title, message, id, label, on_tap)
    local y = 264
    y = y + centred(canvas, y, title, { size = 30, weight = 500, italic = true, lh = 48, lines = 2 }) + 12
    if message then y = y + centred(canvas, y, message, { w = 456, lines = 4 }) end
    if id then
        canvas:add(144, y + 32, key{ id = id, label = label, w = 312, h = 56, size = 19, primary = true,
                                     on_tap = on_tap })
    end
end

function SendPhoto:build(canvas)
    screen_head(canvas, _("Send a photo"), { back = _("Lockscreen"), on_back = function() router.back(self) end })
    local view = self.view
    if view == "wifi" then
        self:say(canvas, _("Turning on Wi-Fi"), _("Networks saved on this Kindle connect by themselves."))
    elseif view == "offline" then
        local listed = router.registered("wifi")
        self:say(canvas, _("Not connected"),
                 radio.on() and _("No saved Wi-Fi network is in reach.") or _("Wi-Fi is off."),
                 listed and "choose_network", _("Choose a network"), function() self:networks() end)
    elseif view == "failed" then
        self:say(canvas, _("Cannot receive a photo"), self.reason, "retry", _("Try again"), function() self:retry() end)
    elseif view == "ended" then
        self:say(canvas, _("Receiving has stopped"), nil, "retry", _("Try again"), function() self:retry() end)
    elseif view == "done" then
        self:say(canvas, _("Photo added"), _("It is your lockscreen now."), "show_it", _("Show it"),
                 function() log.try("show lockscreen", show_lockscreen) end)
        if self.server then
            canvas:add(M, 700, rule(CW))
            canvas:add(M, 716, Text:new{
                text = (_("To change the \226\128\156if found\226\128\157 words, use the page on your phone: %1, code %2.")
                    :gsub("%%1", self.server.address):gsub("%%2", self.server.code)),
                family = "serif", italic = true, size = 15, lh = 20, lines = 3, width = CW,
                color = theme.color("soft"),
            })
        end
    else
        self:ready(canvas)
    end
end

function SendPhoto:show(view)
    if view ~= self.view then
        self.view = view
        return self:rebuild()
    end
    local ok, err = self:compose()
    if not ok then return router.fail(self, err) end
    UIManager:setDirty(self, "ui")
end

local function arrived(state)
    local item = state.items[#state.items]
    return item and item.status == "done"
end

--- The server's news: only a change of what is on the screen is drawn.
function SendPhoto:changed(state)
    if self.closed or not self.server then return end
    self.state = state
    if arrived(state) then
        if self.view ~= "done" then
            self.active = time.now()
            lock_style.set("photo")
            self:show("done")
        end
        return
    end
    if state.ended then
        self:halt()
        return self:show("ended")
    end
    if self.view ~= "ready" then return end
    local hint = self:hint()
    local locked = state.locked and not self.was_locked
    if hint == self.shown and not locked then return end
    self.active, self.was_locked = time.now(), state.locked
    local ok, err = self:compose()
    if not ok then return router.fail(self, err) end
    local function dirty(y, h)
        UIManager:setDirty(self, "ui", Geom:new{
            x = self.dimen.x, y = self.dimen.y + units.u(y), w = self.dimen.w, h = units.u(h) })
    end
    dirty(92, 28)
    if locked then dirty(568, 108) end
end

function SendPhoto:serve()
    local server, reason, no_address
    local ok = log.try("receive photo", function()
        server, reason, no_address = require("kandle/receive").start{
            accept = "photo",
            on_change = function(state)
                local fine, err = log.try("send photo", self.changed, self, state)
                if not fine then router.fail(self, err) end
            end,
        }
    end)
    if no_address and self.view ~= "failed" then return end -- watch() asks again
    if not ok or not server then
        self.reason = ok and reason or nil
        return self:show("failed")
    end
    self.server, self.state, self.was_locked = server, { items = {}, connected = false }, false
    self.awake:hold(true)
    self:show("ready")
end

function SendPhoto:retry()
    self:halt()
    self.view, self.waited = "wifi", 0
    self:rebuild()
    self:serve()
end

function SendPhoto:halt()
    if not self.server then return end
    self.server = nil
    log.try("receive stop", function() require("kandle/receive").stop() end)
    self.awake:hold(false)
end

--- Once a second: left alone too long, and whether Wi-Fi is there.
function SendPhoto:watch()
    if time.now() - self.active >= IDLE then return router.back(self) end
    self.awake:beat()
    if self.server then
        local state = require("kandle/receive").state()
        if state.ended or arrived(state) then self:changed(state) end
    end
    if self.link:connected() then
        self.lost = 0
        if not self.server and (self.view == "wifi" or self.view == "offline") then self:serve() end
    elseif self.server then
        self.lost = self.lost + 1
        if self.lost >= LOST then
            self:halt()
            if self.view ~= "done" then self:show("offline") else self:show("done") end
        end
    end
    if not self.server and self.view == "wifi" then
        self.waited = self.waited + 1
        if self.waited >= OFFLINE then self:show("offline") end
    end
    if not self.closed then UIManager:scheduleIn(1, self.tick) end
end

--- Over to the Wi-Fi screen. The server stops meanwhile: its address is the old network's.
function SendPhoto:networks()
    UIManager:unschedule(self.tick)
    self:halt()
    self.away = true
    if not router.open("wifi", { from = _("Back") }) then
        self.away = false
        UIManager:scheduleIn(1, self.tick)
    end
end

--- Back from it: a server again, at whatever the address is now.
function SendPhoto:onUncover()
    if not self.away then return end
    self.away, self.active, self.lost = false, time.now(), 0
    self.waited = radio.on() and 0 or OFFLINE
    self:show("wifi")
    UIManager:nextTick(self.tick)
end

function SendPhoto:shut()
    if self.closed then return end
    self.closed = true
    UIManager:unschedule(self.tick)
    self:halt()
    self.link:release(self.suspending)
end

function SendPhoto:onSuspend()
    self.suspending = true
    self:shut()
    self.slept = true
end

function SendPhoto:onResume()
    if self.slept then UIManager:nextTick(function() router.back(self) end) end
end

function SendPhoto:handleEvent(event)
    if event.handler == "onGesture" then self.active = time.now() end
    return Screen.handleEvent(self, event)
end

function SendPhoto:onLeave()
    self:shut()
    if self.code then self.code:free() end
end

function SendPhoto:init()
    self.active, self.waited, self.lost = time.now(), 0, 0
    self.state = { items = {}, connected = false }
    self.tick = function()
        local ok, err = log.try("send photo", self.watch, self)
        if not ok then router.fail(self, err) end
    end
    self.link, self.awake = wifi.take(), wifi.awake()
    Screen.init(self)
    if self.failed then return self:shut() end
    UIManager:nextTick(self.tick)
end

router.register("send_photo", function() return SendPhoto:new{} end)
