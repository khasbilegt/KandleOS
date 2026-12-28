--- GET over HTTPS, for a forked child: it blocks. Used for the list of releases and the packages.
---   fetch.get(url, o) -> true, or nil and "network", "insecure" or "answer", and what for the log
--- o: cafile, seconds (without a byte), limit (bytes), on_body(piece, headers), alive() (tests and the parent),
---    hosts = { ["name:port"] = true } more to trust (tests)
--- It goes only to GitHub, also when it is sent on to another address: that is where releases are.
local http = require("kandle/ai/http")

local fetch = {}

local REDIRECTS = 4

local function trusted(host, port, more)
    if more and more[host .. ":" .. port] then return true end
    return port == 443 and (host == "github.com" or host == "api.github.com"
        or host:match("^[%w%-]+%.githubusercontent%.com$") ~= nil)
end

--- host, port, path of an https address; nil for anything else.
function fetch.parse(url)
    local host, port, path = tostring(url):match("^https://([%w%.%-]+):?(%d*)(/[^%s%c]*)$")
    if not host then return end
    port = port == "" and 443 or tonumber(port)
    return host:lower(), port, (path:gsub("#.*$", ""))
end

--- One request. Returns true, or nil, code, detail; or "elsewhere" and the next address.
local function once(url, o)
    local host, port, path = fetch.parse(url)
    if not host or not trusted(host, port, o.hosts) then return nil, "answer", "an address that is not GitHub's" end
    local conn, why, detail = http.connect(host, port, o.cafile, o.seconds or 20)
    if not conn then return nil, why, detail end
    local named = port == 443 and host or host .. ":" .. port
    if not http.send(conn, "GET " .. path .. " HTTP/1.1\r\nhost: " .. named .. "\r\nuser-agent: KandleOS\r\n"
            .. "accept: " .. (o.accept or "*/*") .. "\r\naccept-encoding: identity\r\nconnection: close\r\n\r\n") then
        conn:close()
        return nil, "network", "not sent"
    end
    local r
    r = http.response(function(piece)
        if r.status == 200 then o.on_body(piece, r.headers) end
    end, o.limit)
    local ok, err
    while not r.done do
        if o.alive and not o.alive() then conn:close(); return nil, "network", "stopped" end
        local bytes, problem, partial = conn:receive(16384)
        bytes = bytes or partial
        if bytes and bytes ~= "" and not r:feed(bytes) then err = "malformed or too long"; break end
        -- An address to go on to needs no body.
        if r.status and r.status >= 300 then break end
        if problem then
            -- Without a length, the end of the connection is the end of the answer.
            ok = problem == "closed" and r.status and not r.headers["content-length"] and not r.headers["transfer-encoding"]
            if not ok then err = tostring(problem) end
            break
        end
    end
    conn:close()
    if r.status and r.status >= 301 and r.status <= 308 and r.headers.location then return "elsewhere", r.headers.location end
    if r.status and r.status ~= 200 then return nil, "answer", "status " .. r.status end
    if r.done or ok then return true end
    return nil, err == "malformed or too long" and "answer" or "network", err
end

function fetch.get(url, o)
    for _ = 0, REDIRECTS do
        local ok, a, b = once(url, o)
        if ok ~= "elsewhere" then return ok, a, b end
        url = a
    end
    return nil, "answer", "sent on too often"
end

return fetch
