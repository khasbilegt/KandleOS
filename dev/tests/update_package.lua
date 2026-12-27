-- For the update tests only: makes .kandle packages with a throwaway key, as dev/release.py does with
-- the real one.
local ffi = require("ffi")
local crypto = require("kandle/update_crypto")
local lfs = require("libs/libkoreader-lfs")

local lib = ffi.loadlib("crypto", "57")
for _, declaration in ipairs({
    "void *EVP_PKEY_new_raw_private_key(int, void *, const unsigned char *, size_t);",
    "int EVP_PKEY_get_raw_public_key(const void *, unsigned char *, size_t *);",
    "int EVP_DigestSignInit(void *, void **, const void *, void *, void *);",
    "int EVP_DigestSign(void *, unsigned char *, size_t *, const unsigned char *, size_t);",
}) do
    pcall(ffi.cdef, declaration)
end

local make = {}

local function random(n)
    local f = assert(io.open("/dev/urandom", "rb"))
    local bytes = f:read(n)
    f:close()
    return bytes
end

local function base64(data)
    local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
    local out = {}
    for i = 1, #data, 3 do
        local a, b, c = data:byte(i, i + 2)
        local n = a * 65536 + (b or 0) * 256 + (c or 0)
        for k = 1, 4 do
            local pad = (k == 3 and not b) or (k == 4 and not c)
            local index = math.floor(n / 64 ^ (4 - k)) % 64 + 1
            out[#out + 1] = pad and "=" or alphabet:sub(index, index)
        end
    end
    return table.concat(out)
end
make.base64 = base64

function make.key()
    local kind = crypto.ed25519()
    local seed = random(32)
    local pkey = lib.EVP_PKEY_new_raw_private_key(kind, nil, seed, 32)
    assert(pkey ~= nil)
    local public, size = ffi.new("unsigned char[32]"), ffi.new("size_t[1]", 32)
    assert(lib.EVP_PKEY_get_raw_public_key(pkey, public, size) == 1)
    return { pkey = pkey, public = ffi.string(public, 32), public64 = base64(ffi.string(public, 32)) }
end

function make.sign(key, message)
    local context = lib.EVP_MD_CTX_new()
    local out, size = ffi.new("unsigned char[64]"), ffi.new("size_t[1]", 64)
    assert(lib.EVP_DigestSignInit(context, nil, nil, nil, key.pkey) == 1)
    assert(lib.EVP_DigestSign(context, out, size, message, #message) == 1)
    lib.EVP_MD_CTX_free(context)
    return ffi.string(out, 64)
end

function make.write(path, data)
    local from = 0
    while true do
        from = path:find("/", from + 1, true)
        if not from then break end
        lfs.mkdir(path:sub(1, from - 1))
    end
    local f = assert(io.open(path, "wb"))
    assert(f:write(data))
    f:close()
end

function make.read(path)
    local f = io.open(path, "rb")
    if not f then return end
    local data = f:read("*a")
    f:close()
    return data
end

--- A release's files: { path, data, here }, in manifest order.
function make.release(version, build, engine)
    return {
        { path = "release", data = version .. "\n" .. build .. "\n" },
        { path = "session.sh", data = "#!/bin/sh\n# " .. version .. "\n" },
        { path = "picture.sh", data = "#!/bin/sh\n" },
        { path = "koreader/reader.lua", data = engine or ("engine " .. ("e"):rep(200000)), here = true },
        { path = "koreader/frontend/empty.lua", data = "", here = true },
        { path = "koreader/plugins/kandleos.koplugin/main.lua", data = "-- " .. version .. "\n" },
    }
end

function make.manifest(version, build, files)
    local lines = { "version " .. version, "build " .. build }
    for _, file in ipairs(files) do
        lines[#lines + 1] = ("%s %d %s %s"):format(file.sha or crypto.digest(file.data),
            file.size or #file.data, file.here and "=" or "+", file.path)
    end
    return table.concat(lines, "\n") .. "\n"
end

--- The package's bytes. o: manifest (text), signed (what is signed instead), tail, magic.
function make.package(key, version, build, files, o)
    o = o or {}
    local manifest = o.manifest or make.manifest(version, build, files)
    local signature = make.sign(key, o.signed or ("KandleOS update 1\n" .. manifest))
    local out = { (o.magic or "KANDLEOS-UPDATE 1") .. "\n", base64(signature), "\n", #manifest, "\n", manifest }
    for _, file in ipairs(files) do
        if not file.here then out[#out + 1] = file.data end
    end
    out[#out + 1] = o.tail or ""
    return table.concat(out)
end

return make
