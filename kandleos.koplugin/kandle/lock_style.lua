--- The lockscreen's choices, and the photo sent for it. The settings are shared by both release slots:
--- a value of a wrong type or an unknown style reads as the default.
---   current(), set(id), label(), shows(part), setShows(part, on), found(), setFound(text)
---   photoDir(), photoFile(which), hasPhoto(), photoSizes(); pictureInfo(data), decode(source, dir, sizes)
--- No KOReader modules at the top: the receiver's child and the specs load this.
local lock_style = {}

local STYLE, FOUND = "kandleos_lock_style", "kandleos_found"
local PART = { title = "kandleos_lock_title", progress = "kandleos_lock_progress", found = "kandleos_lock_found" }

local function id(s) return s end
--- In the order of the picker.
lock_style.STYLES = {
    { id = "candle", name = id("Candle") }, { id = "cover", name = id("Cover") },
    { id = "quote", name = id("Quote") }, { id = "photo", name = id("Photo") }, { id = "plain", name = id("Plain") },
}

local by_id = {}
for _, style in ipairs(lock_style.STYLES) do by_id[style.id] = style end

function lock_style.current()
    local value = G_reader_settings:readSetting(STYLE)
    return by_id[value] and value or "candle"
end

function lock_style.set(value)
    if by_id[value] then G_reader_settings:saveSetting(STYLE, value) end
end

--- The current style's name, as Settings shows it.
function lock_style.label()
    return require("kandle/gettext")(by_id[lock_style.current()].name)
end

--- "title" (title and author), "progress" or "found" (the "if found" line): on unless turned off.
function lock_style.shows(part)
    return G_reader_settings:readSetting(PART[part]) ~= false
end

function lock_style.setShows(part, on)
    if on then G_reader_settings:delSetting(PART[part]) else G_reader_settings:saveSetting(PART[part], false) end
end

--- The "if found" words, or nil.
function lock_style.found()
    local words = G_reader_settings:readSetting(FOUND)
    if type(words) == "string" and words:find("%S") then return words end
end

--- Words typed on the phone; typing some turns the line on.
function lock_style.setFound(words)
    if type(words) ~= "string" or not words:find("%S") then
        G_reader_settings:delSetting(FOUND)
    else
        G_reader_settings:saveSetting(FOUND, words)
        lock_style.setShows("found", true)
    end
end

-- The photo --------------------------------------------------------------------------------------------

--- "screen" is the whole screen; "field" is where the candle stands, above the title.
local FILES = { screen = "photo.png", field = "photo-field.png" }
-- A PNG is unpacked whole, in colour, so it gets less than a JPEG. 16-bit PNGs and four-colour (CMYK) JPEGs
-- take about twice as much for each pixel, and count twice (`weight`).
local MAX_PIXELS = { jpeg = 40 * 1000 * 1000, png = 16 * 1000 * 1000 }
local ALLOWANCE = 220 * 1024 * 1024 -- address space the decoder may add to what it inherits
lock_style.TOO_MANY, lock_style.UNREADABLE = 2, 3

function lock_style.photoDir()
    local lfs = require("libs/libkoreader-lfs")
    local dir = require("datastorage"):getDataDir() .. "/kandleos-lock"
    lfs.mkdir(dir)
    return dir
end

function lock_style.photoFile(which)
    return require("datastorage"):getDataDir() .. "/kandleos-lock/" .. FILES[which]
end

function lock_style.hasPhoto()
    local lfs = require("libs/libkoreader-lfs")
    for which in pairs(FILES) do
        if lfs.attributes(lock_style.photoFile(which), "mode") ~= "file" then return false end
    end
    return true
end

--- In pixels, upright.
function lock_style.photoSizes()
    local Screen = require("device").screen
    local w, h = Screen:getWidth(), Screen:getHeight()
    if w > h then w, h = h, w end
    local unit = w / 600
    return { screen = { w, h }, field = { math.floor(552 * unit + 0.5), math.floor(576 * unit + 0.5) } }
end

local function number(data, at, n, little)
    local a, b, c, d = data:byte(at, at + n - 1)
    if not a or (n > 1 and not b) or (n > 2 and not d) then return end
    if n == 2 then return little and b * 256 + a or a * 256 + b end
    if little then a, b, c, d = d, c, b, a end
    return ((a * 256 + b) * 256 + c) * 256 + d
