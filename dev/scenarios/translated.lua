-- books: dune
-- Long translations: tabs and keys must not overlap.
local MN = {
    Home = "Нүүр хуудас", Library = "Номын сан", Settings = "Тохиргоо",
    ["Continue reading"] = "Уншихаа үргэлжлүүлэх, хадгалсан газраасаа цааш", ["Start reading"] = "Унших эхлэх",
}
return {
    setup = function()
        package.loaded["kandle/gettext"] = function(s) return MN[s] or s end
    end,
    run = function(h)
        local router = require("kandle/router")
        local function tabsApart()
            local right = 0
            for _, id in ipairs({ "tab_home", "tab_library" }) do
                local tab = h.find(id) -- each tab the screen has
                if tab then
                    h.assert(tab.dimen.x >= right, id .. " overlaps")
                    right = tab.dimen.x + tab.dimen.w
                end
            end
            h.assert(right <= require("device").screen:getWidth(), "tabs run off the screen")
        end
        tabsApart()
        h.shot("0-library-start")
        router.tab("home"); h.idle()
        tabsApart()
        h.shot("1-home")
        router.tab("library"); h.idle()
        tabsApart()
        h.shot("2-library")
    end,
}
