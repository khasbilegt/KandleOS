--- Wi-Fi: On or Off, the network in use, the networks found, and joining one. All talk with the Kindle is
--- kandle/wifi.lua's, in another process, so nothing here waits.
local UIManager = require("ui/uimanager")
local Screen = require("kandle/ui/screen")
local Canvas = require("kandle/ui/canvas")
local Tap = require("kandle/ui/tap")
local Text = require("kandle/ui/text")
local Box = require("kandle/ui/box")
local TextField = require("kandle/ui/text_field")
local fields = require("kandle/ui/fields")
local key = require("kandle/ui/key")
local rule = require("kandle/ui/rule")
local pager = require("kandle/ui/pager")
local choice_bar = require("kandle/ui/choice_bar")
local screen_head = require("kandle/ui/screen_head")
local router = require("kandle/router")
local log = require("kandle/log")
local time = require("ui/time")
local theme = require("kandle/theme")
local units = require("kandle/units")
local wifi = require("kandle/wifi")
local _ = require("kandle/gettext")

local M, CW = 48, 504
local ROWS, ROW = 7, 56
local CHECK = 4    -- seconds between two looks at the network in use
local SETTLE = 12  -- seconds Wi-Fi is given to come or go after a choice
local AGAIN = 3    -- more searches that found nothing while the radio is waking

local function said(text, value) return (text:gsub("%%1", function() return value end)) end

local function enterprise(net)
    local kind = (net.key_mgmt or ""):upper()
    return kind:find("EAP") ~= nil or kind:find("8021X") ~= nil
end

--- Whether it says it wants a password in a way we know.
local function secured_network(net)
    local kind = (net.key_mgmt or ""):upper()
    return kind:find("WPA") ~= nil or kind:find("PSK") ~= nil or kind:find("SAE") ~= nil or kind:find("WEP") ~= nil
end

local function open_network(net)
    local kind = (net.key_mgmt or ""):upper()
    return net.key_mgmt ~= nil and (kind == "" or kind:find("NONE") ~= nil or kind:find("OPEN") ~= nil)
end

