--- The time zone. The Kindle's clock runs in UTC and its zone may be missing, so the reader can choose
--- one. The choice is applied to the whole process (TZ and tzset): os.date, statistics and the log follow.
local log = require("kandle/log")
local _ = require("kandle/gettext")

local clock = {}
clock.SETTING = "kandle_time_zone" -- unset: nothing chosen; "kindle"; or a zone's id below

-- Where Amazon's system keeps its zone (/etc/localtime is said to point at `tz`); the specs swap them.
clock.files = {
    tz = "/var/local/system/tz", var = "/var/local/system/tzVar", localtime = "/etc/localtime",
}
--- The choice as one line for system/session.sh, in the data folder.
clock.EXPORT = "kandle_tz"

-- id (the IANA name), place, POSIX rule, minutes east of UTC, and the same in summer where it differs.
-- The rules are the last lines of the zone files of tzdata 2026f, with transition hours kept within
-- what older C libraries read. Ordered by offset.
clock.zones = {
    { "Etc/GMT+12", _("Baker Island"), "<-12>12", -720 },
    { "Pacific/Pago_Pago", _("Pago Pago"), "SST11", -660 },
    { "Pacific/Honolulu", _("Honolulu"), "HST10", -600 },
    { "America/Adak", _("Adak"), "HST10HDT,M3.2.0,M11.1.0", -600, -540 },
    { "Pacific/Marquesas", _("Marquesas Islands"), "<-0930>9:30", -570 },
    { "America/Anchorage", _("Anchorage"), "AKST9AKDT,M3.2.0,M11.1.0", -540, -480 },
    { "America/Los_Angeles", _("Los Angeles"), "PST8PDT,M3.2.0,M11.1.0", -480, -420 },
    { "America/Denver", _("Denver"), "MST7MDT,M3.2.0,M11.1.0", -420, -360 },
    { "America/Phoenix", _("Phoenix"), "MST7", -420 },
    { "America/Chicago", _("Chicago"), "CST6CDT,M3.2.0,M11.1.0", -360, -300 },
    { "America/Mexico_City", _("Mexico City"), "CST6", -360 },
    { "America/New_York", _("New York"), "EST5EDT,M3.2.0,M11.1.0", -300, -240 },
    { "America/Bogota", _("Bogotá, Lima"), "<-05>5", -300 },
    { "America/Halifax", _("Halifax"), "AST4ADT,M3.2.0,M11.1.0", -240, -180 },
    { "America/Caracas", _("Caracas"), "<-04>4", -240 },
    { "America/Santiago", _("Santiago"), "<-04>4<-03>,M9.1.6/24,M4.1.6/24", -240, -180 },
    { "America/St_Johns", _("St John's"), "NST3:30NDT,M3.2.0,M11.1.0", -210, -150 },
    { "America/Sao_Paulo", _("São Paulo"), "<-03>3", -180 },
    { "America/Argentina/Buenos_Aires", _("Buenos Aires"), "<-03>3", -180 },
    { "America/Miquelon", _("Miquelon"), "<-03>3<-02>,M3.2.0,M11.1.0", -180, -120 },
    { "America/Nuuk", _("Nuuk"), "<-02>2<-01>,M3.5.0/0,M10.5.0/0", -120, -60 },
    { "America/Noronha", _("Fernando de Noronha"), "<-02>2", -120 },
    { "Atlantic/Azores", _("Azores"), "<-01>1<+00>,M3.5.0/0,M10.5.0/1", -60, 0 },
    { "Atlantic/Cape_Verde", _("Cape Verde"), "<-01>1", -60 },
    { "Etc/UTC", _("UTC"), "UTC0", 0 },
    { "Atlantic/Reykjavik", _("Reykjavík, Accra"), "GMT0", 0 },
    { "Europe/London", _("London"), "GMT0BST,M3.5.0/1,M10.5.0", 0, 60 },
    { "Europe/Berlin", _("Berlin, Paris"), "CET-1CEST,M3.5.0,M10.5.0/3", 60, 120 },
    { "Africa/Lagos", _("Lagos"), "WAT-1", 60 },
    { "Europe/Athens", _("Athens, Kyiv"), "EET-2EEST,M3.5.0/3,M10.5.0/4", 120, 180 },
    { "Africa/Cairo", _("Cairo"), "EET-2EEST,M4.5.5/0,M10.5.4/24", 120, 180 },
    { "Africa/Johannesburg", _("Johannesburg"), "SAST-2", 120 },
    { "Asia/Jerusalem", _("Jerusalem"), "IST-2IDT,M3.4.4/24,M10.5.0", 120, 180 },
    { "Asia/Beirut", _("Beirut"), "EET-2EEST,M3.5.0/0,M10.5.0/0", 120, 180 },
    { "Europe/Istanbul", _("Istanbul"), "<+03>-3", 180 },
    { "Europe/Moscow", _("Moscow"), "MSK-3", 180 },
    { "Asia/Riyadh", _("Riyadh, Baghdad"), "<+03>-3", 180 },
    { "Africa/Nairobi", _("Nairobi"), "EAT-3", 180 },
    { "Asia/Tehran", _("Tehran"), "<+0330>-3:30", 210 },
    { "Asia/Dubai", _("Dubai"), "<+04>-4", 240 },
    { "Asia/Kabul", _("Kabul"), "<+0430>-4:30", 270 },
    { "Asia/Karachi", _("Karachi"), "PKT-5", 300 },
    { "Asia/Tashkent", _("Tashkent"), "<+05>-5", 300 },
    { "Asia/Almaty", _("Almaty"), "<+05>-5", 300 },
    { "Asia/Kolkata", _("Delhi, Mumbai"), "IST-5:30", 330 },
    { "Asia/Kathmandu", _("Kathmandu"), "<+0545>-5:45", 345 },
    { "Asia/Dhaka", _("Dhaka"), "<+06>-6", 360 },
    { "Asia/Yangon", _("Yangon"), "<+0630>-6:30", 390 },
    { "Asia/Bangkok", _("Bangkok, Hanoi"), "<+07>-7", 420 },
    { "Asia/Jakarta", _("Jakarta"), "WIB-7", 420 },
    { "Asia/Hovd", _("Hovd"), "<+07>-7", 420 },
    { "Asia/Ulaanbaatar", _("Ulaanbaatar"), "<+08>-8", 480 },
    { "Asia/Shanghai", _("Beijing, Shanghai"), "CST-8", 480 },
    { "Asia/Hong_Kong", _("Hong Kong"), "HKT-8", 480 },
    { "Asia/Singapore", _("Singapore"), "<+08>-8", 480 },
    { "Australia/Perth", _("Perth"), "AWST-8", 480 },
    { "Australia/Eucla", _("Eucla"), "<+0845>-8:45", 525 },
    { "Asia/Tokyo", _("Tokyo"), "JST-9", 540 },
    { "Asia/Seoul", _("Seoul"), "KST-9", 540 },
    { "Asia/Yakutsk", _("Yakutsk"), "<+09>-9", 540 },
    { "Australia/Darwin", _("Darwin"), "ACST-9:30", 570 },
    { "Australia/Adelaide", _("Adelaide"), "ACST-9:30ACDT,M10.1.0,M4.1.0/3", 570, 630 },
    { "Australia/Brisbane", _("Brisbane"), "AEST-10", 600 },
    { "Australia/Sydney", _("Sydney, Melbourne"), "AEST-10AEDT,M10.1.0,M4.1.0/3", 600, 660 },
    { "Asia/Vladivostok", _("Vladivostok"), "<+10>-10", 600 },
    { "Australia/Lord_Howe", _("Lord Howe Island"), "<+1030>-10:30<+11>-11,M10.1.0,M4.1.0", 630, 660 },
    { "Pacific/Noumea", _("Nouméa"), "<+11>-11", 660 },
    { "Pacific/Norfolk", _("Norfolk Island"), "<+11>-11<+12>,M10.1.0,M4.1.0/3", 660, 720 },
    { "Pacific/Fiji", _("Fiji"), "<+12>-12", 720 },
    { "Pacific/Auckland", _("Auckland"), "NZST-12NZDT,M9.5.0,M4.1.0/3", 720, 780 },
    { "Pacific/Chatham", _("Chatham Islands"), "<+1245>-12:45<+1345>,M9.5.0/2:45,M4.1.0/3:45", 765, 825 },
    { "Pacific/Apia", _("Apia"), "<+13>-13", 780 },
    { "Pacific/Kiritimati", _("Kiritimati"), "<+14>-14", 840 },
}

