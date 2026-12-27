--- Add books: Wi-Fi on, then kandle/receive serves a page the phone opens from the QR code, or by
--- typing the address and the code. The server runs only while this screen is up and the Kindle is awake.
local UIManager = require("ui/uimanager")
local Geom = require("ui/geometry")
local time = require("ui/time")
local Screen = require("kandle/ui/screen")
local Text = require("kandle/ui/text")
local Box = require("kandle/ui/box")
local key = require("kandle/ui/key")
local rule = require("kandle/ui/rule")
local qr = require("kandle/ui/qr")
local screen_head = require("kandle/ui/screen_head")
local library = require("kandle/library")
local router = require("kandle/router")
local log = require("kandle/log")
local theme = require("kandle/theme")
local units = require("kandle/units")
local wifi = require("kandle/update_wifi")
local radio = require("kandle/wifi")
local _ = require("kandle/gettext")

local IDLE = time.s(10 * 60) -- no touch and no upload: turn back
local UPDATE = time.s(2)     -- between two updates of the panel while books arrive
local OFFLINE = 20           -- seconds of waiting for Wi-Fi before saying that there is none
local LOST = 5               -- seconds without Wi-Fi before the server is given up
local QR = 261               -- units: the room for the code
local ROWS, ROW = 6, 72
local TAIL = 12              -- characters kept before the extension of a shortened name
local M, CW = 48, 504

local function locked() return _("Too many wrong codes. Leave and come back for a new one.") end

--- Where the screen was opened from, which is where Back goes.
local FROM = { home = "Home", library = "Library", settings = "Settings" }

local AddBooks = Screen:extend{ view = "wifi" }

--- A part of the page that can change by itself: `what` is compared, y and h is what gets updated.
function AddBooks:part(name, what, y, h)
    self.parts[name] = { what = what, y = y, h = h }
end

--- Centred text in the book voice unless told otherwise. Returns its height in units.
local function centred(canvas, y, words, o)
    o = o or {}
    local text = Text:new{
        text = words, family = o.family or "serif", size = o.size or 19, weight = o.weight, italic = o.italic,
        lh = o.lh or 28, lines = o.lines or 1, width = o.w or CW, align = "center",
    }
    canvas:add(M + (CW - (o.w or CW)) / 2, y, text)
    return text:lineCount() * text.lh
end

local function footnote(canvas, words)
    canvas:add(M, 700, rule(CW))
    canvas:add(M, 716, Text:new{ text = words, family = "serif", italic = true, size = 15, lh = 20, lines = 3,
                                 width = CW, color = theme.color("soft") })
end

local function main_key(canvas, y, id, label, on_tap)
    canvas:add(144, y, key{ id = id, label = label, w = 312, h = 56, size = 19, primary = true, on_tap = on_tap })
end

--- The network phone or computer has to be on, with the way to another.
function AddBooks:network(canvas, y)
    if not router.registered("wifi") then return "" end
    local name = radio.name()
    local words = name and (_("Network: %1"):gsub("%%1", function() return name end))
        or self.link:connected() and _("Network in use") or _("Not connected")
    canvas:add(M, y, Text:new{ text = words, family = "serif", size = 19, lh = 48, width = CW - 148 })
    canvas:add(M + CW - 132, y, key{ id = "network", label = _("Change"), w = 132,
                                     on_tap = function() self:networks() end })
    return words
end

--- A state with no code to show: a heading, a sentence and at most one key.
function AddBooks:say(canvas, title, message, id, label, on_tap)
    local y = 264
    y = y + centred(canvas, y, title, { size = 30, weight = 500, italic = true, lh = 48, lines = 2 }) + 12
    if message then y = y + centred(canvas, y, message, { w = 456, lines = 4 }) end
    if id then main_key(canvas, y + 32, id, label, on_tap) end
end

--- After the server ended by itself, or could not start.
function AddBooks:retry()
    self.stopped = false
    self:serve(true)
end

