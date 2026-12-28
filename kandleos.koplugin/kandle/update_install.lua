--- Checks a package and unpacks it into the slot that is not running. Runs in a forked child.
--- The running slot is only read. Whenever it stops, the running release is as it was, and what is left
--- beside it is cleared away at the next try.
local ffi = require("ffi")
local C = ffi.C
require("ffi/posix_h")
local lfs = require("libs/libkoreader-lfs")
local ffiutil = require("ffi/util")
local crypto = require("kandle/update_crypto")
local format = require("kandle/update_format")

pcall(ffi.cdef, "void sync(void);")
pcall(ffi.cdef, "int posix_fadvise(int, long, long, int);")
pcall(ffi.cdef, "int chmod(const char *, unsigned int);")

local install = {}

local CHUNK = 65536
local CLUSTER = 32768          -- what a small file may cost on FAT
local RESERVE = 50 * 1024 * 1024
local DONTNEED = 4             -- POSIX_FADV_DONTNEED on Linux

--- Removes a folder and what is in it, without following links.
function install.purge(path)
    local mode = lfs.symlinkattributes(path, "mode")
    if not mode then return true end
    if mode ~= "directory" then return os.remove(path) end
    local entries = {}
    for entry in lfs.dir(path) do
        if entry ~= "." and entry ~= ".." then entries[#entries + 1] = entry end
    end
    for _, entry in ipairs(entries) do install.purge(path .. "/" .. entry) end
    return lfs.rmdir(path)
end

local function read_file(path, max)
    local f = io.open(path, "rb")
    if not f then return end
    local data = f:read(max or "*a")
    f:close()
    return data
end

--- `code` is one of those kandle/update.lua has words for.
local function refuse(code) error({ code = code }) end

--- o: package, running (slot folder), other (slot folder), build (the running one), trial (file),
--- expected (the build that was announced, if any), key (32 bytes), report(phase, percent), alive(), free() (tests), at(step) (tests).
local function run(o)
    local alive, report = o.alive or function() return true end, o.report or function() end
    local at = o.at or function() end
    local function going() if not alive() then refuse("stopped") end end

    local package_file = io.open(o.package, "rb")
    if not package_file then refuse("damaged") end
    local signature, text, data_at = format.header(package_file)
    if not signature then refuse("format") end
    -- Before anything else is believed or written.
    local raw = crypto.unbase64(signature)
    if not raw or not crypto.verify(o.key, raw, format.SIGNED .. text) then refuse("signature") end
    local manifest, why = format.manifest(text)
    if not manifest then refuse(why) end
    if manifest.build <= o.build then refuse("old") end
    if o.expected and manifest.build ~= o.expected then refuse("damaged") end -- another release under this one's name
    -- Not yet known to be good: the other slot is the way back.
    if lfs.attributes(o.trial, "mode") then refuse("trial") end
    assert(o.other ~= o.running and o.other ~= "" and o.running ~= "", "slots")

    local files, packed, needed, total = manifest.files, 0, 0, 0
    local by_path = {}
    for _, file in ipairs(files) do
        by_path[file.path] = file
        if not file.here then
            file.at = data_at + packed
            packed = packed + file.size
        end
        total = total + file.size
        needed = needed + math.ceil(file.size / CLUSTER) * CLUSTER
    end
    if package_file:seek("end") ~= data_at + packed then refuse("damaged") end
    local release = by_path["release"]
    if not (release and not release.here and release.size < 100 and by_path["session.sh"]
            and by_path["koreader/reader.lua"]) then
        refuse("format")
    end

    local new = o.other .. ".new"
    o.ours = true -- from here on there is something of ours to tidy
    if not install.purge(new) then refuse("write") end
    local parent = o.other:match("^(.*)/[^/]+$")
    local free = o.free and o.free() or select(3, ffiutil.df(parent))
    if not free or free < needed + (o.reserve or RESERVE) then refuse("space") end

    local done, shown = 0, nil
    local function progress(phase, whole)
        local percent = whole > 0 and math.min(99, math.floor(done * 100 / whole)) or 0
        if phase .. percent ~= shown then
            shown = phase .. percent
            report(phase, percent)
        end
    end

    --- Feeds `size` bytes of an open file to `take`; returns their SHA-256.
    local function stream(source, size, phase, whole, take)
        local hash, left = crypto.sha256(), size
        while left > 0 do
            going()
            local chunk = source:read(math.min(CHUNK, left))
            if not chunk then return end
            left = left - #chunk
            hash:add(chunk)
            if take then take(chunk) end
            done = done + #chunk
            progress(phase, whole)
        end
        return hash:hex()
    end

    local function running_copy(file)
        local path = o.running .. "/" .. file.path
        local attr = lfs.attributes(path)
        if not attr or attr.mode ~= "file" or attr.size ~= file.size then return end
        return io.open(path, "rb"), path
    end

    -- Everything that can be refused is, before the first byte is written.
    progress("checking", total)
    for _, file in ipairs(files) do
        if file.here then
            local source = running_copy(file)
            local sha = source and stream(source, file.size, "checking", total)
            if source then source:close() end
            if sha ~= file.sha then refuse("full") end
        else
            package_file:seek("set", file.at)
            if stream(package_file, file.size, "checking", total) ~= file.sha then refuse("damaged") end
        end
    end
    package_file:seek("set", release.at)
    local says = format.release(package_file:read(release.size))
    if not says or says.version ~= manifest.version or says.build ~= manifest.build then refuse("damaged") end

    if not lfs.mkdir(new) then refuse("write") end
    local made = {}
    local function folders(path)
        local from = 0
        while true do
            from = path:find("/", from + 1, true)
            if not from then return end
            local folder = new .. "/" .. path:sub(1, from - 1)
            if not made[folder] then
                if not lfs.mkdir(folder) then refuse("write") end
                made[folder] = true
            end
        end
    end

    --- Writes a whole file and waits for the storage to have it.
    local function write(path, fill)
        local target = io.open(path, "wb")
        if not target then refuse("write") end
        local ok = true
        fill(function(chunk) ok = target:write(chunk) and ok end)
        ok = ok and target:flush() and ffiutil.fsyncOpenedFile(target)
        if not (target:close() and ok) then refuse("write") end
    end

    done = 0
    local whole = 2 * total -- written, then read back
    for _, file in ipairs(files) do
        folders(file.path)
        local path, mode = new .. "/" .. file.path, 493 -- 0755; FAT keeps no modes
        write(path, function(put)
            local source = package_file
            if file.here then
                local from
                source, from = running_copy(file)
                if not source then refuse("full") end
                -- Modes matter off FAT only; a package carries none.
                local perms = lfs.attributes(from, "permissions")
                if perms and not perms:find("x") then mode = 420 end
            else
                source:seek("set", file.at)
            end
            local sha = stream(source, file.size, "copying", whole, put)
            if file.here then source:close() end
            if sha ~= file.sha then refuse(file.here and "full" or "damaged") end
        end)
        C.chmod(path, mode)
        at("file")
    end
    package_file:close()
    C.sync()
    at("written")

    for _, file in ipairs(files) do
        local source = io.open(new .. "/" .. file.path, "rb")
        if not source then refuse("write") end
        -- Read from the storage, not from memory.
        pcall(function() C.posix_fadvise(C.fileno(source), 0, 0, DONTNEED) end)
        local sha = stream(source, file.size, "copying", whole)
        local longer = source:read(1)
        source:close()
        if sha ~= file.sha or longer then refuse("write") end
    end
    C.sync()
    write(new .. "/ready", function(put) put(crypto.digest(text) .. "\n") end)
    C.sync()
    at("ready")

    -- Without "ready" a half-removed old slot can never be switched to.
    os.remove(o.other .. "/ready")
    C.sync()
    if not install.purge(o.other) then refuse("write") end
    at("removed")
    if not os.rename(new, o.other) then refuse("write") end
    ffiutil.fsyncDirectory(parent)
    C.sync()
    return manifest
end

--- The manifest of what is now in the other slot, or nil and a code. A test's `at` may throw
--- "interrupted" to stand for a power cut: then nothing is tidied.
function install.run(o)
    o.ours = false
    local ok, result = pcall(run, o)
    if ok then return result end
    if type(result) == "table" and result.code then
        if o.ours then install.purge(o.other .. ".new") end
        return nil, result.code
    end
    if tostring(result):find("interrupted", 1, true) then return nil, "interrupted" end
    print("KandleOS update:", tostring(result))
    if o.ours then install.purge(o.other .. ".new") end
    return nil, "write"
end

install.readFile = read_file

return install
