--- What the Kindle starts with, and how KandleOS runs now (docs/SYSTEM-LAYER.md).
---   startup.app()            true in app mode: opened from Amazon's library, beside its interface
---   startup.current()        "kandleos" or "amazon": what the next start opens
---   startup.can(choice)      whether set() can do it: KandleOS needs the start-up hook, which only a tap on
---                            "KandleOS boot 3" in Amazon's library writes
---   startup.set(choice)      true, or false if it could not be saved
---   startup.label()          for Settings
local lfs = require("libs/libkoreader-lfs")
local system = require("kandle/system")
local _ = require("kandle/gettext")

local startup = {}
local place = { state = "/var/local/kandleos", hook = "/etc/upstart/kandleos.conf", top = "/mnt/us/kandleos",
                documents = "/mnt/us/documents" }

--- For the tests.
function startup.configure(o) for name, value in pairs(o) do place[name] = value end end

local function read(path)
    local file = io.open(path, "rb")
    if not file then return end
    local text = file:read(65536)
    file:close()
    return text
end

local function write(path, text)
    local file = io.open(path .. ".tmp", "wb")
    if not file then return false end
    local ok = file:write(text) and require("ffi/util").fsyncOpenedFile(file)
    ok = file:close() and ok
    if ok and os.rename(path .. ".tmp", path) then return true end
    os.remove(path .. ".tmp")
    return false
end

function startup.app() return system.supervised() and os.getenv("KANDLEOS_APP") == "1" end

local function hooked() return lfs.attributes(place.hook, "mode") == "file" end

--- A file the person puts there to stay on Amazon's system; the hook obeys it whatever the mode is.
local function safe() return place.top .. "/SAFE" end

function startup.current()
    return hooked() and not lfs.attributes(safe(), "mode") and (read(place.state .. "/mode") or ""):match("^on%s*$") and "kandleos" or "amazon"
end

function startup.can(choice)
    if not system.supervised() then return false end
    return choice == "amazon" or choice == "kandleos" and hooked()
end

--- What is tapped in Amazon's library to come back here.
local function tile()
    local path = place.documents .. "/KandleOS.sh"
    if lfs.attributes(path, "mode") == "file" then return true end
    local text = read(place.top .. "/KandleOS.sh")
    return text ~= nil and write(path, text)
end

function startup.set(choice)
    if not startup.can(choice) then return false end
    if choice == "amazon" then
        -- First the way back into KandleOS, then the start without it.
        return tile() and write(place.state .. "/mode", "off\n")
    end
    -- Chosen here, after the file was put there: it would silently undo the choice.
    if lfs.attributes(safe(), "mode") == "file" and not os.remove(safe()) then return false end
    -- This screen works, so what failed before no longer counts.
    return write(place.state .. "/fails", "0\n") and write(place.state .. "/mode", "on\n")
end

function startup.label() return startup.current() == "kandleos" and "KandleOS" or _("Amazon’s system") end

return startup
