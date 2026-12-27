--- Software update: Wi-Fi on, then kandle/update waits for the computer to send the new version. The
--- receiver runs only while this screen is up and the Kindle is awake.
local UIManager = require("ui/uimanager")
local Geom = require("ui/geometry")
local time = require("ui/time")
local Screen = require("kandle/ui/screen")
local Text = require("kandle/ui/text")
local key = require("kandle/ui/key")
local rule = require("kandle/ui/rule")
local screen_head = require("kandle/ui/screen_head")
local router = require("kandle/router")
local log = require("kandle/log")
local theme = require("kandle/theme")
local units = require("kandle/units")
local update = require("kandle/update")
local wifi = require("kandle/update_wifi")
local radio = require("kandle/wifi")
local _ = require("kandle/gettext")

local IDLE = time.s(10 * 60) -- no touch and nothing coming: turn back
local OFFLINE = 20           -- seconds of waiting for Wi-Fi before saying that there is none
local LOST = 5               -- seconds without Wi-Fi before the receiver is given up
local BUSY = { receiving = true, checking = true, copying = true }

local function said(text, value) return (text:gsub("%%1", function() return tostring(value) end)) end

--- The sentences of the design: Piazzolla 19/28.
local function sentence(text, lines)
    return Text:new{ text = text, family = "serif", size = 19, lh = 28, width = theme.size.content, lines = lines or 1 }
end

local function centred(text, size, lh)
    return Text:new{ text = text, size = size, weight = 600, lh = lh, width = theme.size.content, align = "center" }
end

local SoftwareUpdate = Screen:extend{ view = "wifi" }

--- A part of the page that can change by itself: `what` is compared, y and h is what gets updated.
function SoftwareUpdate:part(name, what, y, h)
    self.parts[name] = { what = what, y = y, h = h }
end

function SoftwareUpdate:build(canvas)
    local m, w = theme.size.margin, theme.size.content
    self.parts = {}
    screen_head(canvas, _("Software update"), { back = _("Settings") })
    local installed = update.installed().version
    canvas:add(m, 100, sentence(installed == "development" and _("You have a development version of KandleOS.")
        or said(_("You have KandleOS %1."), installed), 2))

    local function main_key(id, label, y, on_tap, primary)
        canvas:add(m, y, key{ id = id, label = label, w = w, h = 56, size = 19, primary = primary, on_tap = on_tap })
    end

    local view, now = self.view, self.now
    if view == "wifi" then
        canvas:add(m, 156, sentence(_("Turning on Wi-Fi.")))
    elseif view == "offline" then
        canvas:add(m, 156, sentence(radio.on() and _("No saved Wi-Fi network is in reach.") or _("Wi-Fi is off."), 2))
        if router.registered("wifi") then
            main_key("choose_network", _("Choose a network"), 228, function() self:networks() end, true)
        end
    elseif view == "waiting" then
        canvas:add(m, 156, sentence(_("Send the update from your computer and keep this screen open."), 2))
        canvas:add(m, 236, rule(w))
        canvas:add(m, 260, centred(_("Address"), 17, 22))
        canvas:add(m, 292, centred(self.server.address, 36, 44))
        canvas:add(m, 364, centred(_("Code"), 17, 22))
        canvas:add(m, 394, centred((self.server.code:gsub("(.)", "%1 "):gsub(" $", "")), 56, 68))
        canvas:add(m, 486, rule(w))
        -- The computer has to be on the same one.
        if router.registered("wifi") then
            local name = radio.name()
            local words = name and said(_("Network: %1"), name) or _("Network in use")
            canvas:add(m, 502, Text:new{ text = words, family = "serif", size = 19, lh = 48, width = w - 148 })
            canvas:add(m + w - 132, 502, key{ id = "network", label = _("Change"), w = 132,
                                             on_tap = function() self:networks() end })
        end
    elseif view == "progress" then
        local word = now.phase == "receiving" and _("Receiving") or now.phase == "checking" and _("Checking")
            or _("Copying")
        -- In tens: a line that changes seldom.
        local percent = math.floor((now.percent or 0) / 10) * 10
        local line = percent > 0 and word .. " " .. percent .. "%" or word
        canvas:add(m, 156, sentence(line))
        canvas:add(m, 196, sentence(_("Keep this screen open.")))
        self:part("progress", line, 156, 28)
    elseif view == "ready" then
        canvas:add(m, 156, sentence(said(_("Version %1 is ready."), self.version), 2))
        main_key("restart_now", _("Restart now"), 228, function() self:restart() end, true)
        main_key("later", _("Later"), 300, function() router.back(self) end)
        -- A newer one may have been packed since: it takes this one's place.
        main_key("send_another", _("Send another"), 372, function() self:again() end)
        canvas:add(m, 448, Text:new{
            text = _("If the new version does not start, the one you have now comes back."),
            family = "serif", italic = true, size = 15, lh = 20, width = w, lines = 2, color = theme.color("soft"),
        })
    else
        canvas:add(m, 156, sentence(self.reason or _("The update stopped. Nothing changed."), 2))
        if not self.final then main_key("retry", _("Try again"), 228, function() self:again() end, true) end
    end