function AddBooks:ready(canvas)
    local at = self.server
    local hint = self.state.connected and _("Your phone is connected.")
        or _("Point your phone\226\128\153s camera at this code.")
    centred(canvas, 92, hint)
    self:part("hint", hint, 92, 28)
    if not self.code or self.code.url ~= at.url then
        if self.code then self.code:free() end
        self.code = qr(at.url)
    end
    -- The code is drawn in whole pixels per square, so it may be a little smaller than its place.
    local side = self.code:getSize().w / units.scale()
    canvas:add(300 - side / 2, 144 + QR / 2 - side / 2, self.code)

    local label = { family = "sans", size = 17, weight = 600, lh = 22 }
    canvas:add(M, 444, rule(CW))
    centred(canvas, 468, _("Or type this address on your phone"), label)
    centred(canvas, 500, at.address, { family = "sans", size = 36, weight = 600, lh = 44 })
    -- After too many wrong guesses the code is dead; the QR code still works.
    if self.state.locked then
        centred(canvas, 592, locked(), { w = 408, lines = 3 })
    else
        centred(canvas, 572, _("Then enter this code"), label)
        local digits, total = {}, -14
        for digit in tostring(at.code):gmatch(".") do
            local text = Text:new{ text = digit, size = 56, weight = 600, lh = 68 }
            digits[#digits + 1] = { text = text, w = text.natural / units.scale() }
            total = total + digits[#digits].w + 14
        end
        local x = 300 - total / 2
        for _i, digit in ipairs(digits) do
            canvas:add(x, 602, digit.text)
            x = x + digit.w + 14
        end
    end
    self:part("code", tostring(self.state.locked), 568, 108)
    self:part("network", self:network(canvas, 676), 676, 48)
    canvas:add(M, 732, rule(CW))
    canvas:add(M, 744, Text:new{ text = _("Use the same network on both, and only one you trust: the phone page is not encrypted."),
        family = "serif", italic = true, size = 15, lh = 20, lines = 2, width = CW, color = theme.color("soft") })
end

--- `name` as it fits `width` units on a row: cut in the middle, so that a volume number, " (2)" and the
--- extension stay.
local function shorten(name, width)
    local function fits(words)
        local text = Text:new{ text = words, family = "serif", size = 19, lh = 28 }
        local yes = text.natural <= units.u(width)
        text:free()
        return yes
    end
    if fits(name) then return name end
    local at = name:lower():find("%.fb2%.zip$") or name:lower():find("%.[^%.]*$") or #name + 1
    local chars = {}
    for char in name:sub(1, at - 1):gmatch("[%z\1-\127\194-\244][\128-\191]*") do chars[#chars + 1] = char end
    local tail = "\226\128\166" .. table.concat(chars, "", math.max(1, #chars - TAIL + 1)) .. name:sub(at)
    local low, high = 0, math.max(0, #chars - TAIL)
    while low < high do
        local middle = math.ceil((low + high) / 2)
        if fits(table.concat(chars, "", 1, middle) .. tail) then low = middle else high = middle - 1 end
    end
    return table.concat(chars, "", 1, low) .. tail
end

--- One book: its name and how it went, then the progress or the reason.
local function row(canvas, y, item)
    local status, reason, percent = _("Added"), nil, nil
    if item.status == "failed" then
        status, reason = _("Not added"), item.reason
    elseif item.status ~= "done" then
        percent = item.percent and math.floor(item.percent)
        status = percent and percent .. "%" or _("Receiving")
    end
    local top = (reason or percent) and y + 10 or y + 22 -- alone, the line is centred between the rules
    local right = Text:new{ text = status, size = 17, lh = 28 }
    local right_w = right.natural / units.scale()
    local name = shorten(item.name, CW - right_w - 16)
    canvas:add(M, top, Text:new{ text = name, family = "serif", size = 19, lh = 28,
                                    width = CW - right_w - 16 })
    canvas:add(M + CW - right_w, top, right)
    if reason then
        canvas:add(M, y + 40, Text:new{ text = reason, size = 15, lh = 20, width = CW, color = theme.color("soft") })
    elseif percent then
        canvas:add(M, y + 50, Box:new{ w = CW, h = 4, fill = theme.color("sel") })
        if percent > 0 then
            canvas:add(M, y + 50, Box:new{ w = CW * math.min(percent, 100) / 100, h = 4, fill = theme.color("ink") })
        end
    end
    canvas:add(M, y + ROW - 1, rule(CW))
    return table.concat({ name, status, reason or "" }, "\n")
end

--- The books to show: those that failed or are still coming, then the newest of the rest, as they arrived.
local function picked(items)
    local pick, count = {}, 0
    for _pass, any in ipairs({ false, true }) do
        for i = #items, 1, -1 do
            if count < ROWS and not pick[i] and (any or items[i].status ~= "done") then
                pick[i], count = true, count + 1
            end
        end
    end
    local shown = {}
    for i, item in ipairs(items) do
        if pick[i] then shown[#shown + 1] = item end
    end
    return shown
end

function AddBooks:list(canvas)
    local items = self.state.items
    local receiving, failed = false, 0
    for _i, item in ipairs(items) do
        if item.status == "receiving" then receiving = true end
        if item.status == "failed" then failed = failed + 1 end
    end
    local title = receiving and _("Receiving") or failed == 0 and _("Added")
        or failed == #items and _("Not added") or _("Some were not added")
    centred(canvas, 92, title, { size = 30, weight = 500, italic = true, lh = 48 })
    self:part("title", title, 92, 48)
    canvas:add(M, 155, rule(CW))
    local shown = picked(items)
    for i, item in ipairs(shown) do
        local y = 156 + (i - 1) * ROW
        self:part("row" .. i - 1, row(canvas, y, item), y, ROW)
    end
    local earlier = #items > #shown and (_("and %1 more"):gsub("%%1", #items - #shown)) or ""
    local label = { family = "sans", size = 17, lh = 22 }
    centred(canvas, 600, earlier, label)
    self:part("earlier", earlier, 600, 22)
    local more
    if self.stopped then
        more = _("Receiving has stopped.")
        centred(canvas, 632, more)
        main_key(canvas, 724, "retry", _("Try again"), function() self:retry() end)
    else
        local at = self.server
        more = self.state.locked and locked()
            or (_("To send more: %1, code %2. This closes when you leave.")
                :gsub("%%1", at.address):gsub("%%2", at.code))
        footnote(canvas, more)
    end
    local network = self:network(canvas, self.stopped and 668 or 640)
    self:part("more", more .. "\n" .. network, 622, 178)
end

function AddBooks:build(canvas)
    self.parts = {}
    screen_head(canvas, _("Add books"), { back = _(self.from), on_back = function() router.back(self) end })

    local view = self.view
    if view == "wifi" then
        self:say(canvas, _("Turning on Wi-Fi"), _("Networks saved on this Kindle connect by themselves."))
    elseif view == "offline" then
        local listed = router.registered("wifi")
        self:say(canvas, _("Not connected"), radio.on() and _("No saved Wi-Fi network is in reach.") or _("Wi-Fi is off."),
            listed and "choose_network", _("Choose a network"), function() self:networks() end)
    elseif view == "failed" then
        self:say(canvas, _("Cannot receive books"), self.reason, "retry", _("Try again"), function() self:retry() end)
        self:part("why", self.reason or "", 264, 260)
    elseif view == "ended" then
        self:say(canvas, _("Receiving has stopped"), nil, "retry", _("Try again"), function() self:retry() end)
    elseif view == "ready" then
        self:ready(canvas)
    else
        self:list(canvas)
    end
end

--- Redraws, and updates only the parts that differ unless the whole view is another.
function AddBooks:show(view)
    local old, same = self.parts, view == self.view
    self.view = view
    if not same then return self:rebuild() end
    local ok, err = self:compose()
    if not ok then return router.fail(self, err) end
    local new = self.parts
    local function dirty(part)
        UIManager:setDirty(self, "ui", Geom:new{
            x = self.dimen.x, y = self.dimen.y + units.u(part.y), w = self.dimen.w, h = units.u(part.h) })
    end
    for name, part in pairs(new) do
        if not old[name] or old[name].what ~= part.what then dirty(part) end
    end
    for name, part in pairs(old) do
        if not new[name] then dirty(part) end
    end
end

local function signature(state)
    local out = { tostring(state.connected), tostring(state.locked) }
    for _i, item in ipairs(state.items) do
        out[#out + 1] = table.concat({ item.name, item.status, math.floor(item.percent or 0) }, "\0")
    end
    return table.concat(out, "\n")
end

--- What this visit's earlier servers received, then `items`: a new server starts with none.
function AddBooks:with_earlier(items)
    local all = {}
    for _i, item in ipairs(self.earlier) do all[#all + 1] = item end
    for _i, item in ipairs(items) do all[#all + 1] = item end
    return all
end

--- The server is gone by itself: its code leads nowhere, so say so.
function AddBooks:over(state)
    self.state, self.stopped, self.active = state, true, time.now()
    self:halt()
    for _i, item in ipairs(state.items) do
        if item.status == "done" then self.arrived = true end
    end
    self:show(#self.state.items > 0 and "list" or "ended")
end

--- The server's news. It may come many times a second; the panel hears at most every UPDATE.
function AddBooks:changed(state)
    if self.closed or not self.server then return end
    if state.ended then return self:over(state) end
    state.items = self:with_earlier(state.items)
    local what = signature(state)
    if what == self.signature then return end
    self.signature, self.state, self.active = what, state, time.now()
    for _i, item in ipairs(state.items) do
        if item.status == "done" then self.arrived = true end
    end
    if self.waiting then return end
    self.waiting = true
    local wait = math.max(0, time.to_number((self.updated or 0) + UPDATE - time.now()))
    UIManager:scheduleIn(wait, self.update)
end

--- `asked`: "Try again" was tapped, so the answer is shown even without an address.
function AddBooks:serve(asked)
    local server, reason, no_address
    local ok = log.try("receive", function()
        server, reason, no_address = require("kandle/receive").start{
            dir = library.booksDir(),
            on_change = function(state)
                local fine, err = log.try("add books", self.changed, self, state)
                if not fine then router.fail(self, err) end
            end,
        }
    end)
    -- No IPv4 address yet, though KOReader counts an IPv6 one: watch() asks again, and the page stays
    -- unless it already says that it failed.
    self.no_address = no_address
    if no_address and not asked and self.view ~= "failed" then return end
    if not ok or not server then
        self.reason = ok and reason or nil
        return self:show("failed")
    end
    self:askName()
    self.server, self.state, self.signature = server, { items = self:with_earlier({}), connected = false }, nil
    self.stopped = false
    self.awake:hold(true)
    self:show(#self.state.items > 0 and "list" or "ready")
end

--- The name may come after the code is up.
function AddBooks:askName()
    local before = radio.name()
    radio.refresh(function()
        if self.closed or self.away or radio.name() == before then return end
        if self.view == "ready" or self.view == "list" then
            local ok, err = log.try("add books", self.show, self, self.view)
            if not ok then router.fail(self, err) end
        end
    end)
end

--- Over to the Wi-Fi screen. The server stops meanwhile: its address is the old network's.
function AddBooks:networks()
    UIManager:unschedule(self.tick)
    self:halt()
    self.away = true
    if not router.open("wifi", { from = _("Add books") }) then
        self.away = false
        UIManager:scheduleIn(1, self.tick)
    end
end

--- Back from the Wi-Fi screen: a server again, at whatever the address is now.
function AddBooks:onUncover()
    if not self.away then return end
    self.away, self.stopped = false, false
    self.active, self.waited, self.lost = time.now(), radio.on() and 0 or OFFLINE, 0
    self:show("wifi")
    UIManager:nextTick(self.tick)
end

function AddBooks:halt()
    if not self.server then return end
    self.server = nil
    UIManager:unschedule(self.update)
    self.waiting = false
    log.try("receive stop", function()
        local receive = require("kandle/receive")
        receive.stop()
        -- What arrived since the last poll is only known now.
        local items = receive.state().items
        for _i, item in ipairs(items) do
            if item.status == "done" then self.arrived = true end
        end
        self.earlier = self:with_earlier(items)
        self.state.items = self.earlier
    end)
    self.awake:hold(false)
end

--- Once a second: left alone too long, and whether Wi-Fi is there.
function AddBooks:watch()
    if time.now() - self.active >= IDLE then return router.back(self) end
    self.awake:beat()
    if self.server then
        local state = require("kandle/receive").state()
        if state.ended then self:over(state) end
    end
    if self.link:connected() then
        self.lost = 0
        if not self.server and not self.stopped and (self.view ~= "failed" or self.no_address) then self:serve() end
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
    if not self.closed then UIManager:scheduleIn(1, self.tick) end
end

--- Server off and Wi-Fi as it was. Every way out of the screen ends here.
function AddBooks:shut()
    if self.closed then return end
    self.closed = true
    UIManager:unschedule(self.tick)
    self:halt()
    self.link:release(self.suspending)
end

function AddBooks:onSuspend()
    self.suspending = true
    self:shut()
    self.slept = true
end

function AddBooks:onResume()
    if self.slept then UIManager:nextTick(function() router.back(self) end) end
end

function AddBooks:handleEvent(event)
    if event.handler == "onGesture" then self.active = time.now() end
    return Screen.handleEvent(self, event)
end

function AddBooks:onLeave()
    self:shut()
    if self.code then self.code:free() end
    if not self.arrived then return end
    -- What is under us scanned before the books came; router.back has it redraw.
    library.refresh()
end

function AddBooks:init()
    self.active, self.waited, self.lost = time.now(), 0, 0
    self.earlier = {}
    -- We are not on the stack yet: the top of it is who opened us.
    local under = router.current()
    self.from = under and FROM[under.kandle_screen] or "Back"
    self.tick = function()
        local ok, err = log.try("add books", self.watch, self)
        if not ok then router.fail(self, err) end
    end
    self.update = function()
        self.waiting, self.updated = false, time.now()
        local ok, err = log.try("add books", self.show, self, #self.state.items > 0 and "list" or "ready")
        if not ok then router.fail(self, err) end
    end
    self.link, self.awake = wifi.take(), wifi.awake()
    Screen.init(self)
    if self.failed then return self:shut() end
    UIManager:nextTick(self.tick)
end

router.register("add_books", function() return AddBooks:new{} end)
