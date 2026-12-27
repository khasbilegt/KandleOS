--- Explain, Translate and Ask over a book: a small "Asking" sheet, then, once, a sheet the size of the
--- answer or of the message that there is none. It docks away from the selection.
--- Under an answer that looked something up, a key to what it used (screens/reader_ai_sources.lua).
--- params: session, kind ("explain" | "translate" | "ask"), question, history (the sheet's earlier turns),
--- back() -> bool (where Cancel goes), done = { text, used, places, sources, page, paged } (an answer had
--- already, shown again as it was).
--- session (features/selection.lua): reader, boxes, text, word, before, after, title, author, save(note),
--- closed(), bar() -> bool, mark() (draws the selection again after the page was measured), search(query)
--- (the pages read so far, for the service; nil for a document that cannot be searched).
local UIManager = require("ui/uimanager")
local Device = require("device")
local Geom = require("ui/geometry")
local Sheet = require("kandle/ui/sheet")
local TextSheet = require("kandle/ui/text_sheet")
local overlay = require("kandle/ui/reader_overlay")
local Text = require("kandle/ui/text")
local key = require("kandle/ui/key")
local pager = require("kandle/ui/pager")
local textutil = require("kandle/textutil")
local router = require("kandle/router")
local log = require("kandle/log")
local theme = require("kandle/theme")
local units = require("kandle/units")
local _ = require("kandle/gettext")

local CW, LINE, INDENT = TextSheet.CW, TextSheet.LINE, TextSheet.INDENT
local WIFI_WAIT = 30   -- seconds to connect after "Turn on Wi-Fi"
local ELLIPSIS = "\226\128\166"

-- Looked up when used: a file of the AI layer that is broken must not stop the start.
local function service() return require("kandle/ai") end
local function store() return require("kandle/ai/store") end
local function radio() return require("kandle/wifi") end

local function said(words, value) return (words:gsub("%%1", function() return value end)) end

local function counted(n, one, many)
    return n == 1 and one or said(many, tostring(n))
end

--- "Title (host), Title (host)": the service asks that the sources stay with the text.
local function named(sources)
    local list = {}
    for i, source in ipairs(sources) do
        local title = tostring(source.title or ""):gsub("%s+", " "):match("^ ?(.-) ?$")
        local host = tostring(source.host or "")
        if title == "" then
            list[i] = host
        else
            list[i] = host == "" and title or title .. " (" .. host .. ")"
        end
    end
    return table.concat(list, ", ")
end

local function action_of(kind)
    return kind == "translate" and _("Translate") or kind == "ask" and _("Ask") or _("Explain")
end

--- The sentence and the key of an answer that is not to be had. run: what the key does.
local function message(reason, kind)
    local name, action = service().name(), action_of(kind)
    if reason == "no_wifi" then
        if radio().on() then
            return _("Not connected to Wi-Fi."), { id = "ai_wifi", label = _("Wi-Fi"), run = "network" }
        end
        return said(_("Wi-Fi is off. %1 needs it."), action),
            { id = "ai_wifi_on", label = _("Turn on Wi-Fi"), run = "turn_on" }
    elseif reason == "no_key" then
        return _("Explain, Translate and Ask need a key from an AI service. You add it once, from your phone."),
            { id = "ai_add_key", label = _("Add a key"), lead = "add", run = "key" }
    elseif reason == "bad_key" then
        return said(_("%1 did not accept your key. It may be mistyped, removed or out of credit."), name),
            { id = "ai_change_key", label = _("Change key"), run = "key" }
    elseif reason == "no_credit" then
        return said(_("Your %1 account has no credit left."), name)
    elseif reason == "refused" then
        return said(_("%1 would not answer this."), name)
    end
    local again = { id = "ai_again", label = _("Try again"), run = "again" }
    if reason == "busy" then return said(_("%1 is busy. Try again in a minute."), name), again end
    if reason == "insecure" then
        return said(_("The connection to %1 could not be checked, so nothing was sent."), name), again
    end
    return said(_("%1 did not answer."), name), again
end

local Answer = TextSheet:extend{ view = "wait", page = 1 }

function Answer:paginate(answer)
    local paragraphs = self.paragraphs((answer:gsub("%*%*", "")))
    -- A word translated: its equivalents first, in bold, then what it says here (AiWordTranslate).
    local gloss = self.params.kind == "translate" and self.params.session.word and #paragraphs > 1
        and textutil.length(paragraphs[1]) <= 60
    local all = {}
    for n, text in ipairs(paragraphs) do
        all[n] = { text = text, weight = gloss and n == 1 and 700 or 400, indent = (gloss or n == 1) and 0 or INDENT }
    end
    return self:pages_of(all, self.per_page)
end

--- Units a paged answer takes, with so many lines on a page.
local function paged_height(lines) return 76 + lines * LINE + 56 + TextSheet.KEYS end

--- What the foot says of the last answer, and the key to what it used: words, label, the route it opens.
function Answer:looked_up()
    local places, sources = self.places or {}, self.sources or {}
    -- While it arrives, and should it break off, all that is known is that the web was searched.
    local web = #sources > 0 or (self.used and self.used.web) or (self.streaming and self.web)
    local words = said(web and _("%1. Searched the web.") or _("%1. Uses nothing past this page."), service().name())
    if self.streaming then return words end
    if #sources > 0 then
        return words, counted(#places + #sources, _("1 source"), _("%1 sources")), "reader_ai_sources"
    elseif #places > 0 then
        return words, counted(#places, _("1 page"), _("%1 pages")), "reader_ai_places"
    end
    return words
end

--- Forgets what was looked up, before a question is asked (again).
function Answer:forget()
    self.status, self.web, self.used, self.places, self.sources = nil, nil, nil, nil, nil
end

--- Units from the sheet's first to its keys' last, and the gap under them.
function Answer:needed()
    local body
    if self.view == "wait" then return 76 + LINE + 24 end
    if self.view == "message" then
        body = #self.words * LINE
    elseif self.paged or #self.pages > 1 then
        return paged_height(self.per_page)
    else
        local key_to = select(2, self:looked_up())
        body = #self.pages[1] * LINE + (key_to and 56 or 32)
    end
    return 76 + body + TextSheet.KEYS
end

function Answer:failure(reason)
    self.view, self.reason, self.pages, self.streaming = "message", reason, nil, false
    local words
    words, self.act = message(reason, self.params.kind)
    self.words = textutil.wrap(words, self.measure(400), CW)
end

function Answer:init()
    local session = self.params.session
    self.reader = session.reader
    self:place(session.reader, session.boxes)
    self.per_page = self:lines_that_fit(paged_height)
    session.mark()
    local done = self.params.done
    if done then
        self.view, self.text, self.paged = "answer", done.text, done.paged
        self.used, self.places, self.sources = done.used, done.places, done.sources
        self.pages = self:paginate(self.text)
        self.page = math.max(1, math.min(done.page or 1, #self.pages))
    else
        local ok, ready = log.try("ai ready", function() return service().ready() end)
        if ok and not ready then self:failure("no_key") end
    end
    self.edge = self:ground(self:needed())
    Sheet.init(self)
end

function Answer:onShow()
    Sheet.onShow(self)
    if self.view == "wait" then self:request() end
end

--- Awake while a question is out: no standby, and powerd's sleep timer starts again (the power button
--- still sleeps).
function Answer:hold(on)
    if on == (self.awake ~= nil) then return end
    if on then
        UIManager:preventStandby()
        self.awake = {}
        log.try("ai awake", function()
            local awake = require("kandle/update_wifi").awake()
            awake:hold(true)
            self.awake = awake
        end)
    else
        local awake = self.awake
        self.awake = nil
        UIManager:allowStandby()
        if awake.hold then log.try("ai awake", awake.hold, awake, false) end
    end
end

--- Nothing asked before may be heard of any more.
function Answer:stop()
    self.token = nil
    if self.job then
        local job = self.job
        self.job = nil
        log.try("ai cancel", job.cancel, job)
    end
    if self.poll then
        UIManager:unschedule(self.poll)
        self.poll = nil
    end
    self:hold(false)
end

function Answer:request()
    self:stop()
    self:forget()
    local token = {}
    self.token = token
    self:hold(true)
    local params, session = self.params, self.params.session
    local ok, job = pcall(function()
        return service().ask{
            kind = params.kind, text = session.text, before = session.before, after = session.after,
            title = session.title, author = session.author, question = params.question,
            history = params.history or {}, search = session.search,
            on_status = function(what, fresh)
                if self.token == token then self:guarded("ai status", self.searching, what, fresh) end
            end,
            on_text = function(so_far)
                if self.token == token then self:guarded("ai text", self.progress, so_far) end
            end,
            on_done = function(result)
                if self.token ~= token then return end
                self.job = nil
                self:stop()
                self:guarded("ai answer", self.answered, result)
            end,
        }
    end)
    if ok then
        self.job = job
    else
        log.warn("ai ask failed")
        self:stop()
        self:failure("no_answer")
        self:show()
    end
end

function Answer:show() self:resize(self:needed()) end

--- A search has started, of the "book" or the "web". fresh: what was told so far is taken back.
function Answer:searching(what, fresh)
    local was, web = self.status, self.web
    self.status = what
    if what == "web" then self.web = true end
    if fresh and self.streaming then
        self.view, self.streaming, self.paged, self.pages, self.text, self.page = "wait", false, nil, nil, nil, 1
        return self:show()
    end
    if self.view == "wait" and was ~= what and self:compose() then
        -- With a question the first search changes the heading too.
        UIManager:setDirty(self, "ui", not was and self.params.question and self.dimen or self.body_area)
    elseif self.view == "answer" and self.streaming and self.web and not web and self:compose() then
        UIManager:setDirty(self, "ui", self.foot_area) -- it no longer says that nothing past the page is used
    end
end

--- The answer so far. The sheet opens when its first page is full; after that the pages only add up.
function Answer:progress(so_far)
    local pages = self:paginate(so_far)
    if self.view == "wait" then
        if #pages < 2 then return end
        self.view, self.streaming, self.text, self.pages, self.page = "answer", true, so_far, pages, 1
        -- Its size from here on, however the whole answer comes out.
        self.paged = true
        return self:show()
    end
    if not self.streaming then return end
    local count, shown = #self.pages, self.pages[self.page]
    self.text, self.pages = so_far, pages
    local now = pages[self.page]
    local body = not now or #now ~= #shown or now[#now].text ~= shown[#shown].text
    if #pages == count and not body then return end
    self.page = math.min(self.page, #pages)
    if not self:compose() then return end
    if body then UIManager:setDirty(self, "ui", self.body_area) end
    if #pages ~= count then UIManager:setDirty(self, "ui", self.foot_area) end
end

function Answer:answered(result)
    local answer, cut = result and result.ok and result.text, result and result.cut
    -- Broken off while being read: what came stays, as a cut answer does. A refusal takes it back.
    if not answer and self.streaming and result and result.reason ~= "refused" then
        answer, cut = self.text, true
    end
    if answer and not answer:find("%S") then answer = nil end
    if answer and cut then answer = answer:gsub("[ \n%.,;:]+$", "") .. ELLIPSIS end
    local pages = answer and self:paginate(answer)
    -- Nothing that can be drawn is no answer.
    if not (pages and #pages > 0) then
        self:failure(result and result.reason or "no_answer")
        return self:show()
    end
    local paged = self.streaming
    if result.ok then
        self.used, self.places, self.sources = result.used, result.places, result.sources
    else
        self.used, self.places, self.sources = { web = self.web }, nil, nil
    end
    self.view, self.streaming, self.text, self.pages = "answer", false, answer, pages
    self.page = paged and math.min(self.page, #pages) or 1
    self:show()
end

--- Another try, from the small sheet.
function Answer:again()
    self:stop()
    self:forget()
    self.view, self.page, self.pages, self.streaming, self.paged = "wait", 1, nil, false, nil
    self:show()
    self:request()
end

function Answer:turn_on()
    local wifi = radio()
    self:stop()
    self:forget()
    self.view, self.paged = "wait", nil
    self:show()
    self:hold(true)
    wifi.chose()
    wifi.power(true)
    local left = WIFI_WAIT
    self.poll = function()
        if wifi.connected() then return self:guarded("ai wifi", self.request) end
        left = left - 1
        if left > 0 then return UIManager:scheduleIn(1, self.poll) end
        self:stop()
        self:guarded("ai wifi", function()
            self:failure("no_wifi")
            self:show()
        end)
    end
    UIManager:scheduleIn(1, self.poll)
end

--- Closes this sheet with the selection left as it is, for what comes next.
function Answer:leave()
    self.handover = true
    self:close()
end

function Answer:go_back()
    local back, session = self.params.back, self.params.session
    self:leave()
    local ok, there = log.try("ai back", back or session.bar)
    if not (ok and there) then session.closed() end
end

--- Opens this sheet again as it is, or, with `anew`, asks again.
function Answer:reopener(anew)
    local params = {}
    for k, v in pairs(self.params) do params[k] = v end
    params.done = not anew and self.view == "answer" and not self.streaming
        and { text = self.text, used = self.used, places = self.places, sources = self.sources,
              page = self.page, paged = self.paged } or nil
    return function() return router.open("reader_ai", params) ~= nil end
end

--- To one of our screens (Wi-Fi, the key, the language); when that is left, `resume` puts a sheet back.
function Answer:visit(route, route_params, resume)
    if not router.registered(route) then return end
    local session = self.params.session
    local reader = session.reader
    if Device.screen:getRotationMode() % 2 == 1 then
        -- Our screens are upright, and a page turned over is laid out anew: the selection goes.
        self:close()
        overlay.upright()
        -- Nothing will be asked again, so Wi-Fi is not to stay on for it.
        route_params.stay_online = nil
        return router.open(route, route_params)
    end
    local widget, returned, slept
    local function back()
        if returned then return end
        returned = true
        UIManager:nextTick(function()
            local ok, there = log.try("ai return", function()
                if UIManager:isWidgetShown(widget) then router.back(widget) end
                if slept or Device.screen_saver_mode or require("apps/reader/readerui").instance ~= reader then
                    return false
                end
                return resume()
            end)
            if not (ok and there) then log.try("ai closed", session.closed) end
        end)
    end
    route_params.done = back
    local here = self:reopener()
    self:leave()
    widget = router.open(route, route_params)
    if not widget then
        if not here() then session.closed() end
        return
    end
    -- Sleep lets a selection go, here as over the page.
    local suspend = widget.onSuspend
    widget.onSuspend = function(w, ...)
        slept = true
        if suspend then return suspend(w, ...) end
    end
    local closed = widget.onCloseWidget
    widget.onCloseWidget = function(w, ...)
        local result
        if closed then result = closed(w, ...) end
        back()
        return result
    end
end

--- Still not connected on the way back, asking says so again.
function Answer:network()
    self:visit("wifi", { from = _("Back") }, self:reopener(true))
end

function Answer:key()
    self:visit("ai_key", { back = _("Back"), stay_online = true }, self:reopener(true))
end

function Answer:language()
    local before = store().translateInto()
    local same, anew = self:reopener(), self:reopener(true)
    self:visit("ai_language", { which = "translate", back = _("Back") }, function()
        if store().translateInto() ~= before then return anew() end
        return same()
    end)
end

function Answer:ask_more()
    local params, session = self.params, self.params.session
    local history = {}
    for i, turn in ipairs(params.history or {}) do history[i] = turn end
    history[#history + 1] = { question = params.question, answer = self.text }
    local back = self:reopener()
    self:leave()
    if not router.open("reader_ask", { session = session, history = history, back = back }) then
        if not back() then session.closed() end
    end
end

--- To the pages or the sources the answer used.
function Answer:look_up()
    local session = self.params.session
    local route = select(3, self:looked_up())
    local back = self:reopener()
    local params = { session = session, places = self.places or {}, sources = self.sources, back = back }
    self:leave()
    if not router.open(route, params) then
        if not back() then session.closed() end
    end
end

function Answer:save_note()
    local params, session = self.params, self.params.session
    if self.saved then return end
    self.saved = true
    local note = params.question and params.question .. "\n\n" .. self.text or self.text
    if self.sources and #self.sources > 0 then note = note .. "\n\n" .. said(_("Sources: %1"), named(self.sources)) end
    self:leave()
    if not log.try("ai save", session.save, note) then session.closed() end
end

function Answer:build(canvas)
    local params, session = self.params, self.params.session
    local x = (canvas.w - CW) / 2
    local top, keys_y = self:first_y(), self:keys_y(canvas)

    local right, right_w
    if self.view == "wait" then
        right_w = 108
        right = key{ id = "ai_cancel", label = _("Cancel"), w = right_w,
            on_tap = function() self:guarded("ai cancel", self.go_back) end }
    -- Not over a turned page: the way to the languages would lose the translation (Settings has them).
    elseif self.view == "answer" and params.kind == "translate" and Device.screen:getRotationMode() % 2 == 0 then
        right_w = 140
        right = key{ id = "ai_language", label = store().translateInto(), trail = "choose", w = right_w,
            disabled = self.streaming,
            on_tap = function() self:guarded("ai language", self.language) end }
    end
    -- A message is headed by the action; else the question, or the one word asked about.
    -- While something is looked up it is headed by the action, as drawn.
    local looking = self.view == "wait" and self.status and params.question
    local question = self.view ~= "message" and not looking and params.question
    local heading = question or self.view ~= "message" and not looking and session.word or action_of(params.kind)
    canvas:add(x, top + 16, Text:new{ text = heading, family = "serif", italic = true, weight = 500,
        size = question and 23 or 30, lh = 48, width = right and CW - right_w - 16 or CW })
    if right then canvas:add(x + CW - right_w, top + 16, right) end

    local y = top + 76
    local function across(at, h)
        return Geom:new{ x = 0, y = units.u(at), w = self.screen_dimen.w, h = units.u(h) }
    end
    if self.view == "wait" then
        local words = self.status == "book" and _("Searching the pages you have read")
            or self.status == "web" and _("Searching the web") or said(_("Asking %1"), service().name())
        canvas:add(x, y, Text:new{ text = words, family = "serif", size = 19, lh = LINE, width = CW })
        self.body_area = across(y, LINE)
        return
    end

    local close = { id = "ai_close", label = _("Close"), run = Answer.close }
    if self.view == "message" then
        for i, line in ipairs(self.words) do
            canvas:add(x, y + (i - 1) * LINE, Text:new{ text = line, family = "serif", size = 19, lh = LINE, width = CW })
        end
        local act = self.act
        if act then
            self:draw_keys(canvas, x, keys_y, { { id = act.id, label = act.label, lead = act.lead, run = Answer[act.run] }, close })
        else
            self:draw_keys(canvas, x, keys_y, { close })
        end
        return
    end

    local pages = self.pages
    local paged = self.paged or #pages > 1
    local lines = pages[self.page]
    self:draw_lines(canvas, x, y, lines)
    local words, label = self:looked_up()
    local foot = y + (paged and self.per_page * LINE + 8 or #lines * LINE + (label and 8 or 12))
    local count_w = paged and (#pages > 9 and 230 or 200) or 0
    local key_w = 0
    if label then
        -- A key cuts a label that is too wide without a word: wide enough for this one.
        local probe = Text:new{ text = label, size = 17, weight = 600 }
        key_w = math.max(140, math.ceil(probe.natural / units.scale()) + 8 + 18 + 24)
        probe:free()
        -- The pager stays at the right: the key takes the words' place.
        canvas:add(paged and x or x + CW - key_w, foot, key{ id = "ai_used", label = label, trail = "open", w = key_w,
            on_tap = function() self:guarded("ai used", self.look_up) end })
    end
    if not (paged and label) then
        local taken = paged and count_w or key_w
        canvas:add(x, foot + ((paged or label) and 14 or 0), Text:new{ text = words, size = 15, lh = 20,
            width = taken > 0 and CW - taken - 16 or CW, color = theme.color("soft") })
    end
    self.body_area, self.foot_area = across(y, self.per_page * LINE), across(foot, 48)
    if paged then
        canvas:add(x + CW - count_w, foot, pager{ page = self.page, pages = #pages, w = count_w,
            on_page = function(n)
                self:guarded("ai page", function()
                    self.page = n
                    if self:compose() then
                        UIManager:setDirty(self, "ui", self.body_area:combine(self.foot_area))
                    end
                end)
            end })
    end
    self:draw_keys(canvas, x, keys_y, {
        { id = "ai_ask", label = params.question and _("Ask more") or _("Ask"), lead = "ask",
          disabled = self.streaming, run = Answer.ask_more },
        { id = "ai_save", label = _("Save note"), lead = "note", disabled = self.streaming, run = Answer.save_note },
        close,
    })
end

function Answer:onCloseWidget()
    self:stop()
    Sheet.onCloseWidget(self)
    if not self.handover then log.try("ai closed", self.params.session.closed) end
end

function Answer:onSuspend() self:close() end
function Answer:onSetDimensions() self:close() end
Answer.onScreenResize = Answer.onSetDimensions

router.register("reader_ai", function(params) return Answer:new{ params = params } end)
