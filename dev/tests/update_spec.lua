-- The update package: signature, parser, path rules and the installer, on real files and libcrypto.
pcall(require, "setupkoenv")
local lfs = require("libs/libkoreader-lfs")
local crypto = require("kandle/update_crypto")
local format = require("kandle/update_format")
local install = require("kandle/update_install")
local make = dofile(debug.getinfo(1, "S").source:match("^@(.*)/[^/]*$") .. "/update_package.lua")

local key, other_key = make.key(), make.key()
local base = os.tmpname()
os.remove(base)
assert(lfs.mkdir(base))
local count = 0

--- A Kindle's folders: release a running (build 100), b holding an older one.
local function kindle()
    count = count + 1
    local root = base .. "/" .. count
    assert(lfs.mkdir(root))
    local k = { root = root, running = root .. "/a", other = root .. "/b", package = root .. "/p.kandle",
                trial = root .. "/trial" }
    for _, file in ipairs(make.release("0.1.0", 100)) do make.write(k.running .. "/" .. file.path, file.data) end
    make.write(k.other .. "/ready", "old\n")
    make.write(k.other .. "/release", "0.0.9\n90\n")
    make.write(k.other .. "/koreader/old.lua", "old")
    return k
end

--- Every file under `dir` and what is in it.
local function snapshot(dir, out, prefix)
    out, prefix = out or {}, prefix or ""
    if not lfs.attributes(dir) then return out end
    for entry in lfs.dir(dir) do
        if entry ~= "." and entry ~= ".." then
            local path = dir .. "/" .. entry
            if lfs.attributes(path, "mode") == "directory" then
                snapshot(path, out, prefix .. entry .. "/")
            else
                out[prefix .. entry] = make.read(path)
            end
        end
    end
    return out
end

local function run(k, package, o)
    make.write(k.package, package)
    o = o or {}
    return install.run{
        package = k.package, running = k.running, other = k.other, build = o.build or 100, trial = k.trial,
        key = o.key or key.public, report = o.report, alive = o.alive, free = o.free, at = o.at, expected = o.expected,
    }
end

local function new_release() return make.release("0.2.0", 200) end

--- Refused with `code`, and nothing on the Kindle changed.
local function refused(code, package, o, k)
    k = k or kindle()
    local running, other = snapshot(k.running), snapshot(k.other)
    local manifest, why = run(k, package, o)
    eq(nil, manifest)
    eq(code, why)
    eq(running, snapshot(k.running))
    eq(other, snapshot(k.other))
    eq(nil, lfs.attributes(k.other .. ".new"))
end

local function good(files) return make.package(key, "0.2.0", 200, files or new_release()) end

describe("update crypto", function()
    it("takes only a good signature", function()
        local sig = make.sign(key, "hello")
        eq(true, crypto.verify(key.public, sig, "hello"))
        eq(false, crypto.verify(key.public, sig, "hellp"))
        eq(false, crypto.verify(other_key.public, sig, "hello"))
        eq(false, crypto.verify(key.public, string.char((sig:byte(1) + 1) % 256) .. sig:sub(2), "hello"))
        eq(false, crypto.verify(key.public, sig:sub(1, 63), "hello"))
        eq(false, crypto.verify(key.public:sub(1, 31), sig, "hello"))
    end)
    it("decodes base64 strictly", function()
        for _, text in ipairs({ "", "a", "ab", "abc", "abcd", ("\0\255"):rep(20) }) do
            eq(text, crypto.unbase64(make.base64(text)))
        end
        eq(nil, crypto.unbase64("abc"))
        eq(nil, crypto.unbase64("ab c="))
        eq(nil, crypto.unbase64("a==="))
    end)
    it("hashes as SHA-256 does", function()
        eq("ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad", crypto.digest("abc"))
        local h = crypto.sha256()
        h:add("a")
        h:add("bc")
        eq(crypto.digest("abc"), h:hex())
    end)
end)

