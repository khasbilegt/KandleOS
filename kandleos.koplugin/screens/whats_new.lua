--- What's new (design WhatsNew), route "whats_new": what each version changed, the newest first. From this
--- release's own CHANGELOG.md and, for newer ones, what GitHub last said; so it needs no Wi-Fi.
local Screen = require("kandle/ui/screen")
local Text = require("kandle/ui/text")
local pager = require("kandle/ui/pager")
local pieces = require("kandle/ui/release_notes")
local rule = require("kandle/ui/rule")
local screen_head = require("kandle/ui/screen_head")
local releases = require("kandle/releases")
local router = require("kandle/router")
local theme = require("kandle/theme")
local _ = require("kandle/gettext")

local TOP = 88
local FOOT = 80 -- the pager and the white around it

local News = Screen:extend{ page = 1 }

--- The pieces of every page. A version's number never stands alone at the foot of a page.
function News:pages()
    local room = self:height() - TOP - FOOT
    local pages, page, used = { {} }, nil, 0
    page = pages[1]
    local function put(piece, with)
        local gap = #page > 0 and piece.gap or 0
        if #page > 0 and used + gap + piece.h + (with or 0) > room then
            page, used, gap = {}, 0, 0
            pages[#pages + 1] = page
        end
        page[#page + 1] = { piece = piece, y = TOP + used + gap }
        used = used + gap + piece.h
    end
    for _i, release in ipairs(releases.list()) do
        local notes = {}
        for i, note in ipairs(release.notes) do notes[i] = pieces.note(note) end
        local head = pieces.head(release)
        head.starts = true
        put(head, notes[1] and notes[1].h + notes[1].gap)
        for _j, note in ipairs(notes) do put(note) end
    end
    return pages
end

function News:build(canvas)
    local m, w = theme.size.margin, theme.size.content
    screen_head(canvas, _("What’s new"))
    local pages = self:pages()
    self.count = #pages
    self.page = math.max(1, math.min(self.page, self.count))
    if #pages[1] == 0 then
        canvas:add(m, 100, Text:new{ text = _("Nothing is written down yet."), family = "serif", size = 19, lh = 28, width = w })
    end
    for i, item in ipairs(pages[self.page]) do
        if item.piece.starts and i > 1 then canvas:add(m, item.y - 12, rule(w)) end
        canvas:add(m, item.y, item.piece.widget)
    end
    if self.count > 1 then
        canvas:add(m, self:height() - 72, pager{ page = self.page, pages = self.count,
                                                 on_page = function(n) self:turn(n) end })
    end
end

function News:turn(n)
    if n < 1 or n > self.count or n == self.page then return end
    self.page = n
    self:rebuild()
end

function News:onPage(by) self:turn(self.page + by) end

router.register("whats_new", function() return News:new{} end)
