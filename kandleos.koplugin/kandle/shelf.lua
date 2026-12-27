--- Pure rules of the bookshelf: what is a book, names, order.
local shelf = {}

local EXTENSIONS = {
    epub = true, pdf = true, mobi = true, azw = true, azw3 = true, fb2 = true, cbz = true,
    cbr = true, djvu = true, txt = true, rtf = true, docx = true,
}

-- The Kindle writes this itself; KOReader and jailbreak tools keep text files in their folders.
local NOT_BOOKS = { ["my clippings.txt"] = true }
local NOT_BOOK_DIRS = {
    dictionaries = true, screenshots = true, koreader = true, kandleos = true, extensions = true,
    system = true, fonts = true, linkfonts = true, linkss = true, linkreader = true, screensaver = true,
    screensavers = true, mrpackages = true, libkh = true, usbnet = true, kmc = true, mkk = true,
}

function shelf.isBook(name)
    local lower = name:lower()
    if NOT_BOOKS[lower] then return false end
    if lower:match("_crash_.*%.txt$") then return false end -- reports of Amazon's own programs
    if lower:match("%.fb2%.zip$") then return true end
    local ext = lower:match("%.([^%.]+)$")
    return ext ~= nil and EXTENSIONS[ext] == true
end

--- The type of a book, from its name: "epub", "pdf", "fb2" also for .fb2.zip.
function shelf.kind(name)
    local lower = name:lower()
    if lower:match("%.fb2%.zip$") then return "fb2" end
    return lower:match("%.([^%.]+)$")
end

--- The types among these books, each once: EPUB and PDF first, the rest by their letters.
function shelf.kinds(books)
    local seen, out = {}, {}
    for _, book in ipairs(books) do
        local kind = shelf.kind(book.file)
        if kind and not seen[kind] then
            seen[kind] = true
            out[#out + 1] = kind
        end
    end
    local first = { epub = 1, pdf = 2 }
    table.sort(out, function(a, b)
        local x, y = first[a] or 3, first[b] or 3
        if x ~= y then return x < y end
        return a < b
    end)
    return out
end

function shelf.skipDir(name)
    return name:match("%.sdr$") ~= nil or NOT_BOOK_DIRS[name:lower()] == true
end

function shelf.titleFromFile(name)
    return (name:gsub("%.fb2%.zip$", ""):gsub("%.[^%.]+$", ""):gsub("_", " "))
end

--- What the engine writes as the title of a file it could not read.
function shelf.errorTitle(title)
    return type(title) == "string" and title:find("^ERROR: Error reading") ~= nil
end

--- KOReader joins several authors with newlines; we show the first.
function shelf.firstAuthor(authors)
    if not authors then return end
    return authors:match("^[^\n]+")
end

function shelf.recentFirst(a, b)
    if (a.opened ~= nil) ~= (b.opened ~= nil) then return a.opened ~= nil end
    if a.opened and a.opened ~= b.opened then return a.opened > b.opened end
    if (a.mtime or 0) ~= (b.mtime or 0) then return (a.mtime or 0) > (b.mtime or 0) end
    return (a.path or "") < (b.path or "")
end

return shelf
