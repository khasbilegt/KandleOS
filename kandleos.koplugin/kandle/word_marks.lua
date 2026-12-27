--- The marks that belong to the words a finger went over: from "word to word." as the reader sees them, with
--- the quotes, the full stop, the comma, ? and !. KOReader stops at the letters.
---
--- word_marks.around(document, pos0, pos1, one) returns the two places in the text with the marks that touch the
--- words. EPUB only: in a PDF a word has its marks already.
local word_marks = {}

local MOST = 8     -- marks in a row: more is not the end of a sentence, but a line of dots
local LONGEST = 40 -- letters

local function set(list)
    local out = {}
    for char in list:gmatch("[%z\1-\127\194-\244][\128-\191]*") do out[char] = true end
    return out
end

-- That close or open whatever stands on their other side.
local CLOSES = set([[.,;:!?"')]}”’»›…。，、！？；：」』）】〉》]])
local OPENS = set([["'([{“‘„‚«‹¿¡「『（【〈《]])
-- Only with a space on their other side: in "sea—land" the dash is neither's.
local OTHERS = set("-–—―‐‑")
-- Between two letters they are part of one word.
local JOINS = set("'’-‐‑")
local MARKS = {}
for _i, each in ipairs({ CLOSES, OPENS, OTHERS }) do
    for char in pairs(each) do MARKS[char] = true end
end

-- Elements that do not end the paragraph they stand in.
local INLINE = {}
for name in ([[a abbr acronym b bdi bdo big cite code del dfn em font i ins kbd mark q rp rt ruby s samp small
    span strike strong sub sup time tt u var]]):gmatch("%a+") do INLINE[name] = true end

--- The paragraph a place in the text is in.
local function block(place)
    local path = place:gsub("/text%(%)[^/]*$", ""):gsub("%.%d+$", "")
    while true do
        local outer, name = path:match("^(.*)/([%w_:%-]+)%[?%d*%]?$")
        if not outer or not INLINE[name:lower()] then return path end
        path = outer
    end
end

local function blank(char) return not char:find("[^%s\194\160]") end
local function letter(char) return char and not MARKS[char] and not blank(char) end

--- The next character of the same paragraph from a place on, and the place behind it; nil at its end.
local function step(document, at, forward, paragraph)
    while true do
        local to
        if forward then to = document:getNextVisibleChar(at) else to = document:getPrevVisibleChar(at) end
        if not to or to == at or block(to) ~= paragraph then return end
        local char = document:getTextFromXPointers(forward and at or to, forward and to or at) or ""
        if char ~= "" then return char, to end
        at = to -- from one element into the next: nothing lies between
    end
end

--- The end of the whole word: KOReader has "don’t" and "sperm-whale" as two.
local function whole(document, from, forward, paragraph)
    while true do
        local char, at = step(document, from, forward, paragraph)
        if not char or not JOINS[char] then return from end
        char, at = step(document, at, forward, paragraph)
        if not letter(char) then return from end
        for _i = 1, LONGEST do
            from = at
            char, at = step(document, from, forward, paragraph)
            if not letter(char) then break end
        end
    end
end

--- The place after the marks that follow `from`, or before those in front of it.
local function past(document, from, forward, paragraph)
    local sure = forward and CLOSES or OPENS
    local all, kept, only_sure = from, from, true
    for _i = 1, MOST do
        local char, to = step(document, all, forward, paragraph)
        if not char or blank(char) then return all end
        -- Another word right after the marks: "sea—land", or "end.1" with the number of a note.
        if not MARKS[char] then return kept end
        all, only_sure = to, only_sure and sure[char]
        if only_sure then kept = to end
    end
    return from
end

--- Without the spaces that KOReader takes along when the finger is beyond the end of a line.
local function trimmed(document, from, to)
    for _i = 1, MOST do
        local before = document:getPrevVisibleChar(to)
        if not before or document:compareXPointers(from, before) ~= 1 then return to end
        local char = document:getTextFromXPointers(before, to) or ""
        if not blank(char) then return to end
        to = before
    end
    return to
end

--- one: only a single word was held. It is made whole, and stays without marks.
function word_marks.around(document, pos0, pos1, one)
    pos1 = trimmed(document, pos0, pos1)
    local before, after = block(pos0), block(pos1)
    pos0, pos1 = whole(document, pos0, false, before), whole(document, pos1, true, after)
    if one then return pos0, pos1 end
    return past(document, pos0, false, before), past(document, pos1, true, after)
end

return word_marks
