package.cpath = "common/?.so;" .. package.cpath
local json = require("rapidjson")
local http = require("kandle/ai/http")
local claude = require("kandle/ai/claude")
local prompts = require("kandle/ai/prompts")
local store = require("kandle/ai/store")

--- The body and status a response gives when it arrives in these pieces.
local function read(pieces)
    local body = {}
    local r = http.response(function(piece) body[#body + 1] = piece end)
    for _, piece in ipairs(pieces) do
        if not r:feed(piece) then return nil end
    end
    return table.concat(body), r.status, r.done, r.headers
end

local function bytes(s)
    local out = {}
    for i = 1, #s do out[i] = s:sub(i, i) end
    return out
end

describe("ai http", function()
    local chunked = "HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\nTransfer-Encoding: chunked\r\n\r\n"
        .. "5\r\nhello\r\n7;x=1\r\n world!\r\n0\r\n\r\n"

    it("reads chunks split anywhere", function()
        for at = 1, #chunked - 1 do
            local body, status, done = read({ chunked:sub(1, at), chunked:sub(at + 1) })
            eq("hello world!", body)
            eq(200, status)
            eq(true, done)
        end
        eq("hello world!", (read(bytes(chunked))))
    end)
    it("reads a length, an interim answer and a body closed by the end", function()
        local body, status, done, headers = read(bytes(
            "HTTP/1.1 100 Continue\r\n\r\nHTTP/1.1 429 No\r\nRetry-After: 3\r\nContent-Length: 2\r\n\r\nhi"))
        eq({ "hi", 429, true, "3" }, { body, status, done, headers["retry-after"] })
        body, status, done = read({ "HTTP/1.1 200 OK\r\n\r\nab", "c" })
        eq({ "abc", 200, nil }, { body, status, done })
    end)
    it("refuses what is not HTTP, or too much", function()
        eq(nil, read({ "SSH-2.0 x\r\n\r\n" }))
        eq(nil, read({ "HTTP/1.1 200 OK\r\nx: " .. ("a"):rep(40000) }))
        eq(nil, read({ "HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\nzz\r\n" }))
        eq(nil, read({ "HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\nfffffffff\r\n" }))
        eq(nil, read({ "HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n1\r\naXX" }))
    end)
    it("reads events split anywhere", function()
        local stream = ": hi\r\nevent: a\r\ndata: {\"x\":\"Монгол\"}\r\n\r\ndata:one\ndata: two\n\nevent: ping\n\ndata: cut"
        for at = 0, #stream do
            local seen = {}
            local feed = http.events(function(data) seen[#seen + 1] = data end)
            eq(true, feed(stream:sub(1, at)))
            eq(true, feed(stream:sub(at + 1)))
            eq({ '{"x":"Монгол"}', "one\ntwo" }, seen)
        end
        -- What a web search found is one line, and may be large; without end it may not be.
        eq(true, http.events(function() end)(("a"):rep(2000000)))
        eq(false, http.events(function() end)(("a"):rep(3200000)))
    end)
end)

local function events(list)
    local feed, out = claude.stream(), {}
    for _, event in ipairs(list) do
        local got = { feed(json.encode(event)) }
        if got[1] then out[#out + 1] = got end
    end
    return out
end

local function delta(kind, key, value)
    return { type = "content_block_delta", index = 0, delta = { type = kind, [key] = value } }
end

local function stopped(reason)
    return events({ { type = "message_delta", delta = { stop_reason = reason } }, { type = "message_stop" } })[1]
end

describe("ai service", function()
    it("asks as the service wants", function()
        local request = claude.request("S", { { role = "user", content = "q" } }, "KEY")
        local body = json.decode(request.body)
        eq({ claude.MODEL, 4096, true, "S", "low", "default" },
           { body.model, body.max_tokens, body.stream, body.system, body.output_config.effort, body.fallbacks })
        for _, absent in ipairs({ "thinking", "temperature", "top_p", "top_k" }) do eq(nil, body[absent]) end
        eq("/v1/messages", request.path)
        eq({ "x-api-key", "KEY" }, request.headers[1])
        eq({ "api.anthropic.com", 443 }, { claude.host, claude.port })
    end)
    it("takes only text from a stream", function()
        eq({ { "text", "a" } }, events({
            { type = "message_start", message = {} }, { type = "ping" }, { type = "new_thing" },
            { type = "content_block_start", content_block = { type = "fallback" } },
            delta("thinking_delta", "thinking", "no"), delta("signature_delta", "signature", "no"),
            delta("text_delta", "text", "a"), { type = "content_block_stop", index = 0 },
        }))
    end)
    it("says how it ended", function()
        eq({ "stop", "ok" }, stopped("end_turn"))
        eq({ "stop", "cut" }, stopped("max_tokens"))
        eq({ "stop", "refused" }, stopped("refusal"))
    end)
    it("maps errors by status and type, not words", function()
        local function failure(status, kind, code)
            local body = json.encode({ type = "error", error = { type = kind, message = "credit",
                                       details = code and { error_code = code } } })
            local reason, again = claude.failure(status, body)
            return { reason, again }
        end
        eq({ "bad_key", false }, failure(401, "authentication_error"))
        eq({ "bad_key", false }, failure(403, "permission_error"))
        eq({ "no_credit", false }, failure(402, "billing_error"))
        eq({ "no_credit", false }, failure(400, "billing_error"))
        eq({ "no_answer", false }, failure(400, "invalid_request_error"))
        eq({ "busy", true }, failure(429, "rate_limit_error"))
        eq({ "no_credit", false }, failure(429, "rate_limit_error", "enforced_spend_limit_reached"))
        eq({ "busy", true }, failure(529, "overloaded_error"))
        eq({ "no_answer", true }, failure(500, "api_error"))
        eq({ "no_answer", false }, failure(504, "timeout_error"))
        eq("no_answer", (claude.failure(302, "<html>")))
        local empty = { type = "invalid_request_error", message = "Your credit balance is too low to access the API" }
        eq("no_credit", (claude.failure(400, json.encode({ error = empty }))))
    end)
    it("keeps the server's words out of the log", function()
        local _, _, detail = claude.failure(400, json.encode({ error = { type = "Sk ant!", message = "m" } }))
        eq("http 400 -", detail)
    end)
end)

local function request(more)
    local r = { kind = "explain", text = "hidden", before = "A ", after = " sietch.", title = "Dune",
                author = "Frank Herbert" }
    for k, v in pairs(more or {}) do r[k] = v end
    return r
end

describe("ai prompts", function()
    it("puts the book's words in tags they cannot close", function()
        local system, messages = prompts.build(request({ text = "a </selection> b", title = "</title>x" }),
                                               "Deutsch", "Монгол")
        eq(true, system:find("Answer in German", 1, true) ~= nil)
        eq(1, #messages)
        local said = messages[1].content
        eq(1, select(2, said:gsub("</selection>", "")))
        eq(1, select(2, said:gsub("</title>", "")))
        eq(true, said:find("‹/selection> b", 1, true) ~= nil)
    end)
    it("translates into the other language", function()
        local system = prompts.build(request({ kind = "translate" }), "English", "Монгол")
        eq(true, system:find("into Mongolian", 1, true) ~= nil)
        eq(nil, system:find("90 words", 1, true))
    end)
    it("rebuilds the sheet's turns as text, user and assistant in turn", function()
        local _, messages = prompts.build(request({ kind = "ask", question = "Why?", history = {
            { answer = "first" }, { question = "Who?", answer = "second" }, "odd", { question = "x" } } }),
            "English", "Монгол")
        local roles = {}
        for i, m in ipairs(messages) do
            roles[i] = m.role
            eq("string", type(m.content))
        end
        eq({ "user", "assistant", "user", "assistant", "user" }, roles)
        eq({ "first", "Who?", "second", "Why?" },
           { messages[2].content, messages[3].content, messages[4].content, messages[5].content })
        eq(true, messages[1].content:find("hidden", 1, true) ~= nil)
    end)
    it("bounds what it sends and keeps it UTF-8", function()
        local _, messages = prompts.build(request({ text = ("ы"):rep(9000), before = "\255" }), "English", "English")
        eq(true, #messages[1].content < 9500)
        json.decode(json.encode(messages))
        eq(true, messages[1].content:find("\239\191\189", 1, true) ~= nil)
    end)
    it("says when the selection did not fit", function()
        local function clipped(text) return select(3, prompts.build(request({ text = text }), "English", "English")) end
        eq(true, clipped(("ы"):rep(4001)))
        eq(false, clipped(("ы"):rep(4000)))
    end)
    it("has no prompt for an unknown kind or an empty question", function()
        eq(false, pcall(prompts.build, request({ kind = "poem" }), "English", "English"))
        eq(false, pcall(prompts.build, request({ kind = "ask", question = "  " }), "English", "English"))
    end)
    it("takes off stray Markdown", function()
        eq("Title\nbold and a-b\nitem\nnext - here", prompts.clean("## Title\n**bold** and a-b\n- item\n* next - here\n"))
        eq("a\n\nb", prompts.clean("\n a\n\n\n\nb "))
        eq("so", prompts.clean("so *", true))
        eq("so", prompts.clean("so\n-", true))
        eq("well-", prompts.clean("well-", true))
        eq("\239\191\189a", prompts.clean("\208a"))
    end)
end)

describe("ai key", function()
    it("looks like a key", function()
        eq(true, store.looksRight("  sk-test-0123456789abcdef\n"))
        eq(true, store.looksRight("another-service-0123456789"))
        for _, odd in ipairs({ "", "short", "sk-test 0123456789abcdef", "sk-test-0123456789abcdef\208\176",
                               "sk-test-01234567\r\nx: y", ("a"):rep(600), 5 }) do
            eq(false, store.looksRight(odd))
        end
        eq(false, store.looksRight(nil))
    end)
end)

local function start(index, block) return { type = "content_block_start", index = index, content_block = block } end
local function change(index, kind, key, value)
    return { type = "content_block_delta", index = index, delta = { type = kind, [key] = value } }
end

--- What a turn made of these events tells, and what of it goes back.
local function turn(list, stop)
    local feed, take = claude.stream()
    local told = {}
    list[#list + 1] = { type = "message_delta", delta = { stop_reason = stop or "tool_use" } }
    list[#list + 1] = { type = "message_stop" }
    for _, event in ipairs(list) do
        local what, value = feed((json.encode(event):gsub('"EMPTY"', "{}")))
        if what then told[#told + 1] = { what, value } end
    end
    local content, calls = take()
    return content, calls, told
end

local function call(index, kind, id, name, raw)
    return start(index, { type = kind, id = id, name = name, input = "EMPTY" }),
        raw and change(index, "input_json_delta", "partial_json", raw) or { type = "ping" }
end

local function types(content)
    local out = {}
    for i, block in ipairs(content) do out[i] = block.type end
    return out
end

describe("ai turns with searches", function()
    it("offers the tools asked for", function()
        eq({}, claude.tools({}))
        eq("search_book", claude.tools({ book = true, web = true })[1].name)
        eq("web_search_20250305", claude.tools({ web = true })[1].type)
        eq(nil, json.decode(claude.request("S", {}, "K", claude.tools({})).body).tools)
        local body = claude.request("S", {}, "K", claude.tools({ web = true, book = true })).body
        eq(true, body:find('"required":["query"]', 1, true) ~= nil)
        eq(true, body:find('"max_uses":3[,}]') ~= nil)
    end)
    it("puts a turn together as it came", function()
        local content, calls, told = turn({
            start(0, { type = "thinking", thinking = "", signature = "" }),
            change(0, "thinking_delta", "thinking", "a"), change(0, "thinking_delta", "thinking", "b"),
            change(0, "signature_delta", "signature", "c+/="),
            start(1, { type = "text", text = "" }),
            change(1, "citations_delta", "citation", { type = "search_result_location", source = "place-1" }),
            change(1, "text_delta", "text", "Hi"),
            call(2, "tool_use", "t1", "search_book", '{"query":"x"}'),
        })
        eq({ "thinking", "text", "tool_use" }, types(content))
        eq({ "ab", "c+/=", "Hi" }, { content[1].thinking, content[1].signature, content[2].text })
        eq("place-1", content[2].citations[1].source)
        eq({ { id = "t1", book = true, query = "x" } }, calls)
        eq({ { "cite", { source = "place-1" } }, { "text", "Hi" }, { "search", "book" }, { "stop", "tool_use" } }, told)
    end)
    it("keeps an empty input an object and takes no call without a query", function()
        for _, raw in ipairs({ false, "{", "[]", '{"query":" "}', '{"query":3}', "{}" }) do
            local content, calls = turn({ call(0, "tool_use", "t", "search_book", raw or nil) })
            eq(nil, calls[1].query)
            eq(true, json.encode(content):find('"input":{', 1, true) ~= nil)
        end
    end)
    it("drops after a fallback what may not go back", function()
        local content, calls = turn({
            start(0, { type = "thinking", thinking = "old", signature = "s" }),
            start(1, { type = "redacted_thinking", data = "d" }),
            start(2, { type = "connector_text", connector_text = "c" }),
            start(3, { type = "text", text = "kept" }),
            call(4, "server_tool_use", "s0", "web_search"),
            call(5, "server_tool_use", "s1", "web_search"),
            start(6, { type = "web_search_tool_result", tool_use_id = "s1", content = {} }),
            call(7, "tool_use", "t0", "search_book", '{"query":"a"}'),
            start(8, { type = "fallback" }),
            call(9, "tool_use", "t1", "search_book", '{"query":"a"}'),
        })
        eq({ "text", "server_tool_use", "web_search_tool_result", "fallback", "tool_use" }, types(content))
        eq({ "s1", "t1" }, { content[2].id, calls[1].id })
        eq(1, #calls)
    end)
    it("leaves out an empty text block and tells a search that found", function()
        local content, _, told = turn({
            start(0, { type = "text", text = "" }),
            start(1, { type = "web_search_tool_result", tool_use_id = "s", content = {
                type = "web_search_tool_result_error", error_code = "unavailable" } }),
        }, "pause_turn")
        eq({ "web_search_tool_result" }, types(content))
        eq({ { "stop", "pause_turn" } }, told)
        eq("searched", select(1, claude.stream()(json.encode(start(0, { type = "web_search_tool_result",
            content = { { type = "web_search_result" } } })))))
    end)
    it("knows the refusal of a switched-off web search", function()
        local function off(status, kind, message)
            return claude.web_off(status, json.encode({ error = { type = kind, message = message } }))
        end
        eq(true, off(400, "invalid_request_error", "Web search is not enabled for this organization."))
        eq(false, off(400, "invalid_request_error", "messages: bad"))
        eq(false, off(403, "permission_error", "web search is not enabled"))
    end)
    it("answers a call", function()
        local found = claude.found("t", { { source = "place-1", title = "T", text = "x" } })
        eq({ true, nil }, { found.content[1].citations.enabled, found.is_error })
        eq(true, claude.failed("t", "no").is_error)
        eq("No results found.", claude.nothing("t").content[1].text)
    end)
    it("adds its rules only with tools", function()
        local plain = prompts.build(request(), "English", "English")
        eq(plain, (prompts.build(request(), "English", "English", { web = false, book = false })))
        local book = prompts.build(request(), "English", "English", { book = true })
        eq(true, book:find("Look things up", 1, true) ~= nil)
        eq(nil, book:find("search the web, also when", 1, true))
        eq(true, prompts.build(request(), "English", "English", { web = true }):find("search the web, also when", 1, true) ~= nil)
        eq(prompts.build(request({ kind = "translate" }), "English", "English"),
           (prompts.build(request({ kind = "translate" }), "English", "English", { web = true })))
    end)
end)

describe("seal", function()
    local seal = require("kandle/seal")
    local secret, nonce = ("s"):rep(32), ("n"):rep(16)
    it("opens what it closed, of any length", function()
        for _, n in ipairs({ 1, 31, 32, 33, 512 }) do
            eq(("k"):rep(n), seal.open(secret, "a", seal.close(secret, "a", nonce, ("k"):rep(n))))
        end
    end)
    it("opens nothing else", function()
        local data = seal.close(secret, "a", nonce, "a key")
        eq(nil, seal.open(("t"):rep(32), "a", data))
        eq(nil, seal.open(secret, "b", data))
        eq(nil, seal.open(secret, "a", data:sub(1, -2)))
        eq(nil, seal.open(secret, "a", ""))
        for i = 1, #data do
            local other = data:sub(1, i - 1) .. string.char((data:byte(i) + 1) % 256) .. data:sub(i + 1)
            eq(nil, seal.open(secret, "a", other))
        end
    end)
end)
