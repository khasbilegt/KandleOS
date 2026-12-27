-- books: moby
-- 36 distinct covers, 9 a page: no buffer a live Cover holds may be freed.
return {
    run = function(h)
        local Blitbuffer = require("ffi/blitbuffer")
        local router = require("kandle/router")
        local Screen = require("kandle/ui/screen")
        local Cover = require("kandle/ui/cover")
        local books = {}
        for i = 1, 36 do
            local bb = Blitbuffer.new(264, 396, Blitbuffer.TYPE_BB8)
            bb:fill(Blitbuffer.COLOR_WHITE)
            for k = 0, (i - 1) % 9 do bb:paintRect(20, 20 + k * 40, 220, 20, Blitbuffer.COLOR_BLACK) end
            bb:paintRect(100, 380, 60 + 4 * i, 16, Blitbuffer.COLOR_BLACK)
            bb:writePNG("/tmp/c" .. i .. ".png")
            books[i] = { title = "Book " .. i, cover = "/tmp/c" .. i .. ".png" }
        end
        local page, live = 1, {}
        local Grid = Screen:extend{}
        function Grid:build(canvas)
            live = {}
            for i = 1, 9 do
                live[i] = canvas:add(48 + ((i - 1) % 3) * 186, 24 + math.floor((i - 1) / 3) * 250,
                    Cover:new{ book = books[(page - 1) * 9 + i], w = 132 })
            end
        end
        router.register("grid", function() return Grid:new{} end)
        router.tab("grid"); h.idle()
        for p = 1, 4 do
            page = p; router.current():rebuild(); h.idle()
            collectgarbage(); collectgarbage()
            local hold = {}
            for k = 1, 40 do
                hold[k] = Blitbuffer.new(272, 408, Blitbuffer.TYPE_BB8)
                hold[k]:fill(Blitbuffer.Color8(0x80))
            end
            for i, c in ipairs(live) do
                h.assert(c.image and c.image:getAllocated() ~= 0, "page " .. p .. ": cover " .. i .. " was freed")
            end
            require("ui/uimanager"):setDirty(router.current(), "full")
            h.shot("page" .. p)
        end
    end,
}
