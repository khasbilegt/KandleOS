--- Software update, two routes of one screen. "software_update": the version there is, a newer one on GitHub,
--- its changes, and the keys to look and to download. "update_computer": Wi-Fi on, then kandle/update waits for
--- the computer to send one. What runs, runs only while this screen is up and the Kindle is awake.
local UIManager = require("ui/uimanager")
local Geom = require("ui/geometry")
local time = require("ui/time")
local Screen = require("kandle/ui/screen")
local Text = require("kandle/ui/text")
local key = require("kandle/ui/key")
local rule = require("kandle/ui/rule")
local leader_row = require("kandle/ui/leader_row")
local pieces = require("kandle/ui/release_notes")
local screen_head = require("kandle/ui/screen_head")
local router = require("kandle/router")
local log = require("kandle/log")
local theme = require("kandle/theme")
local units = require("kandle/units")
local releases = require("kandle/releases")
local update = require("kandle/update")
local wifi = require("kandle/update_wifi")
local radio = require("kandle/wifi")
local _ = require("kandle/gettext")

local IDLE = time.s(10 * 60) -- no touch and nothing coming: turn back
local OFFLINE = 20           -- seconds of waiting for Wi-Fi before saying that there is none
local LOST = 5               -- seconds without Wi-Fi before the receiver is given up
local BUSY = { receiving = true, downloading = true, checking = true, copying = true }
local ROW = 52
local NOTES_LINES = 9        -- of a newer version's changes; all of them are in What's new

local function said(text, value) return (text:gsub("%%1", function() return tostring(value) end)) end

--- The sentences of the design: Piazzolla 19/28.
local function sentence(text, lines)
    return Text:new{ text = text, family = "serif", size = 19, lh = 28, width = theme.size.content, lines = lines or 1 }
end

local function centred(text, size, lh)
    return Text:new{ text = text, size = size, weight = 600, lh = lh, width = theme.size.content, align = "center" }
end

--- `computer`: the route "update_computer". `task`: what is done once Wi-Fi is there: "serve", "look" or "get".
local SoftwareUpdate = Screen:extend{ view = "wifi" }

--- A part of the page that can change by itself: `what` is compared, y and h is what gets updated.
function SoftwareUpdate:part(name, what, y, h)
    self.parts[name] = { what = what, y = y, h = h }
end

--- What there is, the newer version with its changes, and what else can be done here.
function SoftwareUpdate:home(canvas, main_key)
    local m, w = theme.size.margin, theme.size.content
    local installed, newer = update.installed(), releases.newer()
    self.newer = newer
    local y = 140
    if newer then
        local size = (newer.update or newer.full).size
        canvas:add(m, 96, pieces.title(said(_("KandleOS %1 is ready"), newer.version),
            said(_("%1 MB"), math.max(1, math.floor(size / 1e6 + 0.5)))).widget)
        -- With its build: the newer one may have the same version.
        canvas:add(m, y, sentence(said(_("You have %1."), ("%s (%d)"):format(installed.version, installed.build))))
        y = y + 44
        local lines = 0
        for _i, note in ipairs(newer.notes) do
            local piece = pieces.note(note, 3)
            lines = lines + piece.h / 28
            if lines > NOTES_LINES then break end
            canvas:add(m, y, piece.widget)
            y = y + piece.h + piece.gap
        end
        y = y + 18
        main_key("download", _("Download and install"), y, function() self:begin("get") end, true)
    else
        canvas:add(m, 96, pieces.title("KandleOS " .. (installed.build == 0 and _("development") or installed.version),
            installed.build == 0 and "" or said(_("Build %1"), ("%d"):format(installed.build))).widget)
        canvas:add(m, y, sentence(installed.build == 0 and _("You have a development version of KandleOS.")
            or releases.looked() and _("This is the newest version.") or _("KandleOS has not looked for a newer one yet.")))
        y = 192
        main_key("look", _("Look now"), y, function() self:begin("look") end)
    end
    y = y + 56 + 28
    canvas:add(m, y, rule(w))
    y = y + 12
    local function row(id, title, value, on_tap)
        canvas:add(m, y, leader_row{ id = id, title = title, value = value, h = ROW, on_tap = on_tap })
        y = y + ROW
    end
    row("daily", _("Look for updates"), releases.daily() and _("Every day") or _("Only when I ask"), function()
        releases.setDaily(not releases.daily())
        self:rebuild()
    end)
    row("whats_new", _("What’s new"), nil, function() router.open("whats_new") end)
    row("update_computer", _("Send from a computer"), nil, function() router.open("update_computer") end)
end

