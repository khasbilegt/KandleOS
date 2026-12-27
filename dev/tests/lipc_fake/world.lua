-- The Wi-Fi daemon the two stand-ins (liblipclua, libopenlipclua) talk about, kept in a file so that it
-- lasts from one process to the next. The file is Lua: $KANDLE_LIPC_STATE, else /tmp/kandle-lipc.lua.
-- After ensureConnection or cmConnect the states come in the order recorded in KOReader's device.lua:
-- cmState PENDING, scanning, scanComplete, then CONNECTED (or READY when it cannot be joined).
-- state.slow[property] = seconds a call takes; state.fail[property] = the error it raises.
local ffi = require("ffi")
pcall(ffi.cdef, "int usleep(unsigned int);")
pcall(ffi.cdef, "int getpid(void);")

local world = {}
local path = os.getenv("KANDLE_LIPC_STATE") or "/tmp/kandle-lipc.lua"

local function literal(v)
    if type(v) == "string" then return (("%q"):format(v):gsub("\\\n", "\\n")) end
    if type(v) ~= "table" then return tostring(v) end
    local out = {}
    for k, x in pairs(v) do out[#out + 1] = "[" .. literal(k) .. "]=" .. literal(x) end
    return "{" .. table.concat(out, ",") .. "}"
end

local function now()
    local f = assert(io.open("/proc/uptime"))
    local t = f:read("*n")
    f:close()
    return t
end
world.now = now

function world.load()
    local f = io.open(path)
    if not f then return { enabled = true, networks = {}, saved = {}, slow = {}, fail = {}, calls = {} } end
    local s = assert(loadstring("return " .. f:read("*a")))()
    f:close()
    return s
end

function world.save(s)
    local new = path .. ".new" .. ffi.C.getpid() -- two processes may write at once
    local f = assert(io.open(new, "w"))
    f:write(literal(s))
    f:close()
    assert(os.rename(new, path))
end

local function saved(s, essid)
    for i, p in ipairs(s.saved) do
        if p.essid == essid then return p, i end
    end
end
local function network(s, essid)
    for _, n in ipairs(s.networks) do
        if n.essid == essid then return n end
    end
end

--- Where the connection stands: cmState, and the network once connected.
local function connection(s)
    if not s.enabled then return "NA" end
    local c = s.connecting
    if c then
        if now() - c.at < (s.join_time or 2) then return "PENDING" end
        local net, profile = network(s, c.essid), saved(s, c.essid)
        if net and profile and (not net.password or net.password == profile.psk) then
            s.current, s.connecting = c.essid, nil
        else
            -- returns: a daemon that goes back to the network it was on.
            if s.returns then s.current = c.from end
            s.connecting = nil
        end
        world.save(s)
    end
    return s.current and "CONNECTED" or "READY"
end

--- Records the call, waits and fails as asked; returns the world afterwards.
function world.call(source, prop, value)
    local s = world.load()
    s.calls[#s.calls + 1] = prop .. (type(value) == "number" and "=#" .. value or "")
    world.save(s)
    if s.slow[prop] then ffi.C.usleep(s.slow[prop] * 1000000) end
    s = world.load()
    if s.fail[prop] then error("lipcErr" .. s.fail[prop] .. " while accessing " .. source .. " " .. prop
        .. (type(value) == "string" and " " .. value or ""), 0) end
    return s
end

function world.get(source, prop)
    local s = world.call(source, prop)
    if prop == "cmState" then return connection(s) end
    if prop == "scanState" then return s.scanning and now() - s.scanning < 0.6 and "scanning" or "idle" end
    error("lipcErrNoSuchProperty", 0)
end

function world.get_int(source, prop)
    local s = world.call(source, prop)
    if prop == "wirelessEnable" then return s.enabled and 1 or 0 end
    error("lipcErrNoSuchProperty", 0)
end

function world.set(source, prop, value)
    local s = world.call(source, prop, value)
    if prop == "scan" then
        s.scanning = now()
    elseif prop == "ensureConnection" or prop == "cmConnect" then
        local essid = value:gsub("^wifi:", "")
        -- sticky: a daemon that does not leave the network it is on.
        if s.sticky and s.current then return world.save(s) end
        if s.current ~= essid then
            local from = s.current
            -- Out of reach or unknown: the old connection stays.
            if network(s, essid) then s.current = nil end
            s.connecting = { essid = essid, at = now(), from = from }
        end
    elseif prop == "deleteProfile" then
        -- Some firmware takes the number only.
        if s.delete_by_number and type(value) ~= "number" then error("lipcErrBadType", 0) end
        for i = #s.saved, 1, -1 do
            local p = s.saved[i]
            if p.essid == value or p.netid == value then
                if s.current == p.essid then s.current = nil end
                table.remove(s.saved, i)
            end
        end
    elseif prop == "enable" or prop == "wirelessEnable" then
        s.enabled = value == 1
        if not s.enabled then s.current, s.connecting = nil, nil end
    end
    world.save(s)
end

function world.hash(source, prop, input)
    local s = world.call(source, prop)
    if prop == "currentEssid" then
        if connection(s) ~= "CONNECTED" then return { { essid = "", netid = -1 } } end
        local p = saved(s, s.current)
        return { { essid = s.current, netid = p and p.netid or 0 } }
    elseif prop == "profileData" then
        local out = {}
        for _, p in ipairs(s.saved) do
            out[#out + 1] = { essid = p.essid, netid = p.netid, psk = not s.hides_psk and p.psk or nil, secured = p.secured }
        end
        return out
    elseif prop == "scanList" then
        if not s.enabled then return {} end
        local out = {}
        for i, n in ipairs(s.networks) do
            if not n.hidden then
                out[#out + 1] = { essid = n.essid, netid = i, signal = n.signal or 3, signal_max = 5,
                                  key_mgmt = n.key_mgmt, known = saved(s, n.essid) and "yes" or "no" }
            end
        end
        return out
    elseif prop == "createProfile" then
        local entry = input[1]
        local _, i = saved(s, entry.essid)
        s.netid = (s.netid or 100) + 1
        local p = { essid = entry.essid, netid = s.netid, psk = entry.psk, secured = entry.secured,
                    store = entry.store_nw_user_pref }
        if i then s.saved[i] = p else s.saved[#s.saved + 1] = p end
        world.save(s)
        return {}
    end
    error("lipcErrNoSuchProperty", 0)
end

return world
