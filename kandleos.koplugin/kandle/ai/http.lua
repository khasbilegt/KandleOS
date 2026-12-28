--- HTTPS as far as one streamed answer, or a file (kandle/fetch), needs it: a TLS connection whose peer is
--- checked before anything is sent, and readers for HTTP/1.1 and server-sent events that take their bytes in
--- pieces cut anywhere.
local http = {}

local HEAD_LIMIT, BODY_LIMIT, LINE_LIMIT = 32 * 1024, 12 * 1024 * 1024, 3 * 1024 * 1024 -- what a web search found comes as one line

--- Server-sent events: feed(bytes) calls on_data(data) for each event. False if a line is too long.
function http.events(on_data)
    local rest, data = "", {}
    return function(bytes)
        rest = rest .. bytes
        local from = 1
        while true do
            local at = rest:find("\n", from, true)
            if not at then break end
            local line = rest:sub(from, at - 1):gsub("\r$", "")
            from = at + 1
            if line == "" then
                if data[1] then
                    local whole = table.concat(data, "\n")
                    data = {}
                    on_data(whole)
                end
            else
                local value = line:match("^data:(.*)$")
                if value then data[#data + 1] = (value:gsub("^ ", "")) end
            end
        end
        rest = rest:sub(from)
        return #rest <= LINE_LIMIT
    end
end

--- One response. r:feed(bytes) returns false on what is not HTTP or too much of it. r.status and
--- r.headers (names in lower case) are set before the first on_body(piece); r.done when all has come.
--- `limit`: the most bytes of body taken.
function http.response(on_body, limit)
    local r = {}
    local rest, total, left, state = "", 0, 0, "head"

    local function body(piece)
        total = total + #piece
        if total > (limit or BODY_LIMIT) then return false end
        if piece ~= "" then on_body(piece) end
        return true
    end

    local function head()
        local at = rest:find("\r\n\r\n", 1, true)
        if not at then return #rest <= HEAD_LIMIT end
        if at > HEAD_LIMIT then return false end
        local block = rest:sub(1, at + 1)
        rest = rest:sub(at + 4)
        local status = tonumber(block:match("^HTTP/1%.[01] (%d%d%d)"))
        if not status then return false end
        if status < 200 then return true end -- an interim answer: the next head is the one
        r.status, r.headers = status, {}
        for name, value in block:gmatch("\r\n([^:\r\n]+):[ \t]*([^\r\n]*)") do
            r.headers[name:lower()] = value
        end
        if (r.headers["transfer-encoding"] or ""):lower():find("chunked", 1, true) then
            state = "size"
        else
            left = tonumber(r.headers["content-length"])
            state = left and "length" or "close"
        end
        return true
    end

    --- One step; false: malformed, nil: nothing more to do with what there is.
    local function step()
        if state == "head" then
            local had = #rest
            if not head() then return false end
            if #rest == had then return nil end
        elseif state == "length" then
            local piece = rest:sub(1, left)
            rest, left = rest:sub(#piece + 1), left - #piece
            if not body(piece) then return false end
            if left == 0 then r.done, state = true, "over" end
            return nil
        elseif state == "close" then
            local piece = rest
            rest = ""
            if not body(piece) then return false end
            return nil
        elseif state == "size" then
            local at = rest:find("\r\n", 1, true)
            if not at then
                if #rest > 1024 then return false end
                return nil
            end
            local hex = rest:sub(1, at - 1):match("^(%x+)")
            if not hex or #hex > 7 then return false end
            rest, left = rest:sub(at + 2), tonumber(hex, 16)
            if left == 0 then r.done, state = true, "over" else state = "chunk" end
        elseif state == "chunk" then
            if rest == "" then return nil end
            local piece = rest:sub(1, left)
            rest, left = rest:sub(#piece + 1), left - #piece
            if not body(piece) then return false end
            if left == 0 then state = "after" end
        elseif state == "after" then
            if #rest < 2 then return nil end
            if rest:sub(1, 2) ~= "\r\n" then return false end
            rest, state = rest:sub(3), "size"
        else
            return nil
        end
        return true
    end

    function r:feed(bytes)
        rest = rest .. bytes
        while true do
            local more = step()
            if more == false then return false end
            if not more then return true end
        end
    end

    return r
end

--- How a connection ends when it is the network's doing, not the other side's certificate or TLS.
local NETWORK = { timeout = true, wantread = true, wantwrite = true, closed = true, ["System error"] = true,
                  ["connection reset by peer"] = true, ["Connection reset by peer"] = true,
                  ["unexpected eof while reading"] = true }

--- A connection to host:port whose certificate is signed by one in `cafile` and names the host. Nothing
--- has been sent over it but the handshake. Else nil, "network"|"insecure", what for the log.
function http.connect(host, port, cafile, seconds)
    local file = io.open(cafile, "rb")
    if not file then return nil, "insecure", "no certificate list" end
    file:close()
    local socket = require("socket")
    local ssl = require("ssl")
    local tcp = socket.tcp()
    tcp:settimeout(seconds)
    local ok, err = tcp:connect(host, port)
    if not ok then return nil, "network", tostring(err) end
    local conn
    conn, err = ssl.wrap(tcp, {
        mode = "client", protocol = "any", cafile = cafile, verify = { "peer", "fail_if_no_peer_cert" },
        options = { "all", "no_sslv2", "no_sslv3", "no_tlsv1", "no_tlsv1_1" },
        host = host, -- the handshake itself fails on a certificate for another name
    })
    if not conn then return nil, "insecure", tostring(err) end
    conn:sni(host)
    conn:settimeout(seconds)
    ok, err = conn:dohandshake()
    if not ok then return nil, NETWORK[err] and "network" or "insecure", tostring(err) end
    -- Said again in LuaSec's own way: the key is sent next.
    local checked, named = pcall(function()
        return conn:getpeerverification() == true and conn:checkhostname(host) == true
    end)
    if not (checked and named) then return nil, "insecure", "certificate not accepted" end
    return conn
end

function http.send(conn, data)
    local from = 1
    while from <= #data do
        local sent, err, last = conn:send(data, from)
        if sent then return true end
        if err ~= "wantwrite" or not last or last < from then return false end
        from = last + 1
    end
    return true
end

return http