describe("update paths", function()
    it("stay inside the slot and survive FAT", function()
        for _, path in ipairs({ "a", "koreader/a b/c.lua", "koreader/.hidden", "a..b" }) do
            eq(true, format.goodPath(path))
        end
        for _, path in ipairs({ "", "/etc/x", "../x", "a/../b", "a/..", ".", "a/./b", "a\\b", "a\1b", "a\127",
                                "a//b", "a/", "a.", "a ", "a./b", "a /b", "a\0b" }) do
            eq(false, format.goodPath(path))
        end
    end)
    it("are not listed twice, ignoring case", function()
        local function parse(...)
            local files = {}
            for _, path in ipairs({ ... }) do files[#files + 1] = { path = path, data = "" } end
            local manifest, why = format.manifest(make.manifest("1", 1, files))
            return manifest and "ok" or why
        end
        eq("ok", parse("a/b", "a/c"))
        eq("damaged", parse("a/B", "a/b"))
        eq("damaged", parse("a", "A/b"))
        eq("damaged", parse("a/b", "A"))
        eq("damaged", parse("Ready"))
        eq("damaged", parse("ready/x"))
    end)
end)

describe("update install", function()
    it("unpacks into the other slot and leaves the running one alone", function()
        local k = kindle()
        local running, seen = snapshot(k.running), {}
        local manifest = run(k, good(), { report = function(phase) seen[#seen + 1] = phase end })
        eq("0.2.0", manifest.version)
        eq(running, snapshot(k.running))
        local expected = {}
        for _, file in ipairs(new_release()) do expected[file.path] = file.data end
        expected.ready = crypto.digest(make.manifest("0.2.0", 200, new_release())) .. "\n"
        eq(expected, snapshot(k.other))
        eq(nil, lfs.attributes(k.other .. ".new"))
        eq("checking", seen[1])
        eq("copying", seen[#seen])
    end)
    it("takes a full package without the running slot's engine", function()
        local k = kindle()
        local files = new_release()
        for _, file in ipairs(files) do file.here = false end
        make.write(k.running .. "/koreader/reader.lua", "something else")
        eq("0.2.0", run(k, good(files)).version)
    end)
    it("refuses a bad signature before anything else", function()
        local k = kindle()
        make.write(k.other .. ".new/leftover", "x")
        -- Even a package that is wrong in every other way, and no cleaning up either.
        local bad = make.package(other_key, "0.0.1", 1, new_release(), { tail = "x" })
        make.write(k.trial, "b\n")
        eq("signature", select(2, run(k, bad)))
        eq("x", make.read(k.other .. ".new/leftover"))
        os.remove(k.trial)
        refused("signature", make.package(key, "0.2.0", 200, new_release(), { signed = "other" }))
        -- One byte of the manifest changed after signing.
        refused("signature", (good():gsub("build 200", "build 201")))
    end)
    it("refuses what is not a package", function()
        refused("format", "")
        refused("format", "PK\3\4")
        refused("format", make.package(key, "0.2.0", 200, new_release(), { magic = "KANDLEOS-UPDATE 2" }))
        refused("format", "KANDLEOS-UPDATE 1\n" .. ("A"):rep(86) .. "==\n99999999\nx")
        refused("format", make.package(key, "0.2.0", 200, new_release(), { manifest = "hello\n" }))
        local files = new_release()
        table.remove(files, 2) -- no session.sh
        refused("format", good(files))
    end)
    it("refuses a build that is not newer, and any while on trial", function()
        refused("old", good(), { build = 200 })
        refused("old", good(), { build = 300 })
        refused("damaged", good(), { expected = 201 }) -- another release under the announced one's name
        local k = kindle()
        make.write(k.trial, "b\n")
        refused("trial", good(), nil, k)
    end)
    it("refuses bad paths, sizes and checksums", function()
        local function with(change)
            local files = new_release()
            change(files)
            return good(files)
        end
        refused("damaged", with(function(f) f[3].path = "../picture.sh" end))
        refused("damaged", with(function(f) f[3].path = "/tmp/x" end))
        refused("damaged", with(function(f) f[3].path = "Session.sh" end))
        refused("damaged", make.package(key, "0.2.0", 200, new_release(), { tail = "x" }))
        refused("damaged", good():sub(1, -2))
        refused("damaged", with(function(f) f[3].sha = ("0"):rep(64) end))
        refused("damaged", with(function(f) f[1].data = "0.3.0\n200\n" end))
    end)
    it("asks for the full update when an unchanged file is not the same", function()
        local k = kindle()
        make.write(k.running .. "/koreader/reader.lua", "engine " .. ("f"):rep(200000))
        refused("full", good(), nil, k)
        k = kindle()
        os.remove(k.running .. "/koreader/frontend/empty.lua")
        refused("full", good(), nil, k)
    end)
    it("refuses when there is too little room", function()
        refused("space", good(), { free = function() return 1000 end })
    end)
    it("stops when its parent is gone", function()
        local n = 0
        refused("stopped", good(), { alive = function() n = n + 1; return n < 4 end })
    end)
    it("can be cut off at any step, and the next try succeeds", function()
        for _, step in ipairs({ "file", "written", "ready", "removed" }) do
            local k = kindle()
            local running = snapshot(k.running)
            local manifest, why = run(k, good(), { at = function(now)
                if now == step then error("interrupted") end
            end })
            eq(nil, manifest)
            eq("interrupted", why)
            eq(running, snapshot(k.running))
            -- What is beside the running slot is never taken for a release that was not fully checked.
            if step == "file" or step == "written" then
                eq(nil, lfs.attributes(k.other .. ".new/ready"))
                eq("old\n", make.read(k.other .. "/ready"))
            elseif step == "removed" then
                eq(nil, lfs.attributes(k.other))
            end
            eq("0.2.0", run(k, good()).version)
            eq(nil, lfs.attributes(k.other .. ".new"))
            eq(nil, lfs.attributes(k.other .. "/koreader/old.lua"))
        end
    end)
end)

install.purge(base)