end

--- EXIF's orientation (1 to 8) in the APP1 segment that starts at `at`.
local function orientation(data, at)
    if data:sub(at, at + 5) ~= "Exif\0\0" then return end
    local tiff = at + 6
    local order = data:sub(tiff, tiff + 1)
    if order ~= "II" and order ~= "MM" then return end
    local little = order == "II"
    local ifd = number(data, tiff + 4, 4, little)
    if not ifd then return end
    local count = number(data, tiff + ifd, 2, little)
    for i = 0, (count or 0) - 1 do
        local entry = tiff + ifd + 2 + i * 12
        if number(data, entry, 2, little) == 0x0112 then
            local value = number(data, entry + 8, 2, little)
            return value and value >= 1 and value <= 8 and value or nil
        end
    end
end

--- What the bytes say they are: { kind = "png"|"jpeg", w, h, orientation }, or nil for anything else.
function lock_style.pictureInfo(data)
    if data:sub(1, 8) == "\137PNG\r\n\26\n" then
        if data:sub(13, 16) ~= "IHDR" then return end
        local w, h = number(data, 17, 4), number(data, 21, 4)
        if w and h and w > 0 and h > 0 then
            return { kind = "png", w = w, h = h, orientation = 1, weight = data:byte(25) == 16 and 2 or 1 }
        end
        return
    end
    if data:sub(1, 3) ~= "\255\216\255" then return end
    local at, turned = 3, 1
    while at + 3 <= #data do
        local mark, kind = data:byte(at, at + 1)
        if mark ~= 0xFF then return end
        if kind == 0xFF then
            at = at + 1
        elseif kind == 0x01 or (kind >= 0xD0 and kind <= 0xD9) then
            at = at + 2
        elseif kind == 0xDA then
            return
        else
            local length = number(data, at + 2, 2)
            if not length or length < 2 then return end
            if kind == 0xE1 then turned = orientation(data, at + 4) or turned end
            if kind >= 0xC0 and kind <= 0xCF and kind ~= 0xC4 and kind ~= 0xC8 and kind ~= 0xCC then
                local h, w = number(data, at + 5, 2), number(data, at + 7, 2)
                if w and h and w > 0 and h > 0 then
                    return { kind = "jpeg", w = w, h = h, orientation = turned,
                             weight = data:byte(at + 9) == 4 and 2 or 1 }
                end
                return
            end
            at = at + 2 + length
        end
    end
end

--- So that a picture cannot take the Kindle's memory: the decoder dies instead.
local function limit_memory(allowance)
    local ffi = require("ffi")
    local f = io.open("/proc/self/status", "r")
    if not f then return end
    local size = tonumber(f:read("*a"):match("VmSize:%s*(%d+)"))
    f:close()
    if not size then return end
    pcall(ffi.cdef, [[
        struct kandle_rlimit { unsigned long cur; unsigned long max; };
        int setrlimit(int, const struct kandle_rlimit *);
    ]])
    local bytes = size * 1024 + allowance
    if ffi.abi("32bit") and bytes >= 2 ^ 32 then return end
    ffi.C.setrlimit(9, ffi.new("struct kandle_rlimit", bytes, bytes)) -- RLIMIT_AS
end