function SoftwareUpdate:build(canvas)
    local m, w = theme.size.margin, theme.size.content
    self.parts = {}
    screen_head(canvas, _("Software update"), { back = self.computer and _("Back") or _("Settings") })
    local function main_key(id, label, y, on_tap, primary)
        canvas:add(m, y, key{ id = id, label = label, w = w, h = 56, size = 19, primary = primary, on_tap = on_tap })
    end

    local installed = update.installed().version
    if self.view == "home" then
        return self:home(canvas, main_key)
    end
    canvas:add(m, 100, sentence(installed == "development" and _("You have a development version of KandleOS.")
        or said(_("You have KandleOS %1."), installed), 2))

    local view, now = self.view, self.now
    if view == "wifi" then
        canvas:add(m, 156, sentence(_("Turning on Wi-Fi.")))
    elseif view == "offline" then
        canvas:add(m, 156, sentence(radio.on() and _("No saved Wi-Fi network is in reach.") or _("Wi-Fi is off."), 2))
        if router.registered("wifi") then
            main_key("choose_network", _("Choose a network"), 228, function() self:networks() end, true)
        end
    elseif view == "looking" then
        canvas:add(m, 156, sentence(_("Looking for a newer version.")))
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
        local word = now.phase == "receiving" and _("Receiving")
            or now.phase == "downloading" and _("Downloading") or now.phase == "checking" and _("Checking")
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
        if self.computer then main_key("send_another", _("Send another"), 372, function() self:again() end) end
        canvas:add(m, self.computer and 448 or 376, Text:new{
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

--- Nothing runs any more: Wi-Fi as it was, and the Kindle may sleep.
function SoftwareUpdate:quiet()
    self.server, self.fetching = nil, nil
    self.awake:hold(false)
    if self.link then
        self.link:release(self.suspending)
        self.link = nil
    end
end

function SoftwareUpdate:changed(state)
    if self.closed or not (self.server or self.fetching) then return end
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

--- Wi-Fi is there: what it was turned on for.
function SoftwareUpdate:go()
    if self.task == "serve" then return self:serve() end
    self.fetching = true
    self.awake:hold(true)
    if self.task == "look" then
        self:show("looking")
        releases.look(function(ok, reason)
            if self.closed or self.view ~= "looking" then return end
            self.reason, self.final = reason, false
            self:quiet()
            self:show(ok and "home" or "failed")
        end)
        return
    end
    -- The one shown may be days old: asked again first. Another one, or none any more, is shown before anything
    -- is downloaded; without an answer, the one that is known will do.
    self.now = { phase = "downloading", percent = 0 }
    self:show("progress")
    local shown = self.newer
    releases.look(function()
        if self.closed or not self.fetching then return end
        local newer = releases.newer()
        if newer and newer.build == shown.build then return self:download(newer) end
        self:quiet()
        self:show("home")
    end)
end

function SoftwareUpdate:download(newer)
    local ok, going, reason = log.try("update", update.get, newer, { on_change = function(state)
        local fine, err = log.try("software update", self.changed, self, state)
        if not fine then router.fail(self, err) end
    end })
    if (not ok or not going) and self.fetching then
        self.reason, self.final = ok and reason or nil, false
        self:quiet()
        self:show("failed")
    end
end

--- "look" or "get", from a key.
function SoftwareUpdate:begin(task)
    self.task = task
    self:again()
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
    self.server, self.fetching = nil, nil
    log.try("update stop", update.stop)
    log.try("update stop", releases.cancel)
    self.awake:hold(false)
end

--- Once a second: left alone too long, and whether Wi-Fi is there.
function SoftwareUpdate:watch()
    if self.view == "home" then return UIManager:scheduleIn(1, self.tick) end
    local running = self.server or self.fetching
    local phase = running and self.now.phase
    local working = phase == "checking" or phase == "copying" or self.view == "ready"
    if not working and time.now() - self.active >= IDLE then return router.back(self) end
    self.awake:beat()
    -- Once the package is here, Wi-Fi no longer matters.
    if self.link and not working then
        if self.link:connected() then
            self.lost = 0
            if not running and self.view ~= "failed" and self.view ~= "home" then self:go() end
        elseif running then
            self.lost = self.lost + 1
            if self.lost >= LOST then
                self:halt()
                self:show("offline")
            end
        end
        -- Counted when connected too: without an IPv4 address there is still nothing to receive on.
        if not running and self.view == "wifi" then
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
    if self.task == "look" then return true end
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
        if self.closed or self.server or self.fetching or not self.link or not self.link:connected() then return end
        local ok, err = log.try("software update", self.go, self)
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
    -- Nothing runs, and the keys still work after waking.
    if self.view == "ready" or self.view == "home" then return end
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
    self.task = self.computer and "serve" or nil
    if self.version then
        self.view = "ready"
    elseif not self.computer then
        self.view = "home"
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
router.register("update_computer", function() return SoftwareUpdate:new{ computer = true } end)
