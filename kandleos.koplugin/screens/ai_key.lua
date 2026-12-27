--- The key from the phone (design AiKey), route "ai_key":
--- router.open("ai_key", { back = label, done = function(saved), stay_online = bool })
--- stay_online: a question is waiting for the key, so Wi-Fi turned on for this stays on once it is saved.
--- As Add books: Wi-Fi on, then kandle/receive serves a page the phone opens from the QR code, or by typing
--- the address and the code. `done` is called once, when the screen is left by Back, Done or time.
local UIManager = require("ui/uimanager")
local Geom = require("ui/geometry")
local time = require("ui/time")
local Screen = require("kandle/ui/screen")
local Sheet = require("kandle/ui/sheet")
local Text = require("kandle/ui/text")
local key = require("kandle/ui/key")
local rule = require("kandle/ui/rule")
local qr = require("kandle/ui/qr")
local screen_head = require("kandle/ui/screen_head")
local overlay = require("kandle/ui/reader_overlay")
local router = require("kandle/router")
local log = require("kandle/log")
local theme = require("kandle/theme")
local units = require("kandle/units")
local wifi = require("kandle/update_wifi")
local radio = require("kandle/wifi")
local _ = require("kandle/gettext")

local IDLE = time.s(10 * 60)
local OFFLINE, LOST = 20, 5 -- seconds: waiting for Wi-Fi; without it before the server is given up
local QR = 261 -- units: the room for the code
local M, CW = 48, 504

local function has_key()
    local ok, saved = log.try("key", function() return require("kandle/ai/store").key() end)
    return ok and saved ~= nil
end

-- The question before a key goes, as the other confirm sheets ask ----------------------------------------

local REMOVE_HEIGHT = 244 -- its edge falls between the address and the words over the code

local Remove = Sheet:extend{ dock = "bottom", flash = true }

function Remove:build(canvas)
    local x, w, top = theme.size.margin, theme.size.content, self.edge
    canvas:add(x, top + 24, Text:new{ text = _("Remove the key?"), family = "serif", size = 30, weight = 500,
                                      italic = true, lh = 48, width = w })
    canvas:add(x, top + 88, Text:new{ text = _("Explain, Translate and Ask need one to work."),
                                      family = "serif", size = 19, lh = 28, width = w, lines = 2 })
    local y = canvas.h - Sheet.KEY_GAP - 56
    canvas:add(x, y, key{ id = "yes", label = _("Remove"), w = 244, h = 56, size = 19, on_tap = function()
        self:close()
        self.on_yes()
    end })
    canvas:add(x + 260, y, key{ id = "cancel", label = _("Cancel"), w = 244, h = 56, size = 19, primary = true,
                                on_tap = function() self:close() end })
end

router.register("ai_key_remove", function(params)
    local Screen_ = require("device").screen
    units.init(Screen_:getWidth(), Screen_:getHeight())
    return Remove:new{ on_yes = params.on_yes, edge = Screen_:getHeight() / units.scale() - REMOVE_HEIGHT }
end)

-- The screen --------------------------------------------------------------------------------------------

local Key = Screen:extend{ view = "wifi" }

local function centred(canvas, y, words, o)
    o = o or {}
    local text = Text:new{
        text = words, family = o.family or "serif", size = o.size or 19, weight = o.weight, italic = o.italic,
        lh = o.lh or 28, lines = o.lines or 1, width = o.w or CW, align = "center",
    }
    canvas:add(M + (CW - (o.w or CW)) / 2, y, text)
    return text:lineCount() * text.lh
end

--- A heading, a sentence and at most one key.
function Key:say(canvas, title, message, id, label, on_tap)
    local y = 264
    y = y + centred(canvas, y, title, { size = 30, weight = 500, italic = true, lh = 48, lines = 2 }) + 12
    if message then y = y + centred(canvas, y, message, { w = 456, lines = 4 }) end
    if id then
        canvas:add(144, y + 32, key{ id = id, label = label, w = 312, h = 56, size = 19, primary = true,
                                     on_tap = on_tap })
    end
end

