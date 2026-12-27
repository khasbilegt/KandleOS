local ffi = require("ffi")
ffi.cdef("int setenv(const char *, const char *, int); int unsetenv(const char *);")
local system = require("kandle/system")

local function read(name)
    local f = io.open("/tmp/kandleos." .. name, "r")
    if not f then return end
    local text = f:read("*a")
    f:close()
    return text
end

describe("system", function()
    local ticks = 0
    local saved = package.loaded["ui/uimanager"]
    package.loaded["ui/uimanager"] = { nextTick = function() ticks = ticks + 1 end }
    os.remove("/tmp/kandleos.action")
    os.remove("/tmp/kandleos.touched")
    ffi.C.setenv("KANDLEOS_RUN_DIR", "/tmp", 1)

    it("offers only Amazon's system without the supervisor", function()
        ffi.C.unsetenv("KANDLEOS_SUPERVISED")
        eq({ false, true, false, false }, { system.supervised(), system.can("stock"), system.can("reboot"), system.can("off") })
        eq(false, system.request("reboot"))
        system.touched()
        eq({ 0 }, { ticks, read("action"), read("touched") })
    end)
    it("offers all three under it, and nothing else", function()
        ffi.C.setenv("KANDLEOS_SUPERVISED", "1", 1)
        eq({ true, true, true, true, false }, { system.supervised(), system.can("stock"), system.can("reboot"),
            system.can("off"), system.can("format") })
        eq(false, system.request("format"))
    end)
    it("writes the word, then quits", function()
        eq(true, system.request("off"))
        eq({ "off\n", 1 }, { read("action"), ticks })
    end)
    it("marks the first tap", function()
        system.touched()
        eq("1\n", read("touched"))
    end)
    it("does not quit when the word cannot be written", function()
        ffi.C.setenv("KANDLEOS_RUN_DIR", "/nowhere", 1)
        package.loaded["kandle/log"] = { err = function() end }
        eq(false, system.request("stock"))
        package.loaded["kandle/log"] = nil
    end)

    ffi.C.unsetenv("KANDLEOS_SUPERVISED")
    ffi.C.unsetenv("KANDLEOS_RUN_DIR")
    package.loaded["ui/uimanager"] = saved
end)
