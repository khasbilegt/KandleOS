-- books: moby
-- Selecting in a table of two columns with lines of different heights, and beside a large first letter: the finger
-- takes the word it is on, by the first drag and by a handle. Try also --size 1264x1680.
return {
    setup = function() G_reader_settings:saveSetting("cre_partial_rerendering", false) end,
    run = function(h)
        local UIManager = require("ui/uimanager")
        local Event = require("ui/event")
        local Geom = require("ui/geometry")
        local Screen = require("device").screen
        local router = require("kandle/router")
        local time = require("ui/time")
        local W, H = Screen:getWidth(), Screen:getHeight()
        local function words(name, n)
            local out = {}
            for i = 1, n do out[i] = name .. i end
            return table.concat(out, " ")
        end
        local function write(name, body)
            local f = assert(io.open(h.books_dir .. "/" .. name .. ".html", "w"))
            f:write("<html><head><meta charset='utf-8'/></head><body>" .. body .. "</body></html>")
            f:close()
        end
        write("drop", "<p><span style='float:left;font-size:4em;line-height:1'>T</span>" .. words("alpha", 90) .. "</p><p>"
            .. words("beta", 80) .. "</p>")
        write("table", "<p>" .. words("intro", 20) .. "</p><table style='width:100%'><tr><td style='vertical-align:top;width:45%'>" .. words("left", 20)
            .. "</td><td style='vertical-align:top;font-size:0.8em'>" .. words("right", 90) .. "</td></tr></table><p>"
            .. words("after", 40) .. "</p>")
        h.wait(4); h.idle(40)

        local function gesture(ges, x, y)
            UIManager:sendEvent(Event:new("Gesture", { ges = ges, time = time.now(),
                pos = Geom:new{ x = math.floor(x), y = math.floor(y), w = 0, h = 0 } }))
            h.wait(0.3)
        end
        local reader, doc
        local function selected() return reader.highlight.selected_text end
        local function open(name)
            require("kandle/library").open(h.books_dir .. "/" .. name .. ".html"); h.idle(60)
            reader = h.assert(h.reader(), "did not open: " .. h.stack())
            doc = reader.document
        end
        local function last_word() return selected().text:match("(%S+)%s*$") end
        local function away()
            h.tap(W / 2, H - 20); h.idle()
            h.assert(not router.current() and not selected(), "not away: " .. h.stack())
        end
        --- The word that is drawn at x, y.
        local function word_at(x, y)
            local found = doc:getTextFromPositions({ x = x, y = y }, { x = x, y = y }, true)
            return found and found.text
        end

        --- To the start and the end of every line of `name`, from its first word.
        local function every_line(name)
            local all = {}
            for _i, box in ipairs(require("kandle/ui/page_lines").get(reader).boxes) do
                if (word_at(box.x + 20, box.y + box.h / 2) or ""):match("^" .. name) then all[#all + 1] = box end
            end
            h.assert(#all > 3, name .. ": " .. #all .. " lines")
            local first = all[1]
            for i, box in ipairs(all) do
                local y = box.y + box.h / 2
                for _, x in ipairs({ box.x + 20, box.x + box.w - 25 }) do
                    -- At the edges of the line too, where the line of the other column begins or ends.
                    for _, dy in ipairs({ 0, 4 - box.h / 2, box.h / 2 - 4 }) do
                        if i > 1 or x > first.x + 100 then
                            gesture("hold", first.x + 10, first.y + first.h / 2)
                            gesture("hold_pan", x, y + dy)
                            local want, got = word_at(x, y), last_word()
                            doc:getTextFromXPointers(selected().pos0, selected().pos1, true)
                            h.assert(want == got, ("%s line %d at %d, %d: %s, not %s"):format(name, i, x, y + dy, got, want))
                            reader.highlight:clear()
                        end
                    end
                end
            end
            -- By a handle, to the middle line.
            gesture("hold", first.x + 10, first.y + first.h / 2); gesture("hold_release", first.x + 10, first.y + first.h / 2); h.idle()
            local edge = h.assert(router.current(), name .. ": no bar").handles.ends.edge("stop")
            local to = all[math.ceil(#all / 2)]
            local x, y = to.x + to.w * 0.4, to.y + to.h / 2
            local drop = edge.y + edge.h -- the finger holds the dot, half a line under the middle of the line
            gesture("touch", edge.x, drop); gesture("pan", edge.x + 20, drop); gesture("pan", x, y + edge.h / 2)
            gesture("pan_release", x, y + edge.h / 2); h.idle()
            local got, want = last_word(), word_at(x, y)
            doc:getTextFromXPointers(selected().pos0, selected().pos1, true)
            h.assert(want:sub(1, #got) == got, ("%s, by a handle: %s, not in %s"):format(name, got, want))
            h.shot("handle-" .. name)
            away()
            return all
        end

        open("table")
        local left = every_line("left")
        local right = every_line("right")
        -- Below the end of the left column, beside the right one: the left one's last line.
        local last = left[#left]
        gesture("hold", left[1].x + 10, left[1].y + left[1].h / 2)
        local below = last.y + 2 * last.h
        h.assert(right[#right].y > below, "the left column is not the shorter one")
        gesture("hold_pan", left[1].x + left[1].w / 2, below)
        local got, want = last_word(), word_at(left[1].x + left[1].w / 2, last.y + last.h / 2)
        doc:getTextFromXPointers(selected().pos0, selected().pos1, true)
        h.assert(got == want and got:match("^left"), "under the left column: " .. got .. ", not " .. want)
        h.shot("under-left")
        reader.highlight:clear()
        reader:onHome(); h.idle(40)

        open("drop")
        every_line("alpha")
        every_line("beta")
    end,
}
