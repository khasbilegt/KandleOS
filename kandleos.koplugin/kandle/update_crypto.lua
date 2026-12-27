--- Ed25519 and SHA-256 from KOReader's libcrypto. Only a return value of 1 is good.
--- No KOReader modules but ffi/loadlib: the specs load this on bare luajit.
local ffi = require("ffi")
require("ffi/loadlib")
local bit = require("bit")

local lib = ffi.loadlib("crypto", "57")

-- One by one: a name declared elsewhere must not lose the others. void * throughout, so that no type
-- of another module's declarations is defined twice.
for _, declaration in ipairs({
    "int OBJ_sn2nid(const char *);",
    "void *EVP_PKEY_new_raw_public_key(int, void *, const unsigned char *, size_t);",
    "void EVP_PKEY_free(void *);",
    "void *EVP_MD_CTX_new(void);",
    "void EVP_MD_CTX_free(void *);",
    "int EVP_DigestVerifyInit(void *, void **, const void *, void *, void *);",
    "int EVP_DigestVerify(void *, const unsigned char *, size_t, const unsigned char *, size_t);",
    "const void *EVP_sha256(void);",
    "int EVP_DigestInit_ex(void *, const void *, void *);",
    "int EVP_DigestUpdate(void *, const void *, size_t);",
    "int EVP_DigestFinal_ex(void *, unsigned char *, unsigned int *);",
}) do
    pcall(ffi.cdef, declaration)
end

local crypto = {}

--- Strict base64: the padded form only. nil for anything else.
function crypto.unbase64(text)
    if type(text) ~= "string" or #text % 4 ~= 0 or not text:match("^[A-Za-z0-9+/]*=?=?$") then return end
    local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
    local out, value, bits = {}, 0, 0
    for char in text:gsub("=", ""):gmatch(".") do
        value = value * 64 + alphabet:find(char, 1, true) - 1
        bits = bits + 6
        if bits >= 8 then
            bits = bits - 8
            out[#out + 1] = string.char(bit.rshift(value, bits))
            value = bit.band(value, bit.lshift(1, bits) - 1)
        end
    end
    return table.concat(out)
end

--- The key type's number: LibreSSL (KOReader's) and OpenSSL differ in it, and in how they spell the name.
function crypto.ed25519()
    local kind = lib.OBJ_sn2nid("Ed25519")
    if kind == 0 then kind = lib.OBJ_sn2nid("ED25519") end
    return kind
end

--- True only if `signature` (64 bytes) is that of `message` under the raw public `key` (32 bytes).
function crypto.verify(key, signature, message)
    if type(key) ~= "string" or #key ~= 32 or type(signature) ~= "string" or #signature ~= 64 then return false end
    -- OpenSSL and LibreSSL number the key types differently.
    local kind = crypto.ed25519()
    if kind == 0 then return false end
    local pkey = lib.EVP_PKEY_new_raw_public_key(kind, nil, key, #key)
    if pkey == nil then return false end
    local context = lib.EVP_MD_CTX_new()
    local good = context ~= nil
        and lib.EVP_DigestVerifyInit(context, nil, nil, nil, pkey) == 1
        and lib.EVP_DigestVerify(context, signature, #signature, message, #message) == 1
    if context ~= nil then lib.EVP_MD_CTX_free(context) end
    lib.EVP_PKEY_free(pkey)
    return good
end

--- A running SHA-256: h:add(data), then h:hex() once, which frees it.
function crypto.sha256()
    local context = lib.EVP_MD_CTX_new()
    assert(context ~= nil, "no digest context")
    ffi.gc(context, lib.EVP_MD_CTX_free)
    assert(lib.EVP_DigestInit_ex(context, lib.EVP_sha256(), nil) == 1, "sha256")
    return {
        add = function(_, data) assert(lib.EVP_DigestUpdate(context, data, #data) == 1, "sha256") end,
        hex = function()
            local out, size = ffi.new("unsigned char[64]"), ffi.new("unsigned int[1]")
            assert(lib.EVP_DigestFinal_ex(context, out, size) == 1 and size[0] == 32, "sha256")
            lib.EVP_MD_CTX_free(ffi.gc(context, nil))
            context = nil
            return (ffi.string(out, 32):gsub(".", function(c) return ("%02x"):format(c:byte()) end))
        end,
    }
end

function crypto.digest(data)
    local h = crypto.sha256()
    h:add(data)
    return h:hex()
end

return crypto