--- One row per name, strongest first, then the saved ones that were not found. The one in use is left out.
local function merged(found, saved, current)
    local by_name, list, is_saved = {}, {}, {}
    for _i, p in ipairs(saved or {}) do is_saved[p.essid] = p end
    for _i, n in ipairs(found or {}) do
        local level = 0
        if n.signal and n.signal_max and n.signal_max > 0 then level = n.signal / n.signal_max end
        local net = by_name[n.essid]
        if not net then
            net = { essid = n.essid, level = level, key_mgmt = n.key_mgmt, netid = n.netid, found = true }
            by_name[n.essid] = net
            list[#list + 1] = net
        elseif level > net.level then
            net.level, net.key_mgmt = level, n.key_mgmt
        end
        local profile = is_saved[n.essid]
        if profile then
            net.saved, net.netid = true, profile.netid
        elseif n.known == "yes" then
            net.saved = true
        end
    end
    table.sort(list, function(a, b)
        if a.level ~= b.level then return a.level > b.level end
        return a.essid < b.essid
    end)
    for _i, p in ipairs(saved or {}) do
        if not by_name[p.essid] then
            local net = { essid = p.essid, netid = p.netid, saved = true, secured = p.secured }
            by_name[p.essid] = net
            list[#list + 1] = net
        end
    end
    if current then
        for i = #list, 1, -1 do
            if list[i].essid == current then table.remove(list, i) end
        end
    end
    return list, by_name
end

--- Four bars, as many filled as the signal is strong.
local function bars(tap, x, y, level)
    local filled = math.max(1, math.ceil(level * 4 - 0.001))
    for i = 1, 4 do
        local h = i <= filled and 2 + i * 4 or 2
        tap:add(x + (i - 1) * 6, y + 18 - h, Box:new{ w = 4, h = h, fill = theme.color("ink") })
    end
end

local function lock(tap, x, y)
    tap:add(x + 2, y, Box:new{ w = 10, h = 12, radius = 5, border = 2, border_color = theme.color("ink"),
                               fill = theme.color("paper") })
    tap:add(x, y + 8, Box:new{ w = 14, h = 11, fill = theme.color("ink") })
end

local function line(canvas, y, words, o)
    o = o or {}
    local text = Text:new{
        text = words, family = o.family or "serif", size = o.size or 19, weight = o.weight, italic = o.italic,
        lh = o.lh or 28, width = o.w or CW, lines = o.lines or 1, align = o.align,
        color = o.color and theme.color(o.color),
    }
    canvas:add(o.x or M, y, text)
    return text:lineCount() * text.lh
end

local function big_key(canvas, y, id, label, on_tap, primary)
    canvas:add(M, y, key{ id = id, label = label, w = CW, h = 56, size = 19, primary = primary, on_tap = on_tap })
end

local WifiScreen = Screen:extend{ view = "list", page = 1 }

--- One network: its name, what is known of it, the lock and the signal. `more` opens what can be done
--- with a saved one.
function WifiScreen:row(canvas, y, id, net, on_tap, more)
    local w = more and CW - 56 or CW
    local tap = Tap:new{ id = id, label = wifi.clean(net.essid), w = w, h = ROW, on_tap = on_tap }
    local right = w
    if net.level then
        right = right - 22
        bars(tap, right, (ROW - 18) / 2, net.level)
        right = right - 12
    end
    if net.found and not open_network(net) then
        right = right - 14
        lock(tap, right, (ROW - 19) / 2)
        right = right - 12
    end
    local word = net.found and enterprise(net) and _("Needs a user name")
        or not net.in_use and net.saved and (net.found and _("Saved") or _("Saved, not found"))
    if word then
        local text = Text:new{ text = word, size = 15, lh = 20, color = theme.color("soft") }
        local width = text.natural / units.scale()
        tap:add(right - width, (ROW - 20) / 2, text)
        right = right - width - 12
    end
    tap:add(0, (ROW - 28) / 2, Text:new{ text = wifi.clean(net.essid), family = "serif", size = 21, lh = 28, width = right })
    canvas:add(M, y, tap)
    if more then
        canvas:add(M + CW - 48, y + 4, key{ id = "more_" .. id, label = _("Options"), w = 48, h = 48,
                                            lead = "open", icon_only = true, on_tap = more })
    end
    canvas:add(M, y + ROW - 1, rule(CW))
end

function WifiScreen:list_view(canvas)
    canvas:add(M, 88, choice_bar{
        id = "wifi_power", w = CW, on = self.on and 1 or 2,
        cells = { { label = _("On"), id = "wifi_on" }, { label = _("Off"), id = "wifi_off" } },
        on_pick = function(i) self:power(i == 1) end,
    })
    if not self.on then
        line(canvas, 176, _("Wi-Fi is off."))
        return
    end
    local label = { family = "sans", size = 17, weight = 600, lh = 22 }
    line(canvas, 160, _("In use"), label)
    local current = self.current
    if current then
        local net = self.by_name[current] or { essid = current }
        net = { essid = current, level = net.level, found = net.found, key_mgmt = net.key_mgmt, saved = true,
                in_use = true }
        local options = function() self:choose(current) end
        self:row(canvas, 186, "current", net, options, options)
    else
        local words = wifi.connected() and _("Connected. The network\226\128\153s name is not known.")
            or _("Not connected.")
        line(canvas, 200, words)
        canvas:add(M, 186 + ROW - 1, rule(CW))
    end

    line(canvas, 256, _("Networks"), { family = "sans", size = 17, weight = 600, lh = 22, w = 240 })
    local note = self.notice or (self.searching and _("Searching"))
    if note then
        line(canvas, 256, note, { x = M + 200, w = CW - 200, family = "sans", size = 17, lh = 22,
                                  align = "right" })
    end
    local list = self.list
    local pages = math.max(1, math.ceil(#list / ROWS))
    self.page = math.max(1, math.min(self.page, pages))
    for i = 1, ROWS do
        local net = list[(self.page - 1) * ROWS + i]
        if not net then break end
        self:row(canvas, 282 + (i - 1) * ROW, "net_" .. i, net, function() self:pick(net) end,
                 net.saved and function() self:choose(net.essid) end)
    end
    if not self.searching then
        local below = 282 + math.min(#list, ROWS) * ROW + 12
        if self.failed_search then
            line(canvas, below, _("The Kindle did not answer. Try Search again."), { lines = 2 })
        elseif self.listed == 0 and below < 620 then
            local words = wifi.connected() and _("No other networks were listed.") or _("No networks found.")
            line(canvas, below, words, { lines = 2 })
        end
    end
    if pages > 1 then
        canvas:add(M, 680, pager{ page = self.page, pages = pages, on_page = function(n)
            self.page = n
            self:rebuild()
        end })
    end
    canvas:add(M, 736, key{ id = "search_again", label = _("Search again"), w = 244, h = 48,
                            on_tap = function() self:search() end })
    canvas:add(M + 260, 736, key{ id = "other_network", label = _("Other network"), w = 244, h = 48,
                                  on_tap = function() self:show("other") end })
end

--- The name and password fields are made once and start on the English keys. A password is hidden until Show.
function WifiScreen:field(name, id, hint, secret)
    local field = self[name]
    if not field then
        field = TextField:new{ window = self, id = id, w = CW, hint = hint, secret = secret,
                               on_enter = function() self:submit() end,
                               -- A complaint about what was typed goes as soon as it is typed at again.
                               on_change = function()
                                   if self.notice and self[name] then
                                       self.notice = nil
                                       self:rebuild()
                                   end
                               end }
        field.input.is_password_type = true -- English keys first, for the name too
        field.input.kandle_action = _("Join")
        -- One keyboard at a time: the other field's would stay up and take what is typed.
        local show = field.showKeyboard
        field.showKeyboard = function(this)
            for other in pairs(self.kandle_fields) do
                if other ~= this then other:hideKeyboard() end
            end
            show(this)
        end
        self[name] = field
    end
    return field
end

function WifiScreen:password_view(canvas)
    line(canvas, 92, wifi.clean(self.target.essid), { size = 30, weight = 500, italic = true, lh = 48, align = "center" })
    line(canvas, 156, _("Password"), { family = "sans", size = 17, weight = 600, lh = 22 })
    -- One password field for each view: each keeps its own hint.
    self.pass = self:field("pass_secured", "wifi_password", _("Password"), true)
    canvas:add(M, 184, self.pass)
    if self.notice then line(canvas, 248, self.notice, { size = 17, lh = 24, lines = 2 }) end
    big_key(canvas, 304, "join", _("Join"), function() self:submit() end, true)
end

function WifiScreen:other_view(canvas)
    local label = { family = "sans", size = 17, weight = 600, lh = 22 }
    line(canvas, 92, _("Network name"), label)
    canvas:add(M, 120, self:field("name", "wifi_name", _("Exactly as the router has it")))
    line(canvas, 192, _("Password"), label)
    self.pass = self:field("pass_other", "wifi_password", _("Empty for an open network"), true)
    canvas:add(M, 220, self.pass)
    if self.notice then line(canvas, 284, self.notice, { size = 17, lh = 24, lines = 2 }) end
    big_key(canvas, 340, "join", _("Join"), function() self:submit() end, true)
end

--- A state about one network: a heading, its name, a sentence and keys.
function WifiScreen:state_view(canvas, title, name, message, keys)
    local y = 200
    y = y + line(canvas, y, title, { size = 30, weight = 500, italic = true, lh = 48, align = "center", lines = 2 })
    if name then y = y + 8 + line(canvas, y + 8, wifi.clean(name), { size = 21, align = "center" }) end
    if message then
        y = y + 16 + line(canvas, y + 16, message, { x = 72, w = 456, align = "center", lines = 4 })
    end
    y = y + 40
    for i, k in ipairs(keys) do
        big_key(canvas, y + (i - 1) * 72, k[1], k[2], k[3], i == 1 and not k.plain)
    end
end

function WifiScreen:build(canvas)
    local view = self.view
    screen_head(canvas, _("Wi-Fi"), {
        back = view ~= "list" and _("Networks") or self.from,
        on_back = function() self:go_back() end,
    })
    if view == "list" then
        self:list_view(canvas)
    elseif view == "password" then
        self:password_view(canvas)
    elseif view == "other" then
        self:other_view(canvas)
    elseif view == "connecting" then
        self:state_view(canvas, _("Connecting"), self.target.essid, _("This can take half a minute."), {})
    elseif view == "connected" then
        self:state_view(canvas, _("Connected"), self.target.essid, nil,
            { { "done", _("Done"), function() router.back(self) end } })
    elseif view == "failed" then
        local keys = {}
        if self.retype then
            keys[#keys + 1] = { "retype", _("Enter the password"), function() self:show("password") end }
        elseif self.again then
            keys[#keys + 1] = { "try_again", _("Try again"), function() self:join(self.again) end }
        end
        if self.hidden_failed and self.target.hidden then
            keys[#keys + 1] = { "try_again", _("Try again"), function() self:show("other") end }
        end
        keys[#keys + 1] = { "to_list", _("Back to networks"), function() self:show("list") end, plain = true }
        self:state_view(canvas, _("Not connected"), self.target.essid, self.reason, keys)
    elseif view == "saved" then
        local net = self.target
        local keys = {}
        if net.essid ~= self.current then
            keys[#keys + 1] = { "connect", _("Connect"), function() self:join{ net = net } end }
        end
        -- Not for the one in use: wifid would say "connected" whatever was typed.
        if net.essid ~= self.current and not (net.found and (open_network(net) or enterprise(net))) then
            keys[#keys + 1] = { "new_password", _("Enter the password again"), function()
                self.retyping = true
                self:show("password")
            end, plain = true }
        end
        keys[#keys + 1] = { "forget", _("Forget this network"), function() self:forget(net) end, plain = true }
        self:state_view(canvas, wifi.clean(net.essid), nil,
            net.essid == self.current and _("This network is in use.") or _("Saved on this Kindle."), keys)
    end
end

function WifiScreen:show(view)
    if self.closed then return end
    fields.hide(self)
    if view ~= self.view then
        self.notice = nil
        if view == "list" then self.retyping = nil end
        -- Hidden, it would go unseen to the next network picked.
        for _, name in ipairs({ "pass_secured", "pass_other" }) do
            local field = self[name]
            if field then
                field:reveal(false)
                if field:getText() ~= "" then field:setText("") end
            end
        end
        router.settle() -- a double tap must not press what the new view has there
    end
    self.view = view
    self:rebuild()
    local field = view == "password" and self.pass or view == "other" and self.name
    if field then
        UIManager:nextTick(function()
            if not self.closed and self.view == view and router.current() == self then field:showKeyboard() end
        end)
    end
end

function WifiScreen:go_back()
    if self.view == "list" then return router.back(self) end
    if self.view == "connecting" then self:stop("job") end
    if self.pass then self.pass:setText("") end
    self:show("list")
    self:check()
end

function WifiScreen:stop(name)
    if self[name] then
        self[name]:leave()
        self[name] = nil
    end
end

--- What the last search and the last look give the list.
function WifiScreen:sort()
    self.list, self.by_name = merged(self.found, self.saved, self.current)
    local others = 0
    for _i, net in ipairs(self.list) do
        if net.found then others = others + 1 end
    end
    self.listed = others
end

function WifiScreen:search(tries)
    if not self.on or not wifi.available() then return end
    self:stop("scanning")
    self.searching, self.failed_search, self.notice = true, false, nil
    if self.view == "list" then self:rebuild() end
    local job
    job = wifi.run("scan", nil, function(answer)
        if self.closed or self.scanning ~= job then return end
        self.scanning = nil
        if answer then
            self.saved = answer.saved or self.saved
            if answer.list and #answer.list > 0 then self.found = answer.list end
            self.current = answer.current and answer.cm == "CONNECTED" and answer.current.essid or nil
            -- A radio just woken finds nothing at first.
            local left = tries or AGAIN
            if not (answer.list and #answer.list > 0) and not self.current and left > 0 then
                self.later = function() self:search(left - 1) end
                UIManager:scheduleIn(3, self.later)
                self:sort()
                return
            end
        end
        self.searching, self.failed_search = false, not answer or (not answer.list and not answer.saved)
        self:sort()
        if self.view == "list" then self:rebuild() end
    end)
    self.scanning = job
end

--- A look at the network in use; redraws only when it is another.
function WifiScreen:check(first)
    -- Also while Off: wifid may have been the one to say so, and only asking it hears otherwise.
    if not wifi.available() or self.looking or self.scanning then return end
    local job
    job = wifi.run("status", nil, function(answer)
        if self.looking ~= job then return end
        self.looking = nil
        if self.closed or not answer or not (self.on or first) then return end
        if first and self.on and answer.enabled == 0 then
            -- The interface is there, the radio is not.
            self.on, self.searching = false, false
            self:stop("scanning")
            UIManager:unschedule(self.later)
            return self.view == "list" and self:rebuild()
        end
        local current = answer.current and answer.cm == "CONNECTED" and answer.current.essid or nil
        if current == self.current then return end
        self.current = current
        self:sort()
        if self.view == "list" then self:rebuild() end
    end)
    self.looking = job
end

function WifiScreen:power(on)
    if on == self.on then return end
    self:stop("scanning")
    self:stop("looking")
    UIManager:unschedule(self.later)
    wifi.chose()
    self.on, self.chosen = on, time.now()
    self.searching, self.failed_search, self.notice = on, false, nil
    self.found, self.saved, self.current = {}, {}, nil
    self:sort()
    self:rebuild()
    wifi.power(on, function(ok)
        if self.closed or self.on ~= on then return end
        if not ok then
            self.chosen, self.on, self.searching = nil, wifi.on(), false
            self.notice = _("Wi-Fi did not answer.")
            if self.view == "list" then self:rebuild() end
        elseif on then
            self:search()
        end
    end)
end

--- A saved network, or the one in use: what can be done with it.
function WifiScreen:choose(essid)
    local net = self.by_name[essid] or { essid = essid }
    self.target = net
    self:show("saved")
end

function WifiScreen:pick(net)
    self.target = net
    if net.found and enterprise(net) then
        self.reason, self.retype, self.again =
            _("This network needs a user name, which KandleOS cannot enter."), false, nil
        return self:show("failed")
    end
    if net.saved then return self:join{ net = net } end
    if open_network(net) then return self:join{ net = net, open = true } end
    self:show("password")
end

function WifiScreen:submit()
    local net, password = self.target, self.pass and self.pass:getText() or ""
    if self.view == "other" then
        local name = self.name:getText()
        if name == "" then
            self.notice = _("Enter the network\226\128\153s name.")
            return self:show("other")
        end
        net = { essid = name, hidden = true, saved = self.by_name[name] and self.by_name[name].saved }
        self.target = net
    elseif self.view ~= "password" then
        return
    end
    if net.essid == self.current then
        self.notice = _("This network is already in use.")
        return self:show(self.view)
    end
    -- Empty is an open network by name, and in the list where what it wants is nothing we know.
    local open = password == "" and (self.view == "other" or not secured_network(net))
    -- WPA takes 8 to 63 characters; anything else cannot be right.
    local wpa = (net.key_mgmt or ""):upper():find("WPA") or self.view == "other"
    if not open and (password == "" or (wpa and #password < 8)) then
        self.notice = _("A password has at least 8 characters.")
        return self:show(self.view)
    end
    self.pass:setText("")
    self:join{ net = net, password = not open and password or nil, open = open }
end

local function reason_for(why, net, typed)
    if why == "password" then
        return typed and _("The password did not work.")
            or _("The saved password did not work.")
    elseif why == "reach" then
        return net.hidden and _("The network was not found. Check its name and that the router is near.")
            or _("The network is out of reach.")
    elseif why == "stayed" then
        return typed and _("Could not join, so the earlier network stays. Check the password.")
            or _("Could not join, so the earlier network stays.")
    elseif why == "join" then
        return _("Could not join. Check the password and that the router is near.")
    end
    return _("The network did not answer.")
end

--- `o`: { net, password, open }.
function WifiScreen:join(o)
    local net = o.net
    self:stop("job")
    self:stop("scanning")
    self:stop("looking")
    UIManager:unschedule(self.later)
    self.searching = false
    self.target, self.again, self.retype = net, nil, false
    self:show("connecting")
    local typed = o.password ~= nil
    local secured = typed or (not o.open and not (net.found and open_network(net)))
    local job
    job = wifi.run("join", { essid = net.essid, password = o.password, open = o.open, saved = net.saved or false,
                             secured = secured }, function(answer)
        if self.closed or self.job ~= job then return end
        self.job = nil
        if answer and answer.ok then
            self.current = net.essid
            net.saved = true
            wifi.joined(net.essid)
            self:sort()
            self:show("connected")
            local after = wifi.after
            wifi.after = nil
            if after then UIManager:nextTick(function() log.try("after wifi", after) end) end
            return
        end
        local why = answer and answer.why or "noanswer"
        self.reason = reason_for(why, net, typed)
        -- Nothing secret is kept to try again with: a new password is typed again.
        self.retype = secured and not net.hidden
            and (typed or why == "password" or why == "join" or why == "stayed")
        self.again = not typed and not net.hidden and { net = net, open = o.open } or nil
        self.hidden_failed = net.hidden
        self:show("failed")
    end)
    self.job = job
end

function WifiScreen:forget(net)
    self:stop("job")
    self:stop("looking")
    self:stop("scanning")
    self:show("list")
    self.notice = _("Forgetting")
    self:rebuild()
    local job
    job = wifi.run("forget", { essid = net.essid, netid = net.netid }, function(answer)
        if self.closed or self.job ~= job then return end
        self.job = nil
        if answer and answer.ok then
            if self.current == net.essid then self.current = nil end
            for i = #self.saved, 1, -1 do
                if self.saved[i].essid == net.essid then table.remove(self.saved, i) end
            end
            for _i, n in ipairs(self.found) do
                if n.essid == net.essid then n.known = nil end
            end
            self:sort()
            self:search()
        else
            self.notice = _("Could not forget it.")
            if self.view == "list" then self:rebuild() end
        end
    end)
    self.job = job
end

function WifiScreen:onPage(step)
    if self.view ~= "list" or not self.on then return end
    local page = math.max(1, math.min(math.ceil(#self.list / ROWS), self.page + step))
    if page == self.page then return end
    self.page = page
    self:rebuild()
end

--- Every few seconds: the radio and the network in use may change by themselves.
function WifiScreen:watch()
    local on = wifi.on()
    local settling = self.chosen and time.now() - self.chosen < time.s(SETTLE)
    if on == self.on then
        self.chosen = nil
    elseif not settling and not self.job then
        self.on, self.chosen = on, nil
        if on then
            self:search()
        else
            self.current, self.found, self.searching = nil, {}, false
            self:sort()
        end
        if self.view == "list" then self:rebuild() end
    end
    if self.view == "list" and not self.job then self:check() end
    UIManager:scheduleIn(CHECK, self.tick)
end

function WifiScreen:quiet()
    self:stop("job")
    self:stop("scanning")
    self:stop("looking")
    UIManager:unschedule(self.tick)
    UIManager:unschedule(self.later)
    self.searching = false
end

function WifiScreen:onSuspend()
    self:quiet()
    if self.pass then self.pass:setText("") end
    self.slept = true
end

function WifiScreen:onResume()
    if not self.slept then return end
    self.slept = false
    fields.hide(self)
    self.view, self.notice, self.on = "list", nil, wifi.on()
    self:rebuild()
    -- wifid needs a moment after a wake.
    self.later = function() self:search() end
    UIManager:scheduleIn(2, self.later)
    UIManager:scheduleIn(CHECK, self.tick)
end

function WifiScreen:onLeave()
    self.closed = true
    self:quiet()
    wifi.after = nil
end

function WifiScreen:init()
    self.from = self.params and self.params.from or _("Back")
    self.on = wifi.on()
    self.found, self.saved = {}, {}
    self.current = wifi.current()
    self:sort()
    self.tick = function()
        local ok, err = log.try("wifi screen", self.watch, self)
        if not ok then router.fail(self, err) end
    end
    self.later = function() end
    self.searching = self.on
    Screen.init(self)
    if self.failed then return end
    UIManager:nextTick(function()
        if self.closed then return end
        log.try("wifi look", self.check, self, true)
        log.try("wifi search", self.search, self)
        UIManager:scheduleIn(CHECK, self.tick)
    end)
end

if wifi.available() then
    router.register("wifi", function(params)
        local from = params.from
        if not from then
            local under = router.current()
            local names = { home = _("Home"), library = _("Library"), settings = _("Settings") }
            from = under and names[under.kandle_screen] or _("Back")
        end
        return WifiScreen:new{ params = { from = from } }
    end)
end