end

--- Redraws; the progress line alone when only it differs.
function SoftwareUpdate:show(view)
    if self.closed then return end
    local old, same = self.parts, view == self.view
    self.view = view
    if not same or view ~= "progress" then return self:rebuild() end
    local ok, err = self:compose()
    if not ok then return router.fail(self, err) end
    local part = self.parts.progress
    if not old.progress or old.progress.what ~= part.what then
        UIManager:setDirty(self, "ui", Geom:new{
            x = self.dimen.x, y = self.dimen.y + units.u(part.y), w = self.dimen.w, h = units.u(part.h) })
    end
end

--- The receiver is gone: Wi-Fi as it was, and the Kindle may sleep.
function SoftwareUpdate:quiet()
    self.server = nil
    self.awake:hold(false)
    if self.link then
        self.link:release(self.suspending)
        self.link = nil
    end
end

function SoftwareUpdate:changed(state)
    if self.closed or not self.server then return end
    self.now, self.active = state, time.now()
    if BUSY[state.phase] then
        self:show("progress")
    elseif state.phase == "ready" then
        self.version = state.version
        self:quiet()
        self:show("ready")
    elseif state.phase == "failed" or state.phase == "ended" then
        self.reason, self.final = state.reason, false
        self:quiet()
        self:show("failed")
    end
end

function SoftwareUpdate:serve()
    local server, reason, no_address
    local ok = log.try("update", function()
        server, reason, no_address = update.start{ on_change = function(state)
            local fine, err = log.try("software update", self.changed, self, state)
            if not fine then router.fail(self, err) end
        end }
    end)
    -- No IPv4 address yet: watch() asks again.
    if ok and no_address then return end
    if not ok or not server then
        self.reason, self.final = ok and reason or nil, false
        self:quiet()
        return self:show("failed")
    end
    self.server, self.now = server, { phase = "waiting" }
    self.awake:hold(true)
    self:show("waiting")
    -- The name may come after the code is up.
    local before = radio.name()
    radio.refresh(function()
        if self.closed or self.away or self.view ~= "waiting" or radio.name() == before then return end
        local ok, err = log.try("software update", self.rebuild, self)
        if not ok then router.fail(self, err) end
    end)
end

--- Over to the Wi-Fi screen. The receiver stops meanwhile: its address is the old network's.
function SoftwareUpdate:networks()
    UIManager:unschedule(self.tick)
    self:halt()
    self.away = true
    if not router.open("wifi", { from = _("Back") }) then
        self.away = false
        UIManager:scheduleIn(1, self.tick)
    end
end

