--- The .kandle package file (docs: the header of kandle/update.lua). Text only: no files are touched.
--- No KOReader modules: the specs load this on bare luajit.
local format = {}

format.MAGIC = "KANDLEOS-UPDATE 1"
format.SIGNED = "KandleOS update 1\n" -- put before the manifest bytes in what is signed
format.MAX_MANIFEST = 8 * 1024 * 1024

local MAX_FILES = 100000

--- A line of at most `max` bytes ended by \n, without it; nil otherwise.
local function line(file, max)
    local out = {}
    while #out <= max do
        local c = file:read(1)
        if not c then return end
        if c == "\n" then return table.concat(out) end
        out[#out + 1] = c
    end
end

--- Reads the start of an open package: signature (base64), manifest bytes, offset of the file data.
function format.header(file)
    if line(file, #format.MAGIC) ~= format.MAGIC then return end
    local signature = line(file, 100)
    local digits = signature and line(file, 8)
    local length = digits and digits:match("^[1-9]%d*$") and tonumber(digits)
    if not length or length > format.MAX_MANIFEST then return end
    local manifest = file:read(length)
    if not manifest or #manifest ~= length then return end
    return signature, manifest, file:seek("cur")
end

--- Relative to the slot, inside it, and a name FAT keeps as written.
function format.goodPath(path)
    if path == "" or path:find("[%z\1-\31\127\\]") or path:sub(1, 1) == "/" then return false end
    for part in (path .. "/"):gmatch("([^/]*)/") do
        -- ".." and "." end in a dot too.
        if part == "" or part:find("[%. ]$") then return false end
    end
    return true
end

local function version_ok(v) return v and #v <= 32 and v:match("^[%w][%w%.%+%-_]*$") ~= nil end
local function build_of(s) return s and #s <= 15 and s:match("^%d+$") and tonumber(s) or nil end

--- "release": the version on line 1, the build on line 2. nil if it is not that.
function format.release(text)
    local version, build = (text or ""):match("^([^\n]*)\n(%d+)\n?$")
    if not version_ok(version) or not build_of(build) then return end
    return { version = version, build = build_of(build) }
end

--- { version, build, files = { { sha, size, here, path } } }, or nil and "format" or "damaged".
--- `here`: not in the package, the same as in the running slot.
function format.manifest(text)
    if text:sub(-1) ~= "\n" then return nil, "format" end
    local lines = text:gmatch("([^\n]*)\n")
    local version = (lines() or ""):match("^version (.+)$")
    local build = build_of((lines() or ""):match("^build (.+)$"))
    if not version_ok(version) or not build then return nil, "format" end
    local files, taken, folders = {}, {}, {}
    for entry in lines do
        local sha, size, mark, path = entry:match("^(%x+) (%d+) ([+=]) (.*)$")
        if not sha or #sha ~= 64 or sha:find("%u") or #size > 12 or #files >= MAX_FILES then return nil, "format" end
        if not format.goodPath(path) then return nil, "damaged" end
        -- A duplicate ignoring case: also a file where a folder has to be. "ready" is the installer's.
        local lower = path:lower()
        if taken[lower] or folders[lower] or lower == "ready" then return nil, "damaged" end
        taken[lower] = true
        local at = 0
        while true do
            at = lower:find("/", at + 1, true)
            if not at then break end
            local folder = lower:sub(1, at - 1)
            if taken[folder] or folder == "ready" then return nil, "damaged" end
            folders[folder] = true
        end
        files[#files + 1] = { sha = sha, size = tonumber(size), here = mark == "=", path = path }
    end
    return { version = version, build = build, files = files }
end

return format
