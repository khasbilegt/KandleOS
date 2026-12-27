--- Pure text helpers. `measure(s)` returns a width in the same unit as `width`.
local textutil = {}

local function chars(s)
    local t = {}
    for c in s:gmatch("[%z\1-\127\194-\244][\128-\191]*") do t[#t + 1] = c end
    return t
end
textutil.chars = chars

function textutil.length(s) return #chars(s) end

--- Words with what joins them to the previous one; lines may also break after a hyphen.
local function tokens(s)
    local out = {}
    for word in s:gmatch("%S+") do
        local glue = " "
        while true do
            local head, tail = word:match("^([^%-]+%-)([^%-].*)$")
            if not head then break end
            out[#out + 1] = { text = head, glue = glue }
            word, glue = tail, ""
        end
        out[#out + 1] = { text = word, glue = glue }
    end
    return out
end

local SHORT = 64 -- bytes: a word up to here is measured whole before anything else

--- The characters of a word that fit in `avail`, at least one; nil if all of them do. Only about as far as
--- fits is read or measured: a paragraph without spaces is one word, thousands of characters long.
--- guess: about how many that will be.
local function fitting(word, measure, avail, guess)
    if #word <= SHORT and measure(word) <= avail then return end
    local following, c = word:gmatch("[%z\1-\127\194-\244][\128-\191]*"), {}
    local function has(n)
        while #c < n do
            local char = following()
            if not char then return false end
            c[#c + 1] = char
        end
        return true
    end
    local function fits(n) return measure(table.concat(c, "", 1, n)) <= avail end
    has(guess)
    local n = math.max(1, math.min(guess, #c))
    if fits(n) then
        while has(n + 1) do
            if not fits(n + 1) then return table.concat(c, "", 1, n), n end
            n = n + 1
        end
        return
    end
    repeat n = n - 1 until n <= 1 or fits(n)
    n = math.max(1, n)
    return table.concat(c, "", 1, n), n
end

--- Breaks the tokens of list from the i-th on.
local function fill(list, i, measure, width, max_lines, indent)
    local lines = {}
    max_lines = max_lines or math.huge
    local guess = 24
    while i <= #list do
        local avail = width - (#lines == 0 and indent or 0)
        if #lines + 1 >= max_lines then
            local rest = list[i].text
            for j = i + 1, #list do rest = rest .. list[j].glue .. list[j].text end
            lines[#lines + 1] = rest
            break
        end
        local line = list[i].text
        i = i + 1
        local head, n = fitting(line, measure, avail, guess)
        if head then
            -- A single word wider than the line: cut it by characters.
            guess = n
            lines[#lines + 1] = head
            if #head < #line then
                i = i - 1
                list[i] = { text = line:sub(#head + 1), glue = "" }
            end
        else
            while i <= #list do
                local longer = line .. list[i].glue .. list[i].text
                if measure(longer) > avail then break end
                line, i = longer, i + 1
            end
            lines[#lines + 1] = line
        end
    end
    if #lines == 0 then lines[1] = "" end
    return lines
end

--- Greedy line breaking. The last allowed line holds the whole remainder, for the widget to truncate.
--- Returns a list of strings. indent applies to the first line (negative hangs it).
function textutil.wrap(s, measure, width, max_lines, indent)
    return fill(tokens(s), 1, measure, width, max_lines, indent)
end

--- wrap(s), with no limit of lines, given the lines of a start of s: only the last of them and what has
--- been added is broken again.
function textutil.extend(lines, s, measure, width, indent)
    if #lines < 2 then return textutil.wrap(s, measure, width, nil, indent) end
    local out, solid = {}, 0
    for i = 1, #lines - 1 do
        out[i] = lines[i]
        solid = solid + #(lines[i]:gsub("%s+", ""))
    end
    -- Past what the lines kept hold: whole tokens, and of a word cut over lines what is left of it.
    local list, i = tokens(s), 1
    while solid >= #list[i].text do solid, i = solid - #list[i].text, i + 1 end
    if solid > 0 then list[i] = { text = list[i].text:sub(solid + 1), glue = "" } end
    for _, line in ipairs(fill(list, i, measure, width, nil, 0)) do out[#out + 1] = line end
    return out
end

--- Greedy wrapping that keeps byte positions, for text with marked spans.
--- measure(from, to) is the width of that byte range. Returns { { from, to }, ... };
--- the last allowed line runs to the end, for the widget to truncate.
function textutil.wrapRanges(s, measure, width, max_lines)
    local words = {}
    for from, word, after in s:gmatch("()(%S+)()") do words[#words + 1] = { from, after - 1, word } end
    local lines, i = {}, 1
    max_lines = max_lines or math.huge
    while i <= #words do
        local from, to = words[i][1], words[i][2]
        if #lines + 1 >= max_lines then
            lines[#lines + 1] = { from, words[#words][2] }
            break
        end
        i = i + 1
        while i <= #words and measure(from, words[i][2]) <= width do
            to, i = words[i][2], i + 1
        end
        lines[#lines + 1] = { from, to }
    end
    return lines
end

--- Splits from..to into { from, to, marked } pieces; marks are sorted, non-overlapping { from, to }.
function textutil.pieces(marks, from, to)
    local out, at = {}, from
    for _, mark in ipairs(marks) do
        local a, b = math.max(mark[1], at), math.min(mark[2], to)
        if a <= b then
            if a > at then out[#out + 1] = { at, a - 1, false } end
            out[#out + 1] = { a, b, true }
            at = b + 1
        end
    end
    if at <= to then out[#out + 1] = { at, to, false } end
    return out
end

return textutil
