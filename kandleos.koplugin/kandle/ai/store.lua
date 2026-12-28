--- The person's key and languages, and whether the AI is on at all. The key is nowhere but in one file of its
--- own, sealed (kandle/seal): not in the settings, a log or an error message. A computer on the USB cable can
--- read that file, but not the secret that opens it: that is on the Kindle's own partition, for root only.
--- So a copy of the USB drive cannot be opened. Whoever has root on this Kindle can, and so can someone who
--- changes KandleOS itself on that drive.
---   key() -> str|nil   saveKey(str) -> true | false, "invalid"|"write"   removeKey()   looksRight(str)
---   enabled() setEnabled(on)   webSearch() setWebSearch(on)
---   answerIn() setAnswerIn(name)   translateInto() setTranslateInto(name)   names as in LANGUAGES
local bit = require("bit")
local ffi = require("ffi")

local store = {}

store.LANGUAGES = { "Монгол", "English", "Русский", "中文", "日本語", "한국어", "Deutsch" }

--- The key as it would be saved: without the white space around what was typed or pasted.
local function trimmed(str)
    if type(str) ~= "string" then return nil end
    return (str:match("^%s*(.-)%s*$"))
end

function store.looksRight(str)
    local key = trimmed(str)
    return key ~= nil and #key >= 16 and #key <= 512 and not key:find("[^\33-\126]")
end

local MAGIC, PURPOSE = "KandleOS key 1\n", "kandleos-stored-key"
local state = "/var/local/kandleos"

--- For the tests: where the secret is.
function store.configure(opts) state = opts.state end

function store.path() return require("datastorage"):getSettingsDir() .. "/kandleos-claude-key" end
function store.secretPath() return state .. "/key-secret" end

local function read(path)
    local file = io.open(path, "rb")
    if not file then return nil end
    local text = file:read(1024)
    file:close()
    return text
end

local function random(n)
    local file = assert(io.open("/dev/urandom", "rb"))
    local bytes = file:read(n)
    file:close()
    assert(bytes and #bytes == n, "no random bytes")
    return bytes
end

--- A new file that is at no moment open to others, on the disk when this returns true.
local function write(path, data)
    local ffiutil = require("ffi/util") -- brings the declarations of open, write and close
    require("ffi/posix_h")
    local C = ffi.C
    os.remove(path) -- an old file would keep its mode
    local exclusive = ffi.os == "OSX" and 0x800 or 0x80
    -- The mode is a variadic argument: without the cast it would be passed as a double.
    local fd = C.open(path, bit.bor(C.O_WRONLY, C.O_CREAT, exclusive), ffi.cast("int", 384)) -- 0600
    if fd < 0 then return false end
    local ok = tonumber(C.write(fd, data, #data)) == #data and ffiutil.fsyncOpenedFile(fd, true)
    ok = C.close(fd) == 0 and ok
    if not ok then os.remove(path) end
    return ok and true or false
end

--- Zeros over what is there, so that a deleted file's blocks do not hold the key.
local function wipe(path)
    local file = io.open(path, "r+b")
    if not file then return end
    local size = file:seek("end")
    file:seek("set", 0)
    file:write(("\0"):rep(size))
    file:flush()
    require("ffi/util").fsyncOpenedFile(file)
    file:close()
end

--- The secret of this Kindle; made when there is none and `make` is set.
local function secret(make)
    local path = store.secretPath()
    local found = read(path)
    if found and #found == 32 then return found end
    if not make then return nil end
    local lfs = require("libs/libkoreader-lfs")
    if lfs.attributes(state, "mode") ~= "directory" then lfs.mkdir(state) end
    local fresh, part = random(32), path .. ".tmp"
    if not (write(part, fresh) and os.rename(part, path)) then
        os.remove(part)
        return nil
    end
    require("ffi/util").fsyncDirectory(path)
    return fresh
end

--- The key in the file, and whether it lay there as it is (version 0.5 and before).
local function load(path)
    local text = read(path)
    if not text then return nil end
    if text:sub(1, #MAGIC) == MAGIC then
        local with = secret()
        local key = with and require("kandle/seal").open(with, PURPOSE, text:sub(#MAGIC + 1))
        return store.looksRight(key) and key or nil
    end
    if store.looksRight(text) then return trimmed(text), true end
end

--- The key, or nil. One that an earlier version left open is sealed on the way.
function store.key()
    local path = store.path()
    local key, bare = load(path)
    local part = path .. ".tmp"
    if key then
        wipe(part) -- of a save that was cut off before it counted
        os.remove(part)
    else
        -- saveKey was cut off between wiping the old file and renaming the new one.
        key, bare = load(part)
        if key and os.rename(part, path) then require("ffi/util").fsyncDirectory(path) end
    end
    if key and bare and not store.saveKey(key) then
        require("kandle/log").warn("the AI key could not be sealed") -- it still works
    end
    return key
end

function store.saveKey(str)
    if not store.looksRight(str) then return false, "invalid" end
    local with = secret(true)
    if not with then return false, "write" end
    local seal = require("kandle/seal")
    local path = store.path()
    local part = path .. ".tmp"
    if not write(part, MAGIC .. seal.close(with, PURPOSE, random(seal.NONCE), trimmed(str))) then return false, "write" end
    require("ffi/util").fsyncDirectory(path) -- its name too, before the old one goes
    wipe(path)
    if not os.rename(part, path) then return false, "write" end
    require("ffi/util").fsyncDirectory(path)
    return true
end

function store.removeKey()
    local path = store.path()
    for _, file in ipairs({ path .. ".tmp", path, store.secretPath() }) do
        wipe(file)
        os.remove(file)
    end
    local ffiutil = require("ffi/util")
    ffiutil.fsyncDirectory(require("datastorage"):getSettingsDir())
    ffiutil.fsyncDirectory(state)
end

--- On until switched off. Off, nothing of it is offered over a book and ai.ask sends nothing.
function store.enabled() return G_reader_settings:nilOrTrue("kandleos_ai") end
function store.setEnabled(on)
    G_reader_settings:saveSetting("kandleos_ai", on and true or false)
    G_reader_settings:flush() -- at once: off must stay off after a crash
end

--- On until switched off: Explain and Ask may look something up on the web.
function store.webSearch() return G_reader_settings:nilOrTrue("kandleos_ai_web") end
function store.setWebSearch(on)
    G_reader_settings:saveSetting("kandleos_ai_web", on and true or false)
    G_reader_settings:flush()
end

local function language(setting, default)
    local saved = G_reader_settings:readSetting(setting)
    for _, name in ipairs(store.LANGUAGES) do
        if saved == name then return name end
    end
    return default
end

local function set_language(setting, name)
    for _, known in ipairs(store.LANGUAGES) do
        if name == known then G_reader_settings:saveSetting(setting, name) end
    end
end

function store.answerIn() return language("kandleos_ai_answer_in", "English") end
function store.setAnswerIn(name) set_language("kandleos_ai_answer_in", name) end
function store.translateInto() return language("kandleos_ai_translate_into", "Монгол") end
function store.setTranslateInto(name) set_language("kandleos_ai_translate_into", name) end

return store