local by_id = {}
for _i, z in ipairs(clock.zones) do by_id[z[1]] = { id = z[1], name = z[2], tz = z[3], std = z[4], dst = z[5] or z[4] } end

--- The zone with this id, as { id, name, tz, std, dst }, or nil.
function clock.zone(id) return by_id[id] end

--- "UTC+8", "UTC+5:45", "UTC-3", "UTC".
function clock.words(minutes)
    if minutes == 0 then return "UTC" end
    local sign, m = minutes < 0 and "-" or "+", math.abs(minutes)
    if m % 60 == 0 then return ("UTC%s%d"):format(sign, m / 60) end
    return ("UTC%s%d:%02d"):format(sign, math.floor(m / 60), m % 60)
end

--- Minutes east of UTC that the C library gives for `now`.
function clock.offset(now)
    now = now or os.time()
    local l, u = os.date("*t", now), os.date("!*t", now)
    local days = l.year == u.year and l.yday - u.yday or (l.year > u.year and 1 or -1)
    return days * 1440 + (l.hour - u.hour) * 60 + l.min - u.min
end

--- Seconds east of UTC and the zone's abbreviation at `now` according to a TZif file.
local function tzif(data, now)
    local function int(at)
        local a, b, c, d = data:byte(at, at + 3)
        assert(d, "short zone file")
        local n = a * 16777216 + b * 65536 + c * 256 + d
        return n >= 2147483648 and n - 4294967296 or n
    end
    local function header(at)
        assert(data:sub(at, at + 3) == "TZif", "not a zone file")
        local n = {}
        for i = 0, 5 do n[i + 1] = int(at + 20 + 4 * i) end
        return { isut = n[1], isstd = n[2], leap = n[3], time = n[4], type = n[5], char = n[6] }
    end
    local at, width = 1, 4
    local h = header(at)
    if data:byte(5) >= 50 then -- version "2" or later: the 64-bit block follows, the first may be empty
        at = at + 44 + h.time * 5 + h.type * 6 + h.char + h.leap * 8 + h.isstd + h.isut
        h, width = header(at), 8
    end
    local times = at + 44
    local index = 0
    for i = 0, h.time - 1 do
        local p = times + i * width
        local t = width == 4 and int(p) or int(p) * 4294967296 + int(p + 4) % 4294967296
        if t > now then break end
        index = data:byte(times + h.time * width + i)
    end
    local types = times + h.time * (width + 1)
    local offset = int(types + index * 6)
    assert(math.abs(offset) <= 18 * 3600, "offset out of range")
    local chars = types + h.type * 6
    local abbr = data:sub(chars + (data:byte(types + index * 6 + 5) or 0), chars + h.char - 1):match("^[^%z]*")
    return offset, abbr