--- Back from the Wi-Fi screen: a receiver again, at whatever the address is now.
function SoftwareUpdate:onUncover()
    if not self.away then return end
    self.away = false
    self.active, self.waited, self.lost = time.now(), radio.on() and 0 or OFFLINE, 0
    self:show("wifi")
    UIManager:nextTick(self.tick)
end

function SoftwareUpdate:halt()
    self.server = nil
    log.try("update stop", update.stop)
    self.awake:hold(false)
end

--- Once a second: left alone too long, and whether Wi-Fi is there.
function SoftwareUpdate:watch()
    local phase = self.server and self.now.phase
    local working = phase == "checking" or phase == "copying" or self.view == "ready"
    if not working and time.now() - self.active >= IDLE then return router.back(self) end
    self.awake:beat()
    -- Once the package is here, Wi-Fi no longer matters.
    if self.link and not working then
        if self.link:connected() then
            self.lost = 0
            if not self.server and self.view ~= "failed" then self:serve() end
        elseif self.server then
            self.lost = self.lost + 1
            if self.lost >= LOST then
                self:halt()
                self:show("offline")
            end
        end
        -- Counted when connected too: without an IPv4 address there is still nothing to receive on.
        if not self.server and self.view == "wifi" then
            self.waited = self.waited + 1
            if self.waited >= OFFLINE then self:show("offline") end
        end
    end
    if not self.closed then UIManager:scheduleIn(1, self.tick) end
end

function SoftwareUpdate:connect()
    self.waited, self.lost = 0, 0
    self.link = wifi.take()
end

--- Whether there is any point in turning Wi-Fi on. Sets what the failed page says if not.
function SoftwareUpdate:able()
    local can, reason, why = update.can()
    -- Only a release on trial passes by itself.
    if not can then self.reason, self.final = reason, why ~= "trial" end
    return can
end

function SoftwareUpdate:again()
    self.active = time.now()
    if not self:able() then
        self:quiet()
        return self:show("failed")
    end
    if not self.link then self:connect() end
    self:show("wifi")
    -- Not inside the tap: starting may take a moment.
    UIManager:nextTick(function()
        if self.closed or self.server or not self.link or not self.link:connected() then return end
        local ok, err = log.try("software update", self.serve, self)
        if not ok then router.fail(self, err) end
    end)
end

function SoftwareUpdate:restart()
    local ok, going = log.try("update restart", update.restart)
    if not ok or not going then
        self.reason, self.final = _("Could not restart. Nothing changed."), false
        self:show("failed")
    end
end

--- Receiver off and Wi-Fi as it was. Every way out of the screen ends here.
function SoftwareUpdate:shut()
    if self.closed then return end
    self.closed = true
    UIManager:unschedule(self.tick)
    self:halt()
    self:quiet()
end

function SoftwareUpdate:onSuspend()
    -- Ready: nothing runs, and the keys still work after waking.
    if self.view == "ready" then return end
    self.suspending = true
    self:shut()
    self.slept = true
end

function SoftwareUpdate:onResume()
    if self.slept then UIManager:nextTick(function() router.back(self) end) end
end

function SoftwareUpdate:handleEvent(event)
    if event.handler == "onGesture" then self.active = time.now() end
    return Screen.handleEvent(self, event)
end

function SoftwareUpdate:onLeave() self:shut() end

function SoftwareUpdate:init()
    self.active, self.awake, self.now = time.now(), wifi.awake(), { phase = "ended" }
    self.tick = function()
        local ok, err = log.try("software update", self.watch, self)
        if not ok then router.fail(self, err) end
    end
    self.version = update.pending()
    if self.version then
        self.view = "ready"
    elseif self:able() then
        self:connect()
    else
        self.view = "failed"
    end
    Screen.init(self)
    if self.failed then return self:shut() end
    UIManager:nextTick(self.tick)
end

router.register("software_update", function() return SoftwareUpdate:new{} end)
