--- Pure wording: progress, chapter, time left, the passage where you stopped.
local textutil = require("kandle/textutil")

local format = {}
local function id(s) return s end

--- "New", "Finished" or "N% left". Read to the last page counts as finished.
function format.progress(percent, status, _)
    _ = _ or id
    if status == "finished" or (percent or 0) >= 1 then return _("Finished") end
    if not percent then return _("New") end
    local left = math.floor((1 - percent) * 100 + 0.5)
    left = math.max(1, math.min(99, left))
    return (_("%1% left"):gsub("%%1", tostring(left)))
end

--- "about 7 hours" / "about 25 minutes", or nil.
function format.time_left(seconds, _)
    _ = _ or id
    if not seconds or seconds < 60 then return end
    local minutes = math.floor(seconds / 60 + 0.5)
    local s, n
    if minutes < 55 then
        s, n = minutes == 1 and _("about 1 minute") or _("about %1 minutes"), minutes
    else
        n = math.floor(minutes / 60 + 0.5)
        s = n <= 1 and _("about 1 hour") or _("about %1 hours")
    end
    return (s:gsub("%%1", tostring(n)))
end

--- "CHAPTER 58. Shade." -> "Chapter 58, Shade". Other titles are kept, trimmed.
function format.chapter(title, _)
    _ = _ or id
    if not title then return end
    title = title:gsub("%s+", " "):match("^%s*(.-)%s*$")
    if title == "" then return end
    local number, name = title:match("^[Cc][Hh][Aa][Pp][Tt][Ee][Rr]%s+(%d+)[%.:,%s%-]*(.-)$")
    if number then
        name = name:gsub("%.$", "")
        local chapter = (_("Chapter %1"):gsub("%%1", number))
        if name == "" then return chapter end
        return chapter .. ", " .. name
    end
    return (title:gsub("%.$", ""))
end

local CLOSERS = { ['"'] = true, ["'"] = true, [")"] = true, ["\226\128\157"] = true, ["\226\128\153"] = true, ["\194\187"] = true }

local LIMIT = 220 -- characters of a passage

--- Whether c, a list of characters, stops where a sentence does.
local function ended(c)
    local i = #c
    while i > 1 and CLOSERS[c[i]] do i = i - 1 end
    return c[i] == "." or c[i] == "!" or c[i] == "?" or c[i] == "\226\128\166"
end

--- c[from..to], a text that goes on: back to a whole word, then an ellipsis, `to - from + 1` characters at most.
local function cut(c, from, to)
    local last = to - 1
    while last > from and c[last + 1] ~= " " do last = last - 1 end
    -- No space to go back to (or hardly any words left): cut where the limit falls.
    if last - from < (to - from) / 2 then last = to - 1 end
    local out = table.concat(c, "", from, last):gsub("[%s,;:%-]+$", "")
    return out .. "\226\128\166"
end

local function tidy(s)
    return (s:gsub("\194\173", ""):gsub("%s+", " "):match("^%s*(.-)%s*$"))
end

local function bare(s) return (tidy(s):gsub("[%.:]+$", ""):lower()) end

--- Whether a block of the page is a heading: the chapter's title or one end of it, or "Chapter 3". Nothing
--- is guessed from the shape of a line: verse and short paragraphs look like headings.
local function heading(block, title)
    local name = bare(block)
    if title and name ~= "" then
        if name == title then return true end
        if #name >= 3 and (title:sub(1, #name) == name or title:sub(-#name) == name) then return true end
    end
    return name:match("^chapter [%divxlc]+$") ~= nil
end

local ENOUGH = 100 -- characters before a heading that are a passage by themselves

--- The page's text without its headings: what follows one, or what precedes it when that is enough.
--- The engine gives each block of a reflowable book its own line.
local function body(page, title)
    local blocks = {}
    for line in page:gmatch("[^\n]+") do
        line = tidy(line)
        if line ~= "" then blocks[#blocks + 1] = line end
    end
    title = title and bare(title)
    local kept, size = {}, 0
    for _i, block in ipairs(blocks) do
        if not heading(block, title) then
            kept[#kept + 1] = block
            size = size + #textutil.chars(block)
        elseif size >= ENOUGH then
            break
        else
            kept, size = {}, 0
        end
    end
    return table.concat(kept, " ")
end

--- A passage saved with its heading run into it (earlier versions saved them so): without the heading.
--- Only a title that cannot be the start of a sentence counts: numbered, ending in a full stop, or capitals.
function format.unheaded(passage, chapter)
    if not passage then return end
    local s = passage
    -- Earlier versions cut at 220 characters, in the middle of a word or not, and marked nothing.
    local c = textutil.chars(s)
    if #c == LIMIT and not ended(c) then s = cut(c, 1, #c) end
    local title = chapter and tidy(chapter)
    if title and #textutil.chars(title) > 1 and (title:find("%d") or title:find("%.$") or title == title:upper() and title:find("%u"))
            and s:sub(1, #title + 1) == title .. " " then
        s = s:sub(#title + 2)
    end
    s = s:gsub("^[Cc][Hh][Aa][Pp][Tt][Ee][Rr] [%dIVXLC]+%.? ", "")
    if s ~= passage and #textutil.chars(s) < 20 then return end
    return s
end

--- From the first sentence that starts on the page, about three lines, headings left out. `page` is the
--- page's text, `chapter` the chapter's title when known.
function format.passage(page, limit, chapter)
    if not page then return end
    local s = body(page, chapter)
    if s == "" then return end
    local c = textutil.chars(s)
    local first = c[1]
    -- A page that opens in lower case or punctuation is mid-sentence: skip to the next one.
    local starts_mid = first:match("^[%l%p]") and first ~= '"' and first ~= "'"
    local b1, b2 = first:byte(1, 2)
    -- Lower-case Cyrillic, and Mongolian ө and ү.
    if b1 == 208 and b2 >= 176 or b1 == 209 or b1 == 211 and b2 == 169 or b1 == 210 and b2 == 175 then
        starts_mid = true
    end
    local from = 1
    if starts_mid then
        for i = 1, #c - 1 do
            if c[i]:match("^[%.!?]$") or c[i] == "\226\128\166" then
                local j = i + 1
                while c[j] and CLOSERS[c[j]] do j = j + 1 end
                if c[j] == " " and c[j + 1] then
                    from = j + 1
                    break
                end
            end
        end
    end
    if #c - from < 20 then from = 1 end
    limit = limit or LIMIT
    local to = from + limit - 1
    if to < #c then return cut(c, from, to) end
    return table.concat(c, "", from, #c)
end

return format
