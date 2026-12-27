-- books: rich locked
-- The keyboard: every character can be typed, two layouts, Shift, the second page, the black key's
-- words, what a key press refreshes, and KOReader's keyboard should ours fail as it is made. With
-- --env KANDLE_CASE=later, paint or press it fails with the keyboard already up.
return {
    setup = function(h)
        local Device = require("device")
        -- As on the Kindle: no physical keyboard, so the one on screen.
        Device.hasKeyboard = function() return false end
        G_reader_settings:saveSetting("virtual_keyboard_enabled", true)
        -- As a Kindle that ran the build before, with Russian chosen: Mongolian takes its place.
        G_reader_settings:saveSetting("keyboard_layouts", { "en", "ru" })
        G_reader_settings:saveSetting("keyboard_layout", "en")
        G_reader_settings:saveSetting("kandle_keyboard_layout", "ru")
    end,
    run = function(h)
        local UIManager = require("ui/uimanager")
        local Screen = require("device").screen
        local util = require("util")
        local router = require("kandle/router")
        local theme = require("kandle/theme")
        local InputText = require("ui/widget/inputtext")
        local InputDialog = require("ui/widget/inputdialog")

        local function keyboard()
            for i = #UIManager._window_stack, 1, -1 do
                local w = UIManager._window_stack[i].widget
                if w.KEYS then return w end
            end
        end
        local function key(name)
            for _, row in ipairs(keyboard().layout) do
                for _, k in ipairs(row) do
                    if k.key == name then return k end
                end
            end
        end
        local function at(name)
            local k = key(name)
            h.assert(k, "no key " .. name)
            return k.dimen.x + k.dimen.w / 2, k.dimen.y + k.dimen.h / 2
        end
        -- A tap goes straight in: the harness's half second after each would take minutes here.
        local Event, Geom, time = require("ui/event"), require("ui/geometry"), require("ui/time")
        local function press(name, kind)
            local x, y = at(name)
            if kind then return h.gesture(kind, x, y) end
            UIManager:sendEvent(Event:new("Gesture", { ges = "tap", time = time.now(),
                pos = Geom:new{ x = math.floor(x), y = math.floor(y), w = 0, h = 0 } }))
            UIManager:forceRePaint()
        end
        local function label(name) return key(name).label end

        local function open_field()
            router.clear()
            require("kandle/library").open(h.book("rich"))
            h.wait(1) h.idle()
            h.assert(router.open("reader_search"), "no search")
            h.wait(1) h.idle()
            local field = router.current().field
            if not field:keyboardVisible() then field:showKeyboard() h.idle() end
            return field
        end

        require("kandle/defaults")() -- as at a start with those settings
        h.assert(G_reader_settings:readSetting("kandle_keyboard_layout") == "mn", "a saved choice did not become Mongolian")
        local saved_layouts = G_reader_settings:readSetting("keyboard_layouts")
        h.assert(#saved_layouts == 1 and saved_layouts[1] == "en", "KOReader's layouts: " .. table.concat(saved_layouts, ","))
        G_reader_settings:delSetting("kandle_keyboard_layout")
        local case = os.getenv("KANDLE_CASE")
        if case == "later" or case == "paint" or case == "press" then
            local field = open_field()
            local function boom() error("made to fail") end
            if case == "later" then
                require("kandle/keyboard_layouts").symbols = {}
                press("123")
            elseif case == "paint" then
                key("q").paintTo = boom
                UIManager:setDirty(keyboard(), "ui")
            else
                key("q").press = boom
                press("q")
            end
            h.wait(0.5) h.idle()
            local kb = keyboard()
            h.assert(kb and not kb.kandle and next(kb.KEYS) and field:keyboardVisible(), "no stock keyboard: " .. h.stack())
            field:setText("")
            h.key("a") h.idle()
            h.assert(field:getText() == "a", "stock typed " .. field:getText())
            h.shot("fallback-" .. case)
            return
        end

        local field = open_field()
        h.assert(keyboard() and keyboard().kandle_dressed, "not our keyboard: " .. h.stack())
        h.assert(label("Action") == "Search", "in a book's search: " .. tostring(label("Action")))
        local height = keyboard().dimen.h
        h.log("keyboard height", height, "screen", Screen:getHeight())
        h.shot("en")

        --- Types `text` on the keys alone, turning pages and Shift as a reader would.
        local function type_keys(text)
            for _, char in ipairs(util.splitToChars(text)) do
                if not key(char) then
                    local found
                    for _ = 1, 4 do
                        -- this page's other half, then the other page (a tap changes the keys at once)
                        press("Shift")
                        if key(char) then found = true break end
                        press("Shift")
                        press(keyboard().symbolmode and "ABC" or "123")
                        if key(char) then found = true break end
                    end
                    h.assert(found, "no way to type " .. char)
                end
                press(char)
            end
            h.idle()
        end

        local ascii = {}
        for c = 32, 126 do ascii[#ascii + 1] = string.char(c) end
        ascii = table.concat(ascii)
        type_keys(ascii)
        h.assert(field:getText() == ascii, "ASCII typed as " .. field:getText())

        -- Shift: one letter, or locked by a long press.
        local function fresh()
            field:setText("")
            if keyboard().symbolmode then press("ABC") h.idle() end
            if keyboard().shiftmode then press("Shift") h.idle() end
        end
        fresh()
        press("Shift") h.idle()
        h.shot("en-shift")
        press("A") press("b") h.idle()
        press("Shift", "hold") h.wait(0.3) press("Shift", "hold_release") h.idle()
        h.assert(keyboard().shiftmode, "the long press let go of Shift")
        h.shot("en-caps")
        press("C") press("D") press("Shift") press("e") h.idle()
        h.assert(field:getText() == "AbCDe", "Shift typed " .. field:getText())

        -- Delete, and a long press that clears the line.
        press("Delete") h.idle()
        h.assert(field:getText() == "AbCD", "Delete left " .. field:getText())
        press("Delete", "hold") h.wait(0.3) press("Delete", "hold_release") h.idle()
        h.assert(field:getText() == "", "a long Delete left " .. field:getText())

        -- The second page, both halves.
        fresh()
        press("123") h.idle()
        h.shot("symbols")
        press("Shift") h.idle()
        h.shot("symbols-more")
        h.assert(keyboard().dimen.h == height, "the second page is taller")

        -- The other layout, one key away, at the same height.
        local mn = "абвгдеёжзийклмноөпрстуүфхцчшщъыьэюя"
        for _, one in ipairs{ { "mn", mn } } do
            press("Globe") h.idle()
            local lang, letters = one[1], one[2]
            h.assert(G_reader_settings:readSetting("kandle_keyboard_layout") == lang, "the globe: no " .. lang)
            h.assert(not keyboard().symbolmode and keyboard().dimen.h == height, lang .. ": page or height")
            field:setText("")
            h.shot(lang)
            for _, char in ipairs(util.splitToChars(letters)) do press(char) end
            h.idle()
            h.assert(field:getText() == letters, lang .. " typed " .. field:getText())
            field:setText("")
            press("Shift") h.idle()
            h.shot(lang .. "-shift")
            press("Ө") h.idle()
            h.assert(field:getText() == "Ө" and not keyboard().shiftmode,
                lang .. " upper case: " .. field:getText())
        end
        h.assert(key("ө") and key("ү"), "Ө and Ү need keys of their own")

        -- Remembered by the next keyboard.
        field = open_field()
        h.assert(key("ө"), "the layout was forgotten")
        press("Globe") h.idle()
        h.assert(key("q"), "the globe did not come round to English")
        h.wait(1)

        -- A key press refreshes the key and the field, nothing whole and nothing flashing.
        field = open_field()
        field:setText("")
        h.idle()
        local k, box = key("d"), field.tap.dimen
        local function inside(r, area)
            return r.x >= area.x - 2 and r.y >= area.y - 2 and r.x + r.w <= area.x + area.w + 2
                and r.y + r.h <= area.y + area.h + 2
        end
        local list = h.watchRefreshes()
        local started = os.clock()
        press("d") h.idle()
        h.log("one key, CPU ms", (os.clock() - started) * 1000, "refreshes", #list)
        for _, r in ipairs(list) do
            local where = r.region and ("%d,%d %dx%d"):format(r.region.x, r.region.y, r.region.w, r.region.h)
            h.log("refresh", r.mode, where or "whole")
            h.assert(not r.whole and not r.mode:match("flash") and not r.mode:match("full"), "a flash: " .. r.mode)
            h.assert(inside(r.region, k.dimen) or inside(r.region, box), "a refresh outside key and field: " .. where)
        end
        started = os.clock()
        for _ = 1, 20 do press("d") end
        h.idle()
        h.log("twenty keys, CPU ms", (os.clock() - started) * 1000)
        for i = #list, 1, -1 do list[i] = nil end
        press("123") h.idle()
        for _, r in ipairs(list) do
            h.assert(not r.whole and not r.mode:match("flash"), "changing page flashed")
        end
        press("ABC") h.idle()

        -- The black key: Search searches.
        field:setText("the")
        press("Action") h.wait(3) h.idle()
        h.assert(not field:keyboardVisible(), "Search left the keyboard up")
        h.shot("searched")

        -- The library's search is Done, a note is Save.
        router.clear()
        h.reader():onHome() h.idle()
        local saved
        router.open("reader_note", { quote = "a few words", save = function(text) saved = text end })
        h.wait(1) h.idle()
        h.assert(label("Action") == "Save", "a note: " .. tostring(label("Action")))
        press("h") press("i") h.idle()
        h.shot("note")
        press("Action") h.wait(1) h.idle()
        h.assert(saved == "hi" and not keyboard(), "Save kept " .. tostring(saved))

        -- A dialog of KOReader's: its own words; a password starts in English whatever was chosen.
        G_reader_settings:saveSetting("kandle_keyboard_layout", "mn")
        local joined
        local function dialog(words)
            local d
            d = InputDialog:new{ title = "Network", text_type = "password", buttons = { {
                { text = "Cancel", id = "close", callback = function() UIManager:close(d) end },
                { text = words, is_enter_default = true,
                  callback = function() joined = d:getInputText() UIManager:close(d) end },
            } } }
            d.kandle_dressed = true
            UIManager:show(d) d:onShowKeyboard() h.idle()
            return d
        end
        local d = dialog("Connect")
        h.assert(key("q") and label("Action") == "Connect", "Wi-Fi: " .. tostring(label("Action")))
        h.shot("password")
        press("Globe") h.idle()
        h.assert(G_reader_settings:readSetting("kandle_keyboard_layout") == "mn", "a password changed the layout")
        press("Globe") h.idle()
        h.assert(key("q"), "the globe did not come round in a password")
        type_keys("Pa5$ w~rd")
        press("Action") h.wait(1) h.idle()
        h.assert(joined == "Pa5$ w~rd", "joined with " .. tostring(joined))
        d = dialog("Холбогдох сүлжээнд одоо") -- a long translation stays in its key
        h.shot("long-action")
        h.assert(key("Action").label == "Enter", "a long action was squeezed into its key: " .. tostring(key("Action").label))
        UIManager:close(d) h.idle()

        theme.set("night") h.idle()
        field = open_field()
        press("Shift") h.idle()
        h.shot("night")
        router.clear()
        theme.set("paper") h.idle()

        -- Ours failing: KOReader's keyboard comes up and types.
        local layouts = require("kandle/keyboard_layouts")
        local en = layouts.en
        layouts.en, layouts.mn = nil, nil
        G_reader_settings:saveSetting("kandle_keyboard_layout", "en")
        local plain
        plain = InputDialog:new{ title = "Fallback", buttons = { { { text = "Close", id = "close",
            callback = function() UIManager:close(plain) end } } } }
        plain.kandle_dressed = true
        UIManager:show(plain) plain:onShowKeyboard() h.idle()
        h.assert(keyboard() and not keyboard().kandle and next(keyboard().KEYS), "no stock keyboard: " .. h.stack())
        h.key("a") h.idle()
        h.assert(plain:getInputText() == "a", "stock typed " .. plain:getInputText())
        h.shot("fallback")
        UIManager:close(plain) h.idle()
        layouts.en = en
    end,
}
