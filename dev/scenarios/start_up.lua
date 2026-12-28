-- books: dune
-- portable: yes
-- Start-up and app mode: what the Kindle starts with is read and written where the hook looks, the tile for
-- Amazon's library is there before KandleOS stops starting by itself, and leaving says what it does.
return {
    run = function(h)
        local ffi = require("ffi")
        local lfs = require("libs/libkoreader-lfs")
        ffi.cdef("int setenv(const char *, const char *, int); int unsetenv(const char *);")
        local make = dofile("/dev-kandle/tests/update_package.lua")
        local router, system, startup = require("kandle/router"), require("kandle/system"), require("kandle/startup")
        local top = "/root/startup"
        startup.configure{ state = top .. "/state", hook = top .. "/hook", top = top, documents = top .. "/documents" }
        for _, dir in ipairs({ top, top .. "/state", top .. "/documents" }) do lfs.mkdir(dir) end
        make.write(top .. "/KandleOS.sh", "tile\n")
        local function mode() return make.read(top .. "/state/mode") end
        local function screen() return router.current().kandle_screen end

        h.idle(40)
        h.settings()
        h.assert(not h.find("start_up") and not startup.set("amazon"), "Start-up without a supervisor")
        ffi.C.setenv("KANDLEOS_SUPERVISED", "1", 1)
        ffi.C.setenv("KANDLEOS_APP", "1", 1)
        ffi.C.setenv("KANDLEOS_RUN_DIR", top, 1)

        -- App mode, never installed: said how, and nothing to tap.
        router.current():rebuild(); h.idle()
        h.shot("0-settings-app")
        h.tap("start_up"); h.idle()
        h.assert(screen() == "start_up" and startup.current() == "amazon", h.stack())
        h.shot("1-no-hook")
        h.tap("start_kandleos"); h.idle()
        h.assert(startup.current() == "amazon" and not mode(), "written without the hook")
        h.tap("back"); h.idle()

        -- The hook is there.
        make.write(top .. "/hook", "hook")
        make.write(top .. "/state/fails", "2\n")
        for _, odd in ipairs({ "off\n", "once\n", "", "onn\n" }) do
            make.write(top .. "/state/mode", odd)
            h.assert(startup.current() == "amazon", "mode " .. odd)
        end
        h.tap("start_up"); h.idle()
        h.tap("start_kandleos"); h.idle()
        h.assert(mode() == "on\n" and make.read(top .. "/state/fails") == "0\n", "not saved: " .. tostring(mode()))
        h.shot("2-kandleos")
        h.assert(not lfs.attributes(top .. "/documents/KandleOS.sh"), "a tile nobody needs")
        h.tap("start_amazon"); h.idle()
        h.assert(mode() == "off\n" and make.read(top .. "/documents/KandleOS.sh") == "tile\n", "no way back")
        h.shot("3-amazon")

        -- A SAFE file holds the Kindle on Amazon's system: shown so, and choosing KandleOS takes it away.
        h.tap("start_kandleos"); h.idle()
        make.write(top .. "/SAFE", "")
        h.assert(startup.current() == "amazon" and mode() == "on\n", "SAFE is not seen")
        h.tap("back"); h.idle(); h.tap("start_up"); h.idle()
        h.tap("start_kandleos"); h.idle()
        h.assert(startup.current() == "kandleos" and not lfs.attributes(top .. "/SAFE"), "SAFE still holds it")
        h.tap("start_amazon"); h.idle()

        -- No tile to give and none there: it stays as it was, and says so.
        h.tap("start_kandleos"); h.idle()
        os.remove(top .. "/documents/KandleOS.sh"); os.remove(top .. "/KandleOS.sh")
        h.tap("start_amazon"); h.idle()
        h.assert(mode() == "on\n" and startup.current() == "kandleos", "no way into KandleOS any more")
        h.shot("4-not-saved")
        h.tap("back"); h.idle()
        h.assert(screen() == "settings", h.stack())

        -- Leaving: closed in app mode, a restart otherwise.
        local requests = {}
        system.request = function(action) requests[#requests + 1] = action end
        h.tap("leave"); h.idle(); h.shot("5-leave-app")
        h.tap("stock"); h.idle(); h.shot("6-close")
        h.tap("yes"); h.idle()
        h.assert(#requests == 1 and requests[1] == "stock", "requests " .. #requests)
        ffi.C.unsetenv("KANDLEOS_APP")
        h.tap("leave"); h.idle(); h.shot("7-leave-full")
        h.tap("cancel"); h.idle()
        ffi.C.unsetenv("KANDLEOS_SUPERVISED")
        ffi.C.unsetenv("KANDLEOS_RUN_DIR")
    end,
}