--- The picture in greys, what was transparent white.
local function grey_of(data, info)
    local Blitbuffer = require("ffi/blitbuffer")
    if info.kind == "jpeg" then
        local ok, bb = pcall(function() return (require("ffi/jpeg").openDocumentFromMem(data, false)) end)
        if ok then return bb end
    end
    -- MuPDF also takes the JPEGs TurboJPEG complains about.
    local image = require("ffi/mupdf").renderImage(data, #data)
    local grey = Blitbuffer.new(image:getWidth(), image:getHeight(), Blitbuffer.TYPE_BB8)
    grey:fill(Blitbuffer.COLOR_WHITE)
    local kind = image:getType()
    local blit = (kind == Blitbuffer.TYPE_BB8A or kind == Blitbuffer.TYPE_BBRGB32) and grey.pmulalphablitFrom
        or grey.blitFrom
    blit(grey, image, 0, 0, 0, 0, image:getWidth(), image:getHeight())
    image:free()
    return grey
end

--- `source` (BB8) filling tw x th after turning it as EXIF says: scaled, the overhang cut off evenly.
local function cover(source, tw, th, turn)
    local ffi = require("ffi")
    local Blitbuffer = require("ffi/blitbuffer")
    local sw, sh = tw, th
    if turn >= 5 then sw, sh = th, tw end
    local iw, ih = source:getWidth(), source:getHeight()
    local cw, ch = iw, math.max(1, math.floor(iw * sh / sw + 0.5))
    if ch > ih then cw, ch = math.max(1, math.floor(ih * sw / sh + 0.5)), ih end
    local cut = Blitbuffer.new(cw, ch, Blitbuffer.TYPE_BB8)
    cut:blitFrom(source, 0, 0, math.floor((iw - cw) / 2), math.floor((ih - ch) / 2), cw, ch)
    local scaled = cut
    if cw ~= sw or ch ~= sh then
        scaled = require("ffi/mupdf").scaleBlitBuffer(cut, sw, sh)
        cut:free()
    end
    local out = Blitbuffer.new(tw, th, Blitbuffer.TYPE_BB8)
    local from, to = ffi.cast("uint8_t *", scaled.data), ffi.cast("uint8_t *", out.data)
    local from_stride, to_stride = tonumber(scaled.stride), tonumber(out.stride)
    for y = 0, th - 1 do
        for x = 0, tw - 1 do
            local u, v = x, y
            if turn == 2 then u = sw - 1 - x
            elseif turn == 3 then u, v = sw - 1 - x, sh - 1 - y
            elseif turn == 4 then v = sh - 1 - y
            elseif turn == 5 then u, v = y, x
            elseif turn == 6 then u, v = y, sh - 1 - x
            elseif turn == 7 then u, v = sw - 1 - y, sh - 1 - x
            elseif turn == 8 then u, v = sw - 1 - y, x
            end
            to[y * to_stride + x] = from[v * from_stride + u]
        end
    end
    scaled:free()
    return out
end

--- To the screen's 16 greys, the error passed on to the neighbours (Floyd-Steinberg).
local function dither(bb)
    local ffi = require("ffi")
    local w, h, stride = bb:getWidth(), bb:getHeight(), tonumber(bb.stride)
    local data = ffi.cast("uint8_t *", bb.data)
    local here, below = ffi.new("float[?]", w + 2), ffi.new("float[?]", w + 2)
    for y = 0, h - 1 do
        for x = 0, w - 1 do
            local value = data[y * stride + x] + here[x + 1]
            local level = math.max(0, math.min(15, math.floor(value / 17 + 0.5)))
            data[y * stride + x] = level * 17
            local err = (value - level * 17) / 16
            here[x + 2] = here[x + 2] + err * 7
            below[x] = below[x] + err * 3
            below[x + 1] = below[x + 1] + err * 5
            below[x + 2] = below[x + 2] + err
        end
        here, below = below, here
        ffi.fill(below, ffi.sizeof("float") * (w + 2))
    end
end

--- For a process of its own: reads the picture at `source` and writes the two photo files into `dir`,
--- sizes as photoSizes(). Returns 0, TOO_MANY or UNREADABLE; on failure the old photo stays.
--- allowance: bytes of memory it may add, for the tests.
function lock_style.decode(source, dir, sizes, allowance)
    local f = io.open(source, "rb")
    if not f then return lock_style.UNREADABLE end
    local data = f:read("*a")
    f:close()
    local info = lock_style.pictureInfo(data)
    if not info then return lock_style.UNREADABLE end
    if info.w * info.h * info.weight > MAX_PIXELS[info.kind] then return lock_style.TOO_MANY end
    limit_memory(allowance or ALLOWANCE)
    local grey = grey_of(data, info)
    local made = {}
    for which, name in pairs(FILES) do
        local picture = cover(grey, sizes[which][1], sizes[which][2], info.orientation)
        dither(picture)
        -- Named like an unfinished upload, so that the receiver's tidying removes it if we die.
        local part = ("%s/.kandle-upload-%s.part"):format(dir, which)
        made[part] = dir .. "/" .. name
        local written = picture:writePNG(part)
        picture:free()
        if not written then
            for path in pairs(made) do os.remove(path) end
            return lock_style.UNREADABLE
        end
    end
    for part, final in pairs(made) do
        if not os.rename(part, final) then return lock_style.UNREADABLE end
    end
    return 0
end

return lock_style