end

local function read(path)
    local f = io.open(path, "rb")
    if not f then return end
    local data = f:read(65536)
    f:close()
    return data
end

local function set_tz(value)
    local ffi = require("ffi")
    require("ffi/posix_h")
    pcall(ffi.cdef, "void tzset(void);")
    -- Through another value first: the C library does not reread a zone file under an unchanged one.
    ffi.C.setenv("TZ", "UTC0", 1)
    ffi.C.tzset()
    if value then ffi.C.setenv("TZ", value, 1) else ffi.C.unsetenv("TZ") end
    ffi.C.tzset()
end

local function file_zone(path, now)
    local data = read(path)
    if not data or data == "" then return end
    local ok, offset, abbr = pcall(tzif, data, now)
    if not ok then return end
    -- The C library also knows the rule at the file's end, which its list of changes does not give. Its
    -- answer counts, unless it is the UTC of a file it could not read.
    local before = os.getenv("TZ")
    set_tz(":" .. path)
    local asked, name = clock.offset(now), os.date("%Z", now)
    set_tz(before)
    local minutes = offset / 60
    if asked ~= 0 then minutes, abbr = asked, name end
    -- Plain UTC is also what a Kindle shows that was never told its zone.
    local plain = minutes == 0 and (abbr == "UTC" or abbr == "GMT" or abbr == "UCT" or abbr == "-00")
    return { tz = ":" .. path, offset = minutes, abbr = abbr, plain = plain }
end

--- KINDLE_TZ from Amazon's second file.
local function var_value()
    local data = read(clock.files.var)
    local value = data and data:match("KINDLE_TZ%s*=%s*([^\r\n]*)")
    return value and (value:gsub("[\"'%s]", ""))
end

--- The zone Amazon's system gives: { tz, offset (minutes), plain }, or nil. The zone file first; where it
--- says nothing, the place named in tzVar. A "GMT+8" there is not used: which way it counts is not known.
function clock.kindle(now)
    now = now or os.time()
    local file = file_zone(clock.files.tz, now)
    if file and not file.plain then return file end
    local zone = by_id[var_value() or ""]
    if zone and zone.id ~= "Etc/UTC" then
        -- its offset now is known once it is applied
        return { tz = zone.tz, offset = zone.std, dst = zone.dst, plain = false }
    end
    return file
end

--- "kindle", a zone's id, or nil while the reader has not chosen.
function clock.chosen()
    local id = G_reader_settings:readSetting(clock.SETTING)
    if id == "kindle" or by_id[id or ""] then return id end
end

