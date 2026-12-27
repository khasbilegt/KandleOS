--- Our own metadata and cover cache, filled through DocumentRegistry in a subprocess, one book at a
--- time, so the screen never freezes. Independent of the CoverBrowser plugin.
local DataStorage = require("datastorage")
local lfs = require("libs/libkoreader-lfs")
local md5 = require("ffi/sha2").md5
local log = require("kandle/log")

local covers = {}

local MAX_W, MAX_H = 420, 630

local function dir()
    local path = DataStorage:getDataDir() .. "/cache/kandleos"
    lfs.mkdir(DataStorage:getDataDir() .. "/cache")
    lfs.mkdir(path)
    return path
end

function covers.key(book)
    return md5(("%s|%d|%d"):format(book.path, book.mtime or 0, book.size or 0))
end

local function meta_file(key) return dir() .. "/" .. key .. ".lua" end
local function image_file(key) return dir() .. "/" .. key .. ".png" end

--- { title, authors, pages, synopsis, described, has_cover, failed, tries, broken } or nil when not extracted
--- yet. described: the synopsis was looked for (caches of earlier versions have none).
function covers.load(key)
    local chunk = loadfile(meta_file(key))
    if not chunk then return end
    setfenv(chunk, {})
    local ok, meta = pcall(chunk)
    if not ok or type(meta) ~= "table" then return end
    if meta.has_cover then meta.cover = image_file(key) end
    return meta
end

local function store(key, meta)
    local f = io.open(meta_file(key), "w")
    if not f then return end
    f:write("return {\n")
    for k, v in pairs(meta) do
        if type(v) == "string" then
            f:write(("  %s = %q,\n"):format(k, v))
        else
            f:write(("  %s = %s,\n"):format(k, tostring(v)))
        end
    end
    f:write("}\n")
    f:close()
end

--- Marked first, so a book that crashes the engine is not tried again and again. Counts the tries;
--- a marker without a count (earlier versions) is one.
function covers.markFailed(key)
    local old = covers.load(key)
    store(key, { failed = true, tries = (old and old.failed and (old.tries or 1) or 0) + 1 })
end

local SYNOPSIS = 400 -- characters: more than any place shows

--- What the book says about itself, as plain text on one line, or nil.
local function synopsis(props)
    local text = props.description
    if type(text) ~= "string" then return end
    local util = require("util")
    text = util.fixUtf8(util.htmlToPlainTextIfHtml(text), ""):gsub("\194\160", " "):gsub("%s+", " ")
    text = text:match("^%s*(.-)%s*$")
    if text == "" then return end
    local chars = util.splitToChars(text)
    return #chars > SYNOPSIS and table.concat(chars, "", 1, SYNOPSIS) or text
end

--- Before covers.describe: a book that crashes the engine there keeps what is known and is not asked again.
function covers.markDescribed(key)
    local meta = covers.load(key)
    if not meta then return end
    meta.cover, meta.described = nil, true
    store(key, meta)
end

--- Only the synopsis, for a book extracted before synopses were read. Runs in the subprocess.
function covers.describe(path, key)
    local meta = covers.load(key)
    local document = meta and require("document/documentregistry"):openDocument(path)
    if not document then return end
    if document.loadDocument then document:loadDocument(false) end
    if not document.is_locked then
        local ok, found = pcall(synopsis, document:getProps() or {})
        meta.synopsis = ok and found or nil
    end
    document:close()
    meta.cover, meta.described = nil, true
    store(key, meta)
end

--- Runs in the subprocess.
function covers.extract(path, key)
    local DocumentRegistry = require("document/documentregistry")
    local Blitbuffer = require("ffi/blitbuffer")
    local RenderImage = require("ui/renderimage")
    local document = DocumentRegistry:openDocument(path)
    if not document then return end
    local meta = { described = true }
    if document.loadDocument then document:loadDocument(false) end
    if not document.is_locked then
        local props = document:getProps() or {}
        meta.title = props.title ~= "" and props.title or nil
        if require("kandle/shelf").errorTitle(meta.title) then meta.title, meta.broken = nil, true end
        meta.authors = props.authors ~= "" and props.authors or nil
        local told, words = pcall(synopsis, props)
        meta.synopsis = told and words or nil
        if not document.loadDocument then meta.pages = document:getPageCount() end
        local ok, image = false, nil
        if not meta.broken then ok, image = pcall(document.getCoverPageImage, document) end
        if ok and image then
            local w, h = image:getWidth(), image:getHeight()
            local zoom = math.min(1, MAX_W / w, MAX_H / h)
            if zoom < 1 then
                w, h = math.floor(w * zoom), math.floor(h * zoom)
                image = RenderImage:scaleBlitBuffer(image, w, h)
            end
            local grey = Blitbuffer.new(w, h, Blitbuffer.TYPE_BB8)
            grey:fill(Blitbuffer.COLOR_WHITE)
            grey:blitFrom(image, 0, 0, 0, 0, w, h)
            meta.has_cover = grey:writePNG(image_file(key)) and true or nil
            grey:free()
            image:free()
        end
    end
    document:close()
    store(key, meta)
    log.info("extracted", path)
end

return covers
