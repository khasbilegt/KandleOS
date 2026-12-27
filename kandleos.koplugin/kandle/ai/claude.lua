--- The Claude service. Another service is another file with the same names: name, host, port, tools(on),
--- request(system, messages, key, tools), stream(), failure(status, body), web_off(status, body),
--- found(id, places), nothing(id), failed(id, words).
local json = require("rapidjson")

local claude = {
    name = "Claude",
    host = "api.anthropic.com",
    port = 443,
    MODEL = "claude-opus-5-6",
}

--- A cost cap for one answer; thinking counts in it.
local MAX_TOKENS = 4096

local BOOK_TOOL = "search_book"

--- The tools of a question. `on`: { web = bool, book = bool }.
function claude.tools(on)
    local tools = {}
    if on.book then
        tools[#tools + 1] = {
            name = BOOK_TOOL,
            description = "Searches only the pages of this book that the reader has already read, for literal text: "
                .. "a name, or a short distinctive phrase or word stem, written in the book's own language. Use it "
                .. "for who, what, where and when questions about the book that the passage does not answer.",
            input_schema = {
                type = "object",
                properties = { query = { type = "string", description = "The text to look for." } },
                required = json.array({ "query" }),
            },
        }
    end
    if on.web then
        tools[#tools + 1] = { type = "web_search_20250305", name = "web_search", max_uses = 3 }
    end
    return tools
end

function claude.request(system, messages, key, tools)
    return {
        path = "/v1/messages",
        headers = {
            { "x-api-key", key },
            { "anthropic-version", "2026-10-21" },
            -- A request the model declines is tried again on another model by the service itself.
            { "anthropic-beta", "server-side-fallback-2026-07-01" },
            { "content-type", "application/json" },
        },
        body = json.encode({
            model = claude.MODEL,
            max_tokens = MAX_TOKENS,
            stream = true,
            system = system,
            messages = messages,
            output_config = { effort = "low" },
            fallbacks = "default",
            tools = tools and tools[1] and tools or nil,
        }),
    }
end

--- A word from the service that may go into a log.
local function word(value)
    if type(value) == "string" and #value <= 60 and value:match("^[a-z_]+$") then return value end
end

local function decode(text)
    local ok, value = pcall(json.decode, text)
    if ok and type(value) == "table" then return value end
end

--- reason, worth one more try, for the log. `error` is the body's error object, if any.
local function judge(status, error)
    error = type(error) == "table" and error or {}
    local kind = word(error.type)
    local code = type(error.details) == "table" and word(error.details.error_code)
    -- An account with nothing left on it may answer as a plain bad request, told apart only by its words.
    local broke = status == 400 and kind == "invalid_request_error" and type(error.message) == "string"
        and error.message:lower():find("credit balance is too low", 1, true)
    local detail = table.concat({ status and ("http " .. status) or "stream", kind or "-", code or nil }, " ")
    local reason, again = "no_answer", false
    if status == 401 or status == 403 or kind == "authentication_error" or kind == "permission_error" then
        reason = "bad_key"
    elseif status == 402 or kind == "billing_error" or code == "enforced_spend_limit_reached" or broke then
        reason = "no_credit"
    elseif status == 429 or status == 529 or kind == "rate_limit_error" or kind == "overloaded_error" then
        reason, again = "busy", true
    elseif status == 500 or (not status and kind == "api_error") then
        again = true
    end
    return reason, again, detail
end

--- An answer that is not a stream.
function claude.failure(status, body)
    local value = decode(body)
    return judge(status, value and value.error)
end

--- True for the refusal of an account that has web search switched off.
function claude.web_off(status, body)
    local value = status == 400 and decode(body)
    local error = value and type(value.error) == "table" and value.error
    if not error or error.type ~= "invalid_request_error" or type(error.message) ~= "string" then return false end
    local said = error.message:lower():gsub("_", " ")
    return said:find("web search", 1, true) ~= nil
        and (said:find("not enabled", 1, true) or said:find("disabled", 1, true)) ~= nil
end

--- What is sent back of a turn that was taken over by another model part way: the first model's thinking and
--- unanswered calls must not go with it.
local function after_fallback(blocks)
    local last
    for i, block in ipairs(blocks) do
        if block.type == "fallback" then last = i end
    end
    if not last then return blocks end
    local answered = {}
    for _, block in ipairs(blocks) do
        if type(block.tool_use_id) == "string" then answered[block.tool_use_id] = true end
    end
    local kept = {}
    for i, block in ipairs(blocks) do
        local kind = block.type
        local drop = i < last and (kind == "thinking" or kind == "redacted_thinking" or kind == "connector_text"
            or kind == "tool_use" or (kind == "server_tool_use" and not answered[block.id]))
        if not drop then kept[#kept + 1] = block end
    end
    return kept
end

--- A citation as the rest needs it: { url, title } from the web, { source } from the book.
local function cited(citation)
    if type(citation) ~= "table" then return nil end
    if citation.type == "web_search_result_location" and type(citation.url) == "string" then
        return { url = citation.url, title = citation.title }
    end
    if citation.type == "search_result_location" and type(citation.source) == "string" then
        return { source = citation.source }
    end
end

--- Reads one answer, event by event. feed(data) gives nothing, or
---   "text", delta    "cite", { url, title } | { source }    "search", "web"|"book"    "searched" (the web did)
---   "stop", "ok"|"cut"|"refused"|"tool_use"|"pause_turn"    "error", reason, again, detail
--- The second function, asked after "stop", gives the turn's content as it is to be sent back and its calls,
--- { id, book, query }; book: a search of the book; query is missing where the input is no use.
function claude.stream()
    local stop_reason
    local blocks, by_index, grown = {}, {}, {}

    local function grow(block, field, piece)
        local fields = grown[block] or {}
        grown[block] = fields
        fields[field] = fields[field] or {}
        fields[field][#fields[field] + 1] = piece
    end

    local function started(event)
        local block = event.content_block
        if type(block) ~= "table" then return end
        blocks[#blocks + 1] = block
        by_index[event.index or #blocks] = block
        if block.type == "server_tool_use" and block.name == "web_search" then return "search", "web" end
        if block.type == "tool_use" and block.name == BOOK_TOOL then return "search", "book" end
        if block.type == "web_search_tool_result" and type(block.content) == "table"
                and block.content.type ~= "web_search_tool_result_error" then
            return "searched"
        end
    end

    local function added(event, delta)
        local block = by_index[event.index or 0]
        local kind = delta.type
        if kind == "text_delta" and type(delta.text) == "string" then
            if block then grow(block, "text", delta.text) end
            return "text", delta.text
        elseif not block then
            return
        elseif kind == "input_json_delta" and type(delta.partial_json) == "string" then
            grow(block, "input", delta.partial_json)
        elseif kind == "citations_delta" and type(delta.citation) == "table" then
            grow(block, "citations", delta.citation)
            local citation = cited(delta.citation)
            if citation then return "cite", citation end
        elseif type(kind) == "string" then
            -- thinking, signature and their like: the delta's field has the block's field's name
            local field = kind:match("^(.+)_delta$")
            if field and type(delta[field]) == "string" then grow(block, field, delta[field]) end
        end
    end

    local function feed(data)
        local event = decode(data)
        if not event then return "error", "no_answer", false, "stream not understood" end
        local delta = type(event.delta) == "table" and event.delta or {}
        if event.type == "content_block_start" then
            return started(event)
        elseif event.type == "content_block_delta" then
            return added(event, delta)
        elseif event.type == "message_delta" then
            if type(delta.stop_reason) == "string" then stop_reason = delta.stop_reason end
        elseif event.type == "message_stop" then
            if stop_reason == "refusal" then return "stop", "refused" end
            if stop_reason == "max_tokens" or stop_reason == "model_context_window_exceeded" then
                return "stop", "cut"
            end
            if stop_reason == "tool_use" or stop_reason == "pause_turn" then return "stop", stop_reason end
            return "stop", "ok"
        elseif event.type == "error" then
            return "error", judge(nil, event.error)
        end
    end

    local function turn()
        local bad = {}
        for block, fields in pairs(grown) do
            for field, pieces in pairs(fields) do
                if field == "input" then
                    local raw = table.concat(pieces)
                    local input = raw ~= "" and decode(raw)
                    if raw == "" then
                        -- the block started with an empty object
                    elseif input and (getmetatable(input) or {}).__jsontype == "object" then
                        block.input = input
                    else
                        block.input, bad[block] = json.object({}), true
                    end
                elseif field == "citations" then
                    local all = json.array({})
                    if type(block.citations) == "table" then
                        for _, c in ipairs(block.citations) do all[#all + 1] = c end
                    end
                    for _, c in ipairs(pieces) do all[#all + 1] = c end
                    block.citations = all
                else
                    block[field] = (type(block[field]) == "string" and block[field] or "") .. table.concat(pieces)
                end
            end
        end
        grown = {}
        local content, calls = json.array({}), {}
        for _, block in ipairs(after_fallback(blocks)) do
            -- An empty text block is refused when sent back.
            if not (block.type == "text" and block.text == "") then
                content[#content + 1] = block
                if block.type == "tool_use" then
                    local query = not bad[block] and block.name == BOOK_TOOL and type(block.input) == "table"
                        and block.input.query
                    calls[#calls + 1] = { id = block.id, book = block.name == BOOK_TOOL,
                                          query = type(query) == "string" and query:find("%S") and query or nil }
                end
            end
        end
        return content, calls
    end

    return feed, turn
end

local function result(id, content, failed)
    return { type = "tool_result", tool_use_id = id, content = content, is_error = failed or nil }
end

--- A call answered with places of the book, each { source, title, text }.
function claude.found(id, places)
    local content = json.array({})
    for _, place in ipairs(places) do
        content[#content + 1] = {
            type = "search_result",
            source = place.source,
            title = place.title,
            content = json.array({ { type = "text", text = place.text } }),
            citations = { enabled = true },
        }
    end
    return result(id, content)
end

function claude.nothing(id)
    return result(id, json.array({ { type = "text", text = "No results found." } }))
end

function claude.failed(id, words) return result(id, words, true) end

return claude