function Key:ready(canvas)
    local at = self.server
    centred(canvas, 88, _("Point your phone\226\128\153s camera at this code,"))
    centred(canvas, 116, _("then paste your key on the page that opens."))
    if not self.code or self.code.url ~= at.url then
        if self.code then self.code:free() end
        self.code = qr(at.url)
    end
    -- The code is drawn in whole pixels per square, so it may be a little smaller than its place.
    local side = self.code:getSize().w / units.scale()
    canvas:add(300 - side / 2, 164 + QR / 2 - side / 2, self.code)

    local label = { family = "sans", size = 17, weight = 600, lh = 22 }
    canvas:add(M, 456, rule(CW))
    centred(canvas, 476, _("Or type this address on your phone"), label)
    centred(canvas, 502, at.address, { family = "sans", size = 36, weight = 600, lh = 44 })
    -- After too many wrong guesses the code is dead; the QR code still works.
    if self.locked then
        centred(canvas, 592, _("Too many wrong codes. Leave and come back for a new one."), { w = 408, lines = 3 })
    else
        centred(canvas, 566, _("Then enter this code"), label)
        local digits, total = {}, -14
        for digit in tostring(at.code):gmatch(".") do
            local text = Text:new{ text = digit, size = 56, weight = 600, lh = 68 }
            digits[#digits + 1] = { text = text, w = text.natural / units.scale() }
            total = total + digits[#digits].w + 14
        end
        local x = 300 - total / 2
        for _i, digit in ipairs(digits) do
            canvas:add(x, 592, digit.text)
            x = x + digit.w + 14
        end
    end
    canvas:add(M, 712, Text:new{
        text = _("The key stays on this Kindle, in its own file. Send it over a Wi-Fi network you trust."),
        family = "serif", size = 19, lh = 28, width = CW, lines = 3,
    })
end

function Key:build(canvas)
    local ok, name = log.try("ai name", function() return require("kandle/ai").name() end)
    name = ok and name or "Claude"
    screen_head(canvas, (_("%1 key"):gsub("%%1", function() return name end)),
                { back = self.back, on_back = function() self:leave() end })
    local view = self.view
    if view ~= "done" and has_key() then
        canvas:add(M + CW - 132, 11, key{ id = "remove_key", label = _("Remove key"), w = 132, on_tap = function()
            router.open("ai_key_remove", { on_yes = function() self:remove() end })
        end })
    end
    if view == "wifi" then
        self:say(canvas, _("Turning on Wi-Fi"), _("Networks saved on this Kindle connect by themselves."))
    elseif view == "offline" then
        local listed = router.registered("wifi")
        self:say(canvas, _("Not connected"),
                 radio.on() and _("No saved Wi-Fi network is in reach.") or _("Wi-Fi is off."),
                 listed and "choose_network", _("Choose a network"), function() self:networks() end)
    elseif view == "failed" then
        self:say(canvas, _("Cannot receive a key"), self.reason, "retry", _("Try again"), function() self:retry() end)
    elseif view == "ended" then
        self:say(canvas, _("Receiving has stopped"), nil, "retry", _("Try again"), function() self:retry() end)
    elseif view == "done" then
        self:say(canvas, _("Key saved"), nil, "done", _("Done"), function() self:leave() end)
    else
        self:ready(canvas)
    end
end

function Key:show(view)
    if view ~= self.view then
        self.view = view
        return self:rebuild()
    end
    local ok, err = self:compose()
    if not ok then return router.fail(self, err) end
    UIManager:setDirty(self, "ui")
end

function Key:leave()
    if self.closed then return end
    router.closeSheets()
    router.back(self)
    if self.done then log.try("key done", self.done, self.saved == true) end
end

function Key:remove()
    log.try("remove key", function() require("kandle/ai/store").removeKey() end)
    -- Still there: the screen stays, with its key to try again.
    if has_key() then return self:rebuild() end
    self.saved = false
    self:leave()
end

--- The server's news: the key is in, the code is dead, or the server is gone.
function Key:changed(state)
    if self.closed or not self.server then return end
    if state.saved then
        self.saved, self.active = true, time.now()
        self:halt()
        router.closeSheets()
        return self:show("done")
    end
    if state.ended then
        self:halt()
        return self:show("ended")
    end
    if state.locked and not self.locked then
        self.locked = true
        if self.view ~= "ready" then return end
        local ok, err = self:compose()
        if not ok then return router.fail(self, err) end
        UIManager:setDirty(self, "ui", Geom:new{
            x = self.dimen.x, y = self.dimen.y + units.u(560), w = self.dimen.w, h = units.u(120) })
    end
end

function Key:serve()
    local server, reason, no_address
    local ok = log.try("receive key", function()
        server, reason, no_address = require("kandle/receive").start{
            accept = "key",
            on_change = function(state)
                local fine, err = log.try("key screen", self.changed, self, state)
                if not fine then router.fail(self, err) end
            end,
        }
    end)
    if no_address and self.view ~= "failed" then return end -- watch() asks again
    if not ok or not server then
        self.reason = ok and reason or nil
        return self:show("failed")
    end
    self.server, self.locked = server, false
    self.awake:hold(true)
    self:show("ready")
end

function Key:retry()
    self:halt()
    self.view, self.waited = "wifi", 0
    self:rebuild()
    self:serve()
end

function Key:halt()
    if not self.server then return end
    self.server = nil
    log.try("receive stop", function() require("kandle/receive").stop() end)
    self.awake:hold(false)
end

--- Once a second: left alone too long, and whether Wi-Fi is there.
function Key:watch()
    if time.now() - self.active >= IDLE then return self:leave() end
    self.awake:beat()
    if self.server then
        local state = require("kandle/receive").state()
        if state.ended or state.saved then self:changed(state) end
    end
    if self.view ~= "done" then
        if self.link:connected() then
            self.lost = 0
            if not self.server and (self.view == "wifi" or self.view == "offline") then self:serve() end
        elseif self.server then
            self.lost = self.lost + 1
            if self.lost >= LOST then
                self:halt()
                self:show("offline")
            end
        end
        if not self.server and self.view == "wifi" then
            self.waited = self.waited + 1
            if self.waited >= OFFLINE then self:show("offline") end
        end
    end
    if not self.closed then UIManager:scheduleIn(1, self.tick) end
end

--- Over to the Wi-Fi screen. The server stops meanwhile: its address is the old network's.
function Key:networks()
    UIManager:unschedule(self.tick)
    self:halt()
    self.away = true
    if not router.open("wifi", { from = _("Back") }) then
        self.away = false
        UIManager:scheduleIn(1, self.tick)
    end
end

--- Back from it: a server again, at whatever the address is now.
function Key:onUncover()
    if not self.away then return end
    self.away, self.active, self.lost = false, time.now(), 0
    self.waited = radio.on() and 0 or OFFLINE
    self:show("wifi")
    UIManager:nextTick(self.tick)
end

function Key:shut()
    if self.closed then return end
    self.closed = true
    UIManager:unschedule(self.tick)
    self:halt()
    if self.saved and self.stay_online then radio.chose() end -- release() then leaves Wi-Fi as it is
    self.link:release(self.suspending)
end

--- Asleep the server stops; awake again, the screen is left.
function Key:onSuspend()
    if self.closed then return end
    self.suspending, self.slept = true, true
    UIManager:unschedule(self.tick)
    self:halt()
    self.link:release(true)
end

function Key:onResume()
    if self.slept then UIManager:nextTick(function() self:leave() end) end
end

function Key:handleEvent(event)
    if event.handler == "onGesture" then self.active = time.now() end
    return Screen.handleEvent(self, event)
end

function Key:onLeave()
    self:shut()
    if self.code then self.code:free() end
end

function Key:init()
    self.active, self.waited, self.lost = time.now(), 0, 0
    self.tick = function()
        local ok, err = log.try("key screen", self.watch, self)
        if not ok then router.fail(self, err) end
    end
    self.link, self.awake = wifi.take(), wifi.awake()
    Screen.init(self)
    if self.failed then return self:shut() end
    UIManager:nextTick(self.tick)
end

router.register("ai_key", function(params)
    overlay.upright()
    return Key:new{ back = params.back, done = params.done, stay_online = params.stay_online }
end)
