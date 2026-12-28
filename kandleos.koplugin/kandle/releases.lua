--- What versions of KandleOS there are: those on GitHub, and what each of them changed.
---   list() -> { { version, date, notes = { { text, bullet } }, build, update, full } }   newest first, from this
---             release's own CHANGELOG.md and what the last look() brought; build and files only from GitHub
---   newer() -> the newest of them if it is newer than what is installed, or nil
---   look(on_done) -> asks GitHub in a child: on_done(true) or on_done(nil, reason); joins one under way
---   cancel()      looked() -> when it last answered (os.time), or nil
---   daily() setDaily(on)   due() -> whether the daily look is due
--- update and full: { url, size }. The package itself is signed (kandle/update); this list is only told by GitHub.
local ffi = require("ffi")
local C = ffi.C
local json = require("rapidjson")
local log = require("kandle/log")
local format = require("kandle/release_notes")
local _ = require("kandle/gettext")

local releases = {}

local API = "https://api.github.com/repos/khasbilegt/KandleOS/releases?per_page=30"
local DAY = 24 * 60 * 60
local LIMIT = 2 * 1024 * 1024

local config = { url = API, cafile = "data/ca-bundle.crt" }
local job

--- For the tests: url, cafile, hosts (as kandle/fetch has them).
function releases.configure(o) for name, value in pairs(o) do config[name] = value end end
function releases.config() return config end

local function kept() return require("datastorage"):getDataDir() .. "/kandleos-releases.json" end

local function read(path)
    local file = io.open(path, "rb")
    if not file then return end
    local text = file:read(LIMIT)
    file:close()
    return text
end

--- What GitHub last said: { at, releases }, or an empty list.
local function told()
    local ok, saved = pcall(function() return json.decode(read(kept()) or "") end)
    if ok and type(saved) == "table" and type(saved.releases) == "table" then return saved end
    return { releases = {} }
end

local function save(list)
    local path = kept()
    local file = io.open(path .. ".tmp", "wb")
    if not file then return end
    local ok = file:write(json.encode({ at = os.time(), releases = list }))
    ok = file:close() and ok
    if ok then os.rename(path .. ".tmp", path) else os.remove(path .. ".tmp") end
end

function releases.looked() return tonumber(told().at) end

function releases.list()
    local list, by_version = {}, {}
    for _i, release in ipairs(told().releases) do
        if type(release) == "table" and release.version and type(release.notes) == "table" then
            list[#list + 1], by_version[release.version] = release, release
        end
    end
    local own = format.changelog(read(require("kandle/env").root .. "/CHANGELOG.md"))
    for _i, release in ipairs(own) do
        local known = by_version[release.version]
        if known then
            known.date = release.date -- the same day in every time zone
        else
            list[#list + 1] = release
        end
    end
    -- By date, then as they stand: both lists are newest first.
    for i, release in ipairs(list) do release.place = i end
    table.sort(list, function(a, b)
        if (a.date or "") ~= (b.date or "") then return (a.date or "") > (b.date or "") end
        return a.place < b.place
    end)
    return list
end

function releases.newer()
    local installed = require("kandle/update").installed()
    if installed.build == 0 then return end -- a development copy
    local first
    for _i, release in ipairs(told().releases) do
        if type(release) == "table" and type(release.build) == "number" and (not first or release.build > first.build) then
            first = release
        end
    end
    if first and first.build > installed.build then return first end
end

local REASONS = {
    network = _("GitHub could not be reached. Try again later."),
    insecure = _("The connection to GitHub was not safe. Check the date and time."),
    answer = _("GitHub gave no usable answer. Try again later."),
}
function releases.words(code) return REASONS[code] or REASONS.network end

function releases.cancel()
    if not job then return end
    local ended = job
    job = nil
    require("ui/uimanager"):unschedule(ended.poll)
    local ffiutil = require("ffi/util")
    ffiutil.terminateSubProcess(ended.pid)
    C.kill(ended.pid, 9)
    ffiutil.isSubProcessDone(ended.pid, true)
    C.close(ended.fd)
end

function releases.look(on_done)
    if job then
        job.listeners[#job.listeners + 1] = on_done
        return
    end
    local ffiutil = require("ffi/util")
    local UIManager = require("ui/uimanager")
    require("ffi/posix_h")
    pcall(ffi.cdef, "unsigned int alarm(unsigned int);")
    local pid, fd = ffiutil.runInSubProcess(function(_pid, out)
        C.alarm(90) -- whatever happens, it does not stay
        local pieces = {}
        local ok, code, detail = require("kandle/fetch").get(config.url, {
            cafile = config.cafile, hosts = config.hosts, limit = LIMIT, accept = "application/vnd.github+json",
            on_body = function(piece) pieces[#pieces + 1] = piece end,
        })
        local list = ok and format.parse(table.concat(pieces))
        if ok and not list then code, detail = "answer", "not a list" end
        ffiutil.writeToFD(out, list and "+" .. json.encode(list) or "-" .. code .. " " .. tostring(detail), true)
    end, true)
    if not pid then return on_done(nil, releases.words("network")) end
    local this = { pid = pid, fd = fd, text = "", listeners = { on_done } }
    job = this
    local function tell(...)
        for _i, listener in ipairs(this.listeners) do log.try("releases", listener, ...) end
    end
    local function drain()
        local available = ffiutil.getNonBlockingReadSize(fd)
        while available and available > 0 do
            local buffer = ffi.new("char[?]", available)
            local n = tonumber(C.read(fd, buffer, available))
            if n <= 0 then return end
            this.text = this.text .. ffi.string(buffer, n)
            available = ffiutil.getNonBlockingReadSize(fd)
        end
    end
    this.poll = function()
        if job ~= this then return end
        drain()
        if not ffiutil.isSubProcessDone(pid) then return UIManager:scheduleIn(0.5, this.poll) end
        drain()
        C.close(fd)
        job = nil
        local list
        if this.text:sub(1, 1) == "+" then
            local ok, all = pcall(json.decode, this.text:sub(2))
            list = ok and type(all) == "table" and all or nil
        end
        if list then
            log.try("releases", save, list)
            tell(true)
        else
            local code, detail = this.text:match("^%-(%a+) ?(.*)$")
            log.warn("no list of releases:", code or "no answer", detail or "")
            tell(nil, releases.words(code))
        end
    end
    UIManager:scheduleIn(0.5, this.poll)
end

function releases.daily() return G_reader_settings:nilOrTrue("kandleos_update_daily") end
function releases.setDaily(on)
    G_reader_settings:saveSetting("kandleos_update_daily", on and true or false)
    G_reader_settings:flush()
end

--- A clock that was put back does not put it off.
function releases.due()
    if not releases.daily() or require("kandle/update").installed().build == 0 then return false end
    local at = releases.looked()
    return not at or math.abs(os.time() - at) >= DAY
end

return releases
