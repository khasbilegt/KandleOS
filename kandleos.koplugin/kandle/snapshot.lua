--- Where you stopped, saved into the book's own DocSettings under "kandleos" on close and on suspend.
--- { v, saved, chapter, passage, page, pages, percent, seconds_left, empty }
local format = require("kandle/format")
local log = require("kandle/log")

local snapshot = {}

snapshot.KEY = "kandleos"

-- What this process saved, by path: the sidecar file is only flushed after the lockscreen is drawn.
local saved, last = {}, nil
local MIN_PAGES_READ = 5

local function chapter_of(ui, page)
    if not ui.toc then return end
    local position = ui.rolling and ui.document:getXPointer() or page
    local title = ui.toc:getTocTitleByPage(position)
    if title and title ~= "" then return title end
end

local function text_of_page(ui, page)
    local document = ui.document
    if ui.rolling then
        local Screen = require("device").screen
        local found = document:getTextFromPositions({ x = 0, y = 0 },
            { x = Screen:getWidth(), y = Screen:getHeight() }, true)
        return found and found.text
    end
    local lines = document:getPageText(page)
    if type(lines) ~= "table" then return end
    local words = {}
    for _, line in ipairs(lines) do
        for _, word in ipairs(line) do words[#words + 1] = word.word end
    end
    return table.concat(words, " ")
end

--- Seconds per page, only when reading statistics have seen enough of this book.
local function pace(ui)
    local stats = ui.statistics
    if not stats or not stats.settings or not stats.settings.is_enabled then return end
    local avg = stats.avg_time
    if not avg or avg ~= avg or avg <= 0 then return end
    if (stats.book_read_pages or 0) < MIN_PAGES_READ then return end
    return avg
end

function snapshot.take(ui)
    local page = ui:getCurrentPage()
    local pages = ui.document:getPageCount()
    local data = { v = 1, saved = os.time(), page = page, pages = pages }
    data.percent = pages > 0 and page / pages or nil
    local ok, chapter = log.try("chapter", chapter_of, ui, page)
    data.chapter = ok and chapter or nil
    local read, text = log.try("passage", text_of_page, ui, page)
    data.passage = read and format.passage(text, nil, data.chapter) or nil
    -- A reflowable book of one page with no text on it has nothing to read: it is never "Finished".
    if ui.rolling and pages <= 1 and read and not (text or ""):find("%S") then
        data.empty, data.percent = true, nil
    end
    local seconds = pace(ui)
    if seconds then data.seconds_left = math.floor(seconds * math.max(0, pages - page)) end
    return data
end

function snapshot.save(ui)
    if not ui or not ui.document or not ui.doc_settings then return end
    local data = snapshot.take(ui)
    ui.doc_settings:saveSetting(snapshot.KEY, data)
    last = ui.document.file
    saved[last] = data
end

local TYPES = { chapter = "string", passage = "string", percent = "number", seconds_left = "number",
    page = "number", pages = "number", saved = "number" }

--- A snapshot as read from a sidecar, without the fields of a wrong type; nil when it is no table.
function snapshot.clean(data)
    if type(data) ~= "table" then return end
    local out = {}
    for key, value in pairs(data) do
        if not TYPES[key] or type(value) == TYPES[key] then out[key] = value end
    end
    return out
end

--- The snapshot saved most recently in this process, and its book's path.
function snapshot.latest()
    if last then return saved[last], last end
end

--- The snapshot of a book: what was last saved, else what is in its sidecar.
function snapshot.read(path)
    if saved[path] then return saved[path] end
    local DocSettings = require("docsettings")
    if not DocSettings:hasSidecarFile(path) then return end
    return snapshot.clean(DocSettings:open(path):readSetting(snapshot.KEY))
end

return snapshot
