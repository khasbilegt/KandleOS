-- books: moby
-- portable: yes
-- Explain over a selection that goes over the page's end, wherever a swipe has left the book: what would be sent
-- and what the search of the book finds stop at the screen, the sheet cuts no line, the words stay grey, and the
-- reader is back on the page. The AI is a stand-in, the search is the real one. Also with --size 1264x1680.
return {
    setup = function(h)
        G_reader_settings:saveSetting("cre_partial_rerendering", false)
        h.seed("moby", { percent = 0.4, ago = 60 })
    end,
    run = function(h)
        local UIManager = require("ui/uimanager")
        local Event = require("ui/event")
        local Geom = require("ui/geometry")
        local Screen = require("device").screen
        local router = require("kandle/router")
        local time = require("ui/time")
        local page_lines = require("kandle/ui/page_lines")
        local W, H = Screen:getWidth(), Screen:getHeight()
        local function screen() return router.current() and router.current().kandle_screen end

        local asked
        package.loaded["kandle/ai"] = {
            ready = function() return true end, name = function() return "Claude" end,
            ask = function(o) asked = o; return { cancel = function() end } end,
        }
        local store = require("kandle/ai/store")
        store.enabled = function() return true end
        store.key = function() return "stand-in" end
        local radio = require("kandle/wifi")
        radio.on, radio.connected = function() return true end, function() return true end

        h.wait(4); h.idle(40)
        require("kandle/library").open(h.books_dir .. "/moby.epub"); h.idle(40)
        local reader = h.assert(h.reader(), "did not open: " .. h.stack())
        local doc = reader.document
        local function find(text) return h.assert(doc:findAllText(text, true, 1, 5, false, 0x00FF), "not in the book: " .. text) end
        local function gesture(ges, x, y, fields, wait)
            local ev = { ges = ges, time = time.now(), pos = Geom:new{ x = math.floor(x), y = math.floor(y), w = 0, h = 0 } }
            for k, v in pairs(fields or {}) do ev[k] = v end
            UIManager:sendEvent(Event:new("Gesture", ev))
            h.wait(wait or 0.3)
        end
        local function swipe(direction)
            gesture("swipe", W / 2, H / 2, { direction = direction, distance = 300,
                end_pos = Geom:new{ x = W / 2, y = H * (direction == "south" and 0.8 or 0.2), w = 0, h = 0 } })
            h.idle()
        end
        local function selected() return reader.highlight.selected_text end
        local function flat(s) return (s:gsub("\194\173", ""):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")) end
        --- How far down the letter before a place is: of a line at the foot that is cut by the screen's end, half
        --- must be seen (SHOWING in kandle/book_search).
        local function bottom(xp)
            local b = doc:getScreenBoxesFromPositions(doc:getPrevVisibleChar(xp), xp, true)
            return h.assert(b and b[1], "no place on the screen").y + require("kandle/units").u(16)
        end

        reader:handleEvent(Event:new("GotoXPointer", find("insular Tahiti")[1].start)); h.idle()
        local home = reader:getCurrentPage() - 1

        --- A selection from the foot of the home page into the next one; long: more than the screen holds.
        local function over_the_end(long)
            reader:handleEvent(Event:new("GotoPage", home)); h.idle()
            local l = page_lines.get(reader)
            local function mid(line) return (line.top + line.bottom) / 2 end
            gesture("hold", W * 0.3, mid(l[#l - 3])); gesture("hold_pan", W * 0.6, mid(l[#l]))
            gesture("hold_pan", W - 30, mid(l[#l]), nil, 1); gesture("hold_pan", W * 0.5, H * 0.6); h.idle()
            for _ = 1, long and 2 or 0 do
                gesture("hold_pan", W - 30, H * 0.95, nil, 1); gesture("hold_pan", W * 0.5, H * 0.6); h.idle()
            end
            gesture("hold_release", W * 0.5, H * 0.6); h.idle()
            h.assert(screen() == "selection_bar" and reader.view.view_mode == "scroll", "no selection over the end: " .. h.stack())
            h.assert(doc:getPageFromXPointer(selected().pos0) == home and doc:getPageFromXPointer(selected().pos1) > home,
                     "not over the page's end")
        end

        local function grey_seen(what)
            UIManager:forceRePaint()
            local n = 0
            local areas = router.current() and router.current().areas or {}
            for _, b in ipairs(doc:getScreenBoxesFromPositions(selected().pos0, selected().pos1, true)) do
                local free = b.y >= 0 and b.y + b.h <= H and b.w > 60
                for _, a in ipairs(areas) do
                    if b.y < a.dimen.y + a.dimen.h and b.y + b.h > a.dimen.y then free = false end
                end
                if free then
                    n = n + 1
                    local c = Screen.bb:getPixel(math.floor(b.x + 21), math.floor(b.y + b.h - 4)):getColor8().a
                    h.assert(c > 0x20 and c < 0xF0, ("%s: the line at %d is not grey"):format(what, b.y))
                end
            end
            return n
        end
        local function placed(what)
            local sheet = router.current()
            local area = sheet.areas[1].dimen
            local edge = sheet.dock == "top" and area.y + area.h or area.y
            local lines = page_lines.get(reader)
            doc:getTextFromXPointers(selected().pos0, selected().pos1, true)
            for _, l in ipairs(lines) do
                h.assert(edge <= l.top + 3 or edge >= l.bottom - 3, ("%s: the sheet's edge %d cuts %d-%d"):format(what, edge, l.top, l.bottom))
            end
        end

        local cases = {
            { "as-lifted", function() end },
            { "swiped-back", function() swipe("south") end, long = true },
            { "long-as-lifted", function() end, long = true },
            { "far-back", function() for _ = 1, 3 do swipe("south") end end, away = true },
            { "far-on", function() for _ = 1, 3 do swipe("north") end end, away = true },
            { "on-and-back", function() swipe("north"); swipe("north"); swipe("south"); swipe("south") end },
        }
        for i, case in ipairs(cases) do
            local name = case[1]
            over_the_end(case.long)
            local want, first, last = require("util").cleanupSelectedText(selected().text), selected().pos0, selected().pos1
            case[2]()
            h.assert(screen() == "selection_bar", name .. ": no bar: " .. h.stack())
            asked = nil
            h.tap("select_explain"); h.idle(40)
            h.assert(asked and screen() == "reader_ai", name .. ": not asked: " .. h.stack())
            h.assert(asked.text == want, name .. ": other words are sent: " .. asked.text:sub(1, 60))

            -- Before: what leads up to the words. After: nothing, or what follows them and is on the screen.
            local lead = flat(doc:getTextFromXPointers(doc:getPageXPointer(home - 1), first))
            h.assert(#asked.before > 20 and lead:sub(-#flat(asked.before)) == flat(asked.before), name .. ": before: " .. asked.before:sub(-60))
            local sent = flat(asked.after)
            if sent ~= "" then
                local at, text = last, ""
                for _ = 1, 1500 do
                    local to = doc:getNextVisibleChar(at)
                    text = flat(doc:getTextFromXPointers(last, to) or "")
                    at = to
                    if #text >= #sent then break end
                end
                h.assert(text:sub(1, #sent) == sent, name .. ": after: " .. sent:sub(1, 60) .. " | " .. text:sub(1, 60))
                h.assert(bottom(at) <= H, ("%s: sent from below the screen, at %s"):format(name, bottom(at)))
            end
            h.log(name, "before", #asked.before, "after", #sent, sent:sub(-40))

            -- The search, asked now as the forked child asks it.
            local furthest = 0
            for _, query in ipairs({ "the", "Tahiti", "sea", "Squid", "Pequod" }) do
                local found = asked.search(query)
                for _, place in ipairs(found.places) do
                    h.assert(bottom(place["end"]) <= H, ("%s: %q found below the screen"):format(name, query))
                    -- With its context: walk over as much text as it gives.
                    local n, at = #flat(place.after), place["end"]
                    local text = ""
                    while #text < n do
                        at = doc:getNextVisibleChar(at)
                        text = flat(doc:getTextFromXPointers(place["end"], at) or "")
                    end
                    if n > 0 then
                        h.assert(bottom(at) <= H, ("%s: the words after %q are below the screen"):format(name, query))
                        furthest = math.max(furthest, bottom(at))
                    end
                end
            end
            h.log(name, "the search reads to", furthest, "of", H)
            doc:getTextFromXPointers(first, last, true)

            -- The sheets.
            placed(name .. ", asking")
            local n = grey_seen(name .. ", asking")
            h.shot(i .. "-" .. name .. "-asking")
            asked.on_done({ ok = true, text = "Ishmael turns the map of the world inward. The calm island stands for a small safe place inside a person." })
            h.idle(40)
            placed(name)
            grey_seen(name)
            h.assert(case.away and true or n > 0, name .. ": the words are not in sight")
            h.shot(i .. "-" .. name)
            h.assert(selected().pos0 == first and selected().pos1 == last, name .. ": another selection")
            if name == "swiped-back" then
                h.tap("ai_save"); h.idle(40)
                local list = reader.annotation.annotations
                h.assert(#list == 1 and list[1].text == want and list[1].note, name .. ": the note is not saved")
                reader.highlight:deleteHighlight(1); h.idle()
            else
                h.tap("ai_close"); h.idle(40)
            end
            h.assert(screen() == nil and not selected(), name .. ": not closed: " .. h.stack())
            h.assert(reader.view.view_mode == "page" and reader:getCurrentPage() == home, name .. ": not back on the page")
        end

        -- To a page that the answer used: there, and not back where the selection began.
        over_the_end(true); swipe("south")
        h.tap("select_explain"); h.idle(40)
        local place = h.assert(asked.search("Ishmael").places[1], "Ishmael is not found")
        asked.on_done({ ok = true, text = "Ishmael tells it.", used = { book = true, web = false }, places = { place }, sources = {} })
        h.idle(40)
        h.tap("ai_used"); h.idle(40)
        h.tap("ai_place_1"); h.idle(40)
        h.assert(screen() == nil and reader.view.view_mode == "page", "still a scroll: " .. h.stack())
        h.assert(reader:getCurrentPage() == place.page, ("on page %s, not %s"):format(reader:getCurrentPage(), place.page))
        h.shot("7-place")
    end,
}
