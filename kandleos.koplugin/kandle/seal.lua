--- Seals a few bytes with a 32 byte secret: an HMAC-SHA256 keystream in counter mode, then an HMAC of nonce
--- and ciphertext, with a key of its own for each. web/key.html does the same in the browser.
---   seal.close(secret, purpose, nonce, text) -> nonce .. ciphertext .. tag
---   seal.open(secret, purpose, data) -> text, or nil if a byte of it was changed
--- `purpose` keeps what was sealed for one thing from being taken for another. Never the same nonce twice.
local bit = require("bit")

local seal = { NONCE = 16, TAG = 32 }
local NONCE, TAG = seal.NONCE, seal.TAG

local function hmac(key, message)
    local sha = require("ffi/sha2")
    return sha.hex2bin(sha.hmac(sha.sha256, key, message))
end

--- Both ways the same.
local function stream(secret, purpose, nonce, text)
    local enc = hmac(secret, purpose .. " enc v1")
    local out, block = {}, nil
    for i = 1, #text do
        local at = (i - 1) % 32
        if at == 0 then
            local n = (i - 1) / 32
            block = hmac(enc, nonce .. string.char(0, 0, math.floor(n / 256), n % 256))
        end
        out[i] = string.char(bit.bxor(text:byte(i), block:byte(at + 1)))
    end
    return table.concat(out)
end

local function tag_of(secret, purpose, data) return hmac(hmac(secret, purpose .. " mac v1"), data) end

function seal.close(secret, purpose, nonce, text)
    assert(#secret == 32 and #nonce == NONCE and #text < 2 ^ 20, "seal")
    local data = nonce .. stream(secret, purpose, nonce, text)
    return data .. tag_of(secret, purpose, data)
end

function seal.open(secret, purpose, data)
    if #data <= NONCE + TAG then return end
    local expected = tag_of(secret, purpose, data:sub(1, -TAG - 1))
    -- Every byte is looked at, so that the time taken says nothing about the tag.
    local differs = 0
    for i = 1, TAG do differs = bit.bor(differs, bit.bxor(data:byte(#data - TAG + i), expected:byte(i))) end
    if differs ~= 0 then return end
    return stream(secret, purpose, data:sub(1, NONCE), data:sub(NONCE + 1, -TAG - 1))
end

return seal
