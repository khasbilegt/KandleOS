--- What a version changed, in pieces that a screen stacks: { widget, h, gap } with the gap above each.
---   release_notes.head(release)          its number and its date
---   release_notes.note(note, lines)      one change; a bullet hangs
---   release_notes.date("2026-12-28")     28 December 2026
local Canvas = require("kandle/ui/canvas")
local Text = require("kandle/ui/text")
local theme = require("kandle/theme")
local _ = require("kandle/gettext")

local LINE, INDENT = 28, 18
local MONTHS = { _("%1 January %2"), _("%1 February %2"), _("%1 March %2"), _("%1 April %2"), _("%1 May %2"),
                 _("%1 June %2"), _("%1 July %2"), _("%1 August %2"), _("%1 September %2"), _("%1 October %2"),
                 _("%1 November %2"), _("%1 December %2") }

local M = {}

function M.date(iso)
    local year, month, day = tostring(iso):match("^(%d%d%d%d)%-(%d%d)%-(%d%d)$")
    local words = month and MONTHS[tonumber(month)]
    return words and (words:gsub("%%1", tostring(tonumber(day))):gsub("%%2", year)) or ""
end

--- A line in large italics with a few words at its right end.
function M.title(left, right)
    local w = theme.size.content
    local line = Canvas:new{ w = w, h = 40 }
    line:add(0, 0, Text:new{ text = left, family = "serif", size = 27, weight = 500, italic = true, lh = 40, width = w - 164 })
    line:add(w - 160, 0, Text:new{ text = right or "", size = 15, lh = 40, width = 160, align = "right",
                                   color = theme.color("soft") })
    return { widget = line, h = 40, gap = 24 }
end

function M.head(release) return M.title(release.version, M.date(release.date)) end

function M.note(note, lines)
    local w = theme.size.content
    local indent = note.bullet and INDENT or 0
    local text = Text:new{ text = note.text, family = "serif", size = 19, lh = LINE, width = w - indent, lines = lines or 20 }
    local h = text:lineCount() * LINE
    local piece = Canvas:new{ w = w, h = h }
    if note.bullet then piece:add(0, 0, Text:new{ text = "•", family = "serif", size = 19, lh = LINE }) end
    piece:add(indent, 0, text)
    return { widget = piece, h = h, gap = 6 }
end

return M
