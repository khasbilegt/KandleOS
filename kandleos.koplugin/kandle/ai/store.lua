--- The person's key and languages, and whether the AI is on at all. The key is in one file of its own, readable by its owner only, and
--- nowhere else: not in the settings, a log or an error message.
---   key() -> str|nil   saveKey(str) -> true | false, "invalid"|"write"   removeKey()   looksRight(str)
---   enabled() setEnabled(on)   webSearch() setWebSearch(on)
---   answerIn() setAnswerIn(name)   translateInto() setTranslateInto(name)   names as in LANGUAGES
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

function store.path() return require("datastorage"):getSettingsDir() .. "/kandleos-claude-key" end

function store.key()
    local file = io.open(store.path(), "rb")
    if not file then return nil end
    local text = file:read(1024)
    file:close()
    return store.looksRight(text) and trimmed(text) or nil
end

function store.saveKey(str)
    if not store.looksRight(str) then return false, "invalid" end
    local ffiutil = require("ffi/util") -- brings the declarations of open, write and close
    require("ffi/posix_h")
    local C = ffi.C
    local path, key = store.path(), trimmed(str)
    local part = path .. ".tmp"
    os.remove(part) -- an old file would keep its mode
    local exclusive = ffi.os == "OSX" and 0x800 or 0x80
    -- The mode is given to open(), so the file is at no moment open to others. It is a variadic argument:
    -- without the cast it would be passed as a double.
    local fd = C.open(part, bit.bor(C.O_WRONLY, C.O_CREAT, exclusive), ffi.cast("int", 384)) -- 0600
    if fd < 0 then return false, "write" end
    local ok = tonumber(C.write(fd, key, #key)) == #key and ffiutil.fsyncOpenedFile(fd, true)
    ok = C.close(fd) == 0 and ok
    if not (ok and os.rename(part, path)) then
        os.remove(part)
        return false, "write"
    end
    ffiutil.fsyncDirectory(path)
    return true
end

function store.removeKey()
    local path = store.path()
    os.remove(path .. ".tmp")
    os.remove(path)
    require("ffi/util").fsyncDirectory(require("datastorage"):getSettingsDir())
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
