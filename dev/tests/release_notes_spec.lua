-- What the versions changed: CHANGELOG.md, and GitHub's list of releases.
pcall(require, "setupkoenv")
local format = require("kandle/release_notes")
local fetch = require("kandle/fetch")
local json = require("rapidjson")

local function asset(name, size) return { name = name, size = size or 9, browser_download_url = "https://github.com/x/" .. name } end
local function release(assets, more)
    local r = { draft = false, prerelease = false, published_at = "2027-01-02T23:30:00Z", body = "- One.", assets = assets }
    for k, v in pairs(more or {}) do r[k] = v end
    return r
end

describe("release notes:", function()
    it("Markdown becomes plain text, one piece for each bullet or paragraph", function()
        eq({ { text = "First line goes on.", bullet = false }, { text = "a bold one that wraps", bullet = true },
             { text = "a link", bullet = true }, { text = "Heading", bullet = false } },
           format.notes("First line\r\ngoes on.\n\n- a **bold** one\n  that wraps\n* [a link](https://e.org/x)\n\n### Heading\n"))
    end)
    it("nothing and nonsense are no notes", function()
        eq({}, format.notes(nil))
        eq({}, format.notes(" \n\n <br> \n"))
    end)
    it("too much is cut, never inside a letter", function()
        local notes = format.notes("- " .. ("\208\154"):rep(500) .. ("\n- x"):rep(100))
        eq(40, #notes)
        eq(true, #notes[1].text <= 603 and notes[1].text:find("^[\208\154]+\226\128\166$") ~= nil)
    end)
    it("the changelog that ships can be read whole", function()
        local file = assert(io.open(package.searchpath("kandle/release_notes", package.path)
            :gsub("kandle/release_notes%.lua$", "CHANGELOG.md"), "r"))
        local text = file:read("*a")
        file:close()
        local list, headings = format.changelog(text), select(2, ("\n" .. text):gsub("\n## ", ""))
        eq(headings, #list)
        for i, one in ipairs(list) do
            eq(true, #one.notes > 0 and #one.version > 0)
            eq(true, i == 1 or one.date <= list[i - 1].date)
        end
    end)
end)

describe("GitHub's releases:", function()
    it("ours are found by their files' names, the newest build first", function()
        local list = format.parse(json.encode({
            release({ asset("kandleos-1.0.0-100.kandle", 5), asset("kandleos-1.0.0.zip"), asset("kandleos-1.0.0-100-full.kandle", 7) }),
            release({ asset("kandleos-1.0.1-200.kandle") }) }))
        eq(2, #list)
        eq("1.0.1", list[1].version)
        eq(200, list[1].build)
        eq(nil, list[1].full)
        eq({ url = "https://github.com/x/kandleos-1.0.0-100-full.kandle", size = 7 }, list[2].full)
        eq(5, list[2].update.size)
        eq("2027-01-02", list[2].date)
    end)
    it("drafts, early ones and those without our files are left out", function()
        local ours = { asset("kandleos-1.0.0-100.kandle") }
        eq({}, format.parse(json.encode({ release(ours, { draft = true }), release(ours, { prerelease = true }),
            release({ asset("other-1.0.0-100.kandle"), asset("kandleos-1.0.0-1234567890123456.kandle"),
                      asset("kandleos-1.0.0-100.kandle", 0) }) })))
    end)
    it("no list is no answer", function()
        for _, text in ipairs({ "", "<html>", "3", '{"message":"rate limit"}' }) do eq(nil, format.parse(text)) end
        eq({}, format.parse("[]"))
    end)
end)

describe("addresses:", function()
    it("https only, with its parts", function()
        eq({ "github.com", 443, "/a?b=c" }, { fetch.parse("https://GitHub.com/a?b=c#d") })
        eq({ "a.test", 8443, "/" }, { fetch.parse("https://a.test:8443/") })
        for _, url in ipairs({ "http://github.com/a", "https://me@github.com/a", "https://github.com", "https://github.com/a b",
                               "https://github.com/a\r\nx: y" }) do eq(nil, (fetch.parse(url))) end
    end)
    it("GitHub's own and nothing that looks like it", function()
        for _, url in ipairs({ "https://github.com.evil.org/a", "https://evilgithub.com/a", "https://github.com:444/a",
                               "https://a.b.githubusercontent.com/a", "https://githubusercontent.com/a" }) do
            local ok, code, why = fetch.get(url, { on_body = function() error("asked") end })
            eq({ nil, "answer", "an address that is not GitHub's" }, { ok, code, why })
        end
    end)
end)
