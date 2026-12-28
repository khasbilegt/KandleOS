--- kandle/word_marks against a text of paragraphs and elements, with crengine's places in the text.
local word_marks = require("kandle/word_marks")

local CHAR = "[%z\1-\127\194-\244][\128-\191]*"

--- nodes: { path, text }, in the book's order. As crengine, a step into the next node ends before its first
--- letter, and nothing lies between.
local function book(nodes)
    local list, index = {}, {}
    for _, node in ipairs(nodes) do
        local n = 0
        local function add(char)
            local place = ("%s/text()[1].%d"):format(node[1], n)
            list[#list + 1] = { place = place, char = char }
            index[place] = #list
            n = n + 1
        end
        for char in node[2]:gmatch(CHAR) do add(char) end
        add("")
    end
    local document = {}
    function document:getNextVisibleChar(place) return list[index[place] + 1] and list[index[place] + 1].place end
    function document:getPrevVisibleChar(place) return list[index[place] - 1] and list[index[place] - 1].place end
    function document:getTextFromXPointers(a, b)
        local out = {}
        for i = index[a], index[b] - 1 do out[#out + 1] = list[i].char end
        local text = table.concat(out)
        return text ~= "" and text or nil
    end
    function document:compareXPointers(a, b) return index[a] < index[b] and 1 or index[a] > index[b] and -1 or 0 end
    --- The places before and after the plain words `from` ... `to`, as KOReader gives them.
    function document:find(from, to)
        local all = {}
        for i, one in ipairs(list) do all[i] = one.char == "" and "\0" or one.char end
        local flat, at = table.concat(all), {}
        local byte = 1
        for i, char in ipairs(all) do at[byte] = i; byte = byte + #char end
        local a = assert(flat:find(from, 1, true), from)
        local b, e = flat:find(to, a, true)
        assert(b, to)
        return list[at[a]].place, list[at[e + 1]].place
    end
    return document
end

local P = "/body[1]/DocFragment[2]/body[1]/p[1]"
local function taken(nodes, from, to, one)
    if type(nodes) == "string" then nodes = { { P, nodes } } end
    local document = book(nodes)
    local a, b = document:find(from, to)
    a, b = word_marks.around(document, a, b, one)
    return document:getTextFromXPointers(a, b)
end

describe("the marks of selected words", function()
    it("marks after the last word and before the first", function()
        for _, c in ipairs({
            { "Push not off, never return!", "Push", "return", "Push not off, never return!" },
            { "She said: “Go home.” He went.", "Go", "home", "“Go home.”" },
            { "\"Is it you?\" he asked", "Is", "you", "\"Is it you?\"" },
            { "one, two, three", "one", "two", "one, two," },
            { "wait… what?! No", "wait", "what", "wait… what?!" },
            { "and so... yes", "and", "so", "and so..." },
            { "Тэр «сайн уу?» гэв", "сайн", "уу", "«сайн уу?»" },
            { "(see the map) here", "see", "map", "(see the map)" },
            { "他说：“你好吗？”然后", "你", "吗", "“你好吗？”" },
        }) do
            eq(c[4], taken(c[1], c[2], c[3]))
        end
    end)
    it("not a mark of another word", function()
        eq("the sea", taken("the sea—land and", "the", "sea"))
        eq("land or", taken("the sea—land or", "land", "or"))
        eq("he was—”", taken("he was—” she", "he", "was"))
        eq("the end.", taken("the end.1 Then", "the", "end"))
        eq("a", taken("a “word” here", "a", "a"))
        eq("read on", taken("read on ............ 12", "read", "on"))
        eq("read on", taken("read on............ 12", "read", "on"))
    end)
    it("a word KOReader cut in two", function()
        eq("really don’t", taken("I really don’t know", "really", "don"))
        eq("don’t know", taken("I don’t know", "t", "know"))
        eq("a sand-walker's", taken("a sand-walker's step, sir", "a", "sand"))
        eq("the dogs’", taken("the dogs’ tails", "the", "dogs"))
        eq("don’t", taken("I don’t, no", "don", "don", true))
        eq("Stop", taken("Stop, now", "Stop", "Stop", true))
    end)
    it("elements and paragraphs", function()
        local nodes = { { P, "He saw the " }, { P .. "/i[1]", "caravan" }, { P .. "/b[2]", ".”" },
                        { "/body[1]/DocFragment[2]/body[1]/p[2]", "“Next one" } }
        eq("He saw the caravan.”", taken(nodes, "He", "caravan"))
        eq("“Next one", taken(nodes, "Next", "one"))
        -- Spaces KOReader took along beyond the line's end.
        eq("the end.", taken("the end. Next", "the", "end. "))
    end)
end)