--- Whether the time shown can be trusted. `path`: a zone file, for the specs and the quick panel.
function clock.known(path)
    local id = clock.chosen()
    -- "kindle" counts as a choice only while the Kindle still gives a zone.
    if id and id ~= "kindle" then return true end
    local found
    if path then found = file_zone(path, os.time()) else found = clock.kindle() end
    if found and (id == "kindle" or not found.plain) then return true end
    return clock.offset() ~= 0
end

--- For session.sh: the chosen rule, so that a start's first lines are in the zone too.
local function export(value)
    local path = require("datastorage"):getDataDir() .. "/" .. clock.EXPORT
    if not value then return os.remove(path) end
    if (read(path) or "") == value .. "\n" then return end
    local f = io.open(path, "w")
    if not f then return end
    f:write(value, "\n")
    f:close()
end

--- A fixed rule, for a C library that could not read the zone's own.
local function fixed(minutes)
    local m = math.abs(minutes)
    return ("<%s%02d%02d>%s%d:%02d"):format(minutes < 0 and "-" or "+", math.floor(m / 60), m % 60,
        minutes < 0 and "" or "-", math.floor(m / 60), m % 60)
end

--- Sets the rule and looks whether the C library took it: one it cannot read gives UTC without a word.
--- Then the fixed offset `std` is set. Returns what was set.
local function take(value, std, dst)
    set_tz(value)
    local got = clock.offset()
    if got == std or got == dst then return value end
    log.warn("time zone not read: offset", got, "for", std)
    value = fixed(std)
    set_tz(value)
    return value
end

--- Puts the choice, or else the Kindle's zone, into the process. Safe to call again.
function clock.apply()
    local id = clock.chosen()
    local zone = by_id[id or ""]
    if zone then return export(take(zone.tz, zone.std, zone.dst)) end
    local kindle = clock.kindle()
    if kindle then
        take(kindle.tz, kindle.offset, kindle.dst or kindle.offset)
    elseif id == "kindle" then
        set_tz(nil)
    end
    export(nil)
end

--- Saves the choice and applies it at once.
function clock.choose(id)
    G_reader_settings:saveSetting(clock.SETTING, id)
    G_reader_settings:flush()
    clock.apply()
end

--- One line per start about what the Kindle has: sizes, the link and the abbreviation, no place.
local function report()
    local lfs = require("libs/libkoreader-lfs")
    local function size(path)
        local n = lfs.attributes(path, "size")
        return n and n .. " bytes" or "missing"
    end
    local link = lfs.symlinkattributes(clock.files.localtime)
    local file = file_zone(clock.files.tz, os.time())
    local value = var_value()
    log.info("time zone:", "tz", size(clock.files.tz), file and (file.abbr .. " " .. clock.words(file.offset)) or "-",
        "| localtime", size(clock.files.localtime), link and link.target and "-> " .. link.target or "",
        "| tzVar", size(clock.files.var), not value and "-" or by_id[value] and "a place" or value:match("^%u%u%u[+-][%d:]+$") or value:find("/", 1, true) and "place not listed" or "other",
        "| chosen", clock.chosen() and "yes" or "no", "| now", os.date("%Z"), clock.words(clock.offset()))
end

--- At every start (kandle/defaults.lua).
function clock.start()
    log.try("time zone", clock.apply)
    log.try("time zone report", report)
end

--- os.date("*t") in the right zone. Without a choice or a zone in the C library, the file's offset.
function clock.local_time(now, path)
    if clock.chosen() or clock.offset(now) ~= 0 then return os.date("*t", now) end
    local file = file_zone(path or clock.files.tz, now)
    if file then return os.date("!*t", now + file.offset * 60) end
    return os.date("*t", now)
end

--- "21:47", or "9:47 pm" with the 12-hour clock. t is what clock.local_time gives.
function clock.time_words(t)
    if G_reader_settings:isTrue("twelve_hour_clock") then
        return ("%d:%02d %s"):format((t.hour - 1) % 12 + 1, t.min, t.hour < 12 and _("am") or _("pm"))
    end
    return ("%02d:%02d"):format(t.hour, t.min)
end

--- "Friday 25 December".
function clock.date_words(t)
    local days = { _("Sunday"), _("Monday"), _("Tuesday"), _("Wednesday"), _("Thursday"), _("Friday"), _("Saturday") }
    local months = { _("January"), _("February"), _("March"), _("April"), _("May"), _("June"), _("July"),
                     _("August"), _("September"), _("October"), _("November"), _("December") }
    return require("ffi/util").template(_("%1 %2 %3"), days[t.wday], t.day, months[t.month])
end

--- The value of the Settings row.
function clock.label()
    local id = clock.chosen()
    local zone = by_id[id or ""]
    if zone then return zone.name end
    if not clock.known() then return _("Not set") end
    return clock.words(clock.offset())
end

return clock
