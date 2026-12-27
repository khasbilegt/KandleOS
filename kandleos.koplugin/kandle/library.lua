--- The books folder: scan, metadata, covers, progress, recent order and the Library's filter.
local UIManager = require("ui/uimanager")
local DocSettings = require("docsettings")
local ffiutil = require("ffi/util")
local time = require("ui/time")
local lfs = require("libs/libkoreader-lfs")
local covers = require("kandle/covers")
local shelf = require("kandle/shelf")
local snapshot = require("kandle/snapshot")
local log = require("kandle/log")

local library = {}

local queue, queued, job = {}, {}, nil
local finished, flushed = {}, 0
local BATCH_SECONDS = 1
local listeners = {}
local MAX_DEPTH = 4
local TIMEOUT = 20 -- a cover takes 2 or 3 s on a Paperwhite 11, a huge dictionary over a minute

--- KOReader's home folder; on a Kindle without one, documents rather than the whole drive.
function library.booksDir()
    local set = G_reader_settings:readSetting("home_dir")
    if set then return set end
    local Device = require("device")
    local home = Device.home_dir or lfs.currentdir()
    if Device:isKindle() and lfs.attributes(home .. "/documents", "mode") == "directory" then
        return home .. "/documents"
    end
    return home
end

local function scan(dir, depth, out)
    local ok, iter, state = pcall(lfs.dir, dir)
    if not ok then return out end
    for entry in iter, state do
        if not entry:match("^%.") then
            local path = dir .. "/" .. entry
            local attr = lfs.attributes(path)
            if attr and attr.mode == "directory" then
                if depth < MAX_DEPTH and not shelf.skipDir(entry) then scan(path, depth + 1, out) end
            elseif attr and shelf.isBook(entry) then
                out[#out + 1] = { path = path, file = entry, mtime = attr.modification, size = attr.size }
            end
        end
    end
    return out
end

local function opened_times()
    local ReadHistory = require("readhistory")
    local times = {}
    for _, item in ipairs(ReadHistory.hist) do times[item.file] = item.time end
    return times
end

--- Fills title, author, cover, progress and snapshot into a scanned entry.
local function describe(book, times)
    local key = covers.key(book)
    local meta = covers.load(key)
    -- An extraction that did not finish (a restart, a crash of the engine) gets one more try.
    book.key, book.meta_ready = key, meta ~= nil and (not meta.failed or (meta.tries or 1) >= 2)
    meta = meta or {}
    -- Caches and sidecars written before the engine's error words were caught still hold them.
    local title = meta.title
    book.broken = meta.broken or shelf.errorTitle(title) or nil
    if book.broken then title = nil end
    book.title = title or shelf.titleFromFile(book.file)
    book.author = shelf.firstAuthor(meta.authors)
    book.cover = meta.cover
    book.synopsis = meta.synopsis
    -- A book the engine failed on is not opened again for this.
    book.described = meta.described or meta.failed or meta.broken or false
    book.pages = meta.pages
    book.opened = times[book.path] or times[ffiutil.realpath(book.path)]
    if DocSettings:hasSidecarFile(book.path) then
        local settings = DocSettings:open(book.path)
        -- A sidecar can parse and still hold anything: a wrong type must not stop Home.
        book.percent = tonumber(settings:readSetting("percent_finished"))
        book.snapshot = snapshot.clean(settings:readSetting("kandleos"))
        book.pages = tonumber(settings:readSetting("doc_pages")) or book.pages
        local summary = settings:readSetting("summary")
        if type(summary) == "table" and summary.status == "complete" then book.status = "finished" end
        -- Books opened once carry their own title, even before our extraction.
        local props = settings:readSetting("doc_props")
        local own = type(props) == "table" and type(props.title) == "string" and props.title or nil
        if shelf.errorTitle(own) then
            book.broken = true
        elseif not title and own and own ~= "" then
            book.title = own
        end
    end
    book.status = book.status or ((book.opened or book.percent) and "reading" or "new")
    -- A book with nothing in it has not been read, whatever its one page says.
    if book.snapshot and book.snapshot.empty then book.percent, book.status = nil, "new" end
    return book
end

local cache

--- All books, "Recent first": opened ones by time, then the unread by file date.
--- Scanned once, until library.refresh(). The list is the caller's; the entries are shared.
function library.books()
    if not cache then
        local times = opened_times()
        cache = scan(library.booksDir(), 1, {})
        for _, book in ipairs(cache) do describe(book, times) end
        table.sort(cache, shelf.recentFirst)
    end
    local list = {}
    for i, book in ipairs(cache) do list[i] = book end
    return list
end

--- Forget the scan: files, progress or history may have changed.
function library.refresh()
    cache = nil
end

--- "New", "Finished" or "N% left".
function library.progress(book)
    local format = require("kandle/format")
    local status = book.status ~= "new" and book.status or nil
    return format.progress(book.percent, status, require("kandle/gettext"))
end

--- How much of it is read, 0 to 1. 0 only for a book not begun, 1 only for a finished one.
function library.read(book)
    if book.status == "finished" or (book.percent or 0) >= 1 then return 1 end
    if book.status == "new" then return 0 end
    return math.max(0, book.percent or 0)
end

--- What the Library shows and in what order. The first of each is the default. Home, search and
--- books() are never filtered.
library.CHOICES = {
    show = {
        setting = "kandleos_show",
        { id = "all", label = "All books" }, { id = "new", label = "New" },
        { id = "reading", label = "Being read" }, { id = "finished", label = "Finished" },
    },
    sort = {
        setting = "kandleos_sort",
        { id = "recent", label = "Recent first" }, { id = "title", label = "Title" },
        { id = "author", label = "Author" },
    },
}
library.TYPE_SETTING = "kandleos_type"

--- The chosen entry of CHOICES[name].
function library.chosen(name)
    local choices = library.CHOICES[name]
    local id = G_reader_settings:readSetting(choices.setting)
    for _, choice in ipairs(choices) do
        if choice.id == id then return choice end
    end
    return choices[1]
end

--- The chosen type and the types that are on the Kindle. "all" when the saved one is no longer there.
function library.chosenType()
    local kinds = shelf.kinds(library.books())
    local set = G_reader_settings:readSetting(library.TYPE_SETTING)
    for _, kind in ipairs(kinds) do
        if kind == set then return kind, kinds end
    end
    return "all", kinds
end

function library.open(book)
    local ReaderUI = require("apps/reader/readerui")
    ReaderUI:showReader(book.path or book)
end

--- fn(books) gets the books whose metadata arrived: when the queue drains, or every few seconds
--- while it is long. Returns a function that unsubscribes.
function library.subscribe(fn)
    listeners[fn] = true
    return function() listeners[fn] = nil end
end

function library.busy() return job ~= nil or #queue > 0 end

local function notify()
    local books = finished
    finished, flushed = {}, os.time()
    for fn in pairs(listeners) do log.try("library listener", fn, books) end
end

local step

local function poll()
    if not job then return end
    if ffiutil.isSubProcessDone(job.pid) then
        local done = job
        -- queued[key] stays set: a result that could not be stored is not tried again before the next start.
        job = nil
        local found = { path = done.path }
        for _, book in ipairs(cache or {}) do
            if book.path == done.path then
                log.try("describe", describe, book, opened_times())
                found = book
            end
        end
        finished[#finished + 1] = found
        if #queue == 0 or os.time() - flushed >= BATCH_SECONDS then notify() end
        return step()
    end
    if time.monotonic() - job.started > time.s(TIMEOUT) then
        log.warn("extraction timed out", job.path)
        ffiutil.terminateSubProcess(job.pid)
    end
    UIManager:scheduleIn(0.2, poll)
end

step = function()
    if job or #queue == 0 then return end
    local book = table.remove(queue, 1)
    local path, key = book.path, book.key
    -- Extracted already: only the synopsis is wanted (library.ensureSynopsis).
    local work = book.meta_ready and "describe" or "extract"
    if work == "describe" then covers.markDescribed(key) else covers.markFailed(key) end
    local pid = ffiutil.runInSubProcess(function() covers[work](path, key) end)
    if not pid then
        queued[key] = nil
        log.warn("could not start extraction")
        if #finished > 0 then notify() end
        return step()
    end
    if #finished == 0 then flushed = os.time() end
    -- A clock that stands still while the Kindle sleeps, as the frozen child does.
    job = { pid = pid, path = path, key = key, started = time.monotonic() }
    UIManager:scheduleIn(0.2, poll)
end

--- Queues extraction for the books that lack it, small files first: a huge one must not hold up the rest.
--- `first`: they are on screen, so they go before all that waits, those already waiting too.
function library.ensureMetadata(books, first)
    local order = {}
    for i, book in ipairs(books) do order[i] = book end
    table.sort(order, function(a, b)
        if (a.size or 0) ~= (b.size or 0) then return (a.size or 0) < (b.size or 0) end
        return a.path < b.path
    end)
    local waiting = {}
    if first then
        for i, book in ipairs(queue) do waiting[book.key] = i end
    end
    local at = 1
    for _, book in ipairs(order) do
        if not book.meta_ready and (not queued[book.key] or waiting[book.key]) then
            if waiting[book.key] then
                for i, other in ipairs(queue) do
                    if other.key == book.key then table.remove(queue, i) break end
                end
            end
            queued[book.key] = true
            table.insert(queue, first and at or #queue + 1, book)
            at = at + 1
        end
    end
    UIManager:nextTick(step)
end

--- Queues the books extracted by a version that did not read synopses. New ones come with theirs.
function library.ensureSynopsis(books)
    for _, book in ipairs(books) do
        if book.meta_ready and not book.described and not queued[book.key] then
            queued[book.key] = true
            queue[#queue + 1] = book
        end
    end
    UIManager:nextTick(step)
end

return library
