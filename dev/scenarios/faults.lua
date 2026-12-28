-- books: dune kubernetes
-- portable: yes
-- What goes wrong on a real device: a font that does not load, a sidecar with wrong types, sleep while a
-- cover is made, a cover cache that cannot be written, a confirm sheet that cannot be built, double taps.
return {
    setup = function(h)
        local Font = require("ui/font")
        local getFace = Font.getFace
        Font.getFace = function(self, path, ...) -- as with a half-copied file
            if tostring(path):find("Commissioner-SemiBold", 1, true) then return nil end
            return getFace(self, path, ...)
        end
        h.seed("kubernetes", { data = { chapter = 5, passage = {}, percent = "x", seconds_left = "y" } })
        local doc = require("docsettings"):open(h.book("kubernetes"))
        doc:saveSetting("doc_props", 5)
        doc:flush()
    end,
    run = function(h)
        local lfs = require("libs/libkoreader-lfs")
        local ffiutil = require("ffi/util")
        local router = require("kandle/router")
        local library = require("kandle/library")
        local covers = require("kandle/covers")

        h.assert(h.find("tab_library"), "no Home: " .. h.stack())
        h.shot("home")

        -- A double tap is two taps: input is put off for a moment as a screen or sheet comes and goes.
        local input, held = require("device").input, {}
        local inhibit = input.inhibitInputUntil
        input.inhibitInputUntil = function(self, seconds)
            if seconds then held[#held + 1] = seconds end
            return inhibit(self, seconds)
        end
        router.tab("settings") h.idle()
        h.assert(#held == 1 and held[1] == 0.4, "not held after a screen: " .. #held)
        h.tap("sleep_after") h.idle()
        h.assert(#held == 2, "not held after opening: " .. #held)
        router.back() h.idle()
        h.assert(#held == 3, "not held after going back: " .. #held)
        input.inhibitInputUntil = inhibit

        -- The confirm sheet cannot be built: leaving still works.
        local system = require("kandle/system")
        local asked = {}
        local request, can = system.request, system.can
        system.request = function(action) asked[#asked + 1] = action end
        system.can = function() return true end
        router.register("power", function() error("thrown on purpose building the sheet") end)
        router.tab("settings") h.idle()
        h.tap("leave") h.idle()
        h.tap("stock") h.idle()
        h.assert(asked[1] == "stock", "no way out from Settings")
        system.request, system.can = request, can

        local function add(name)
            local path = h.books_dir .. "/" .. name
            -- Once: a second copy may get a new time, and with it a new key.
            if not lfs.attributes(path) then os.execute(("cp '%s' '%s'"):format(h.book("dune"), path)) end
            library.refresh()
            for _, book in ipairs(library.books()) do
                if book.path == path then return book end
            end
        end

        -- The Kindle sleeps an hour in the middle of an extraction: the job is not given up.
        router.tab("settings") h.idle()
        local extract, real = covers.extract, os.time
        covers.extract = function(path, key) ffiutil.sleep(3) return extract(path, key) end
        local book = add("slept.epub")
        library.ensureMetadata({ book })
        h.wait(0.1)
        os.time = function(t) if t then return real(t) end return real() + 3600 end
        h.wait(1.5)
        os.time = real
        h.idle()
        covers.extract = extract
        local meta = covers.load(book.key)
        h.assert(meta and not meta.failed and meta.title, "the sleep cost the book its title")

        -- An extraction cut off by a restart gets one more try, not a third.
        book = add("cut.epub")
        covers.markFailed(book.key)
        library.refresh()
        h.assert(not add("cut.epub").meta_ready, "one failure and never again")
        covers.markFailed(book.key)
        h.assert(add("cut.epub").meta_ready, "a book that failed twice is tried for ever")

        -- A cache that cannot be written: each book is tried once, then the screen is left alone.
        local run, mark = ffiutil.runInSubProcess, covers.markFailed
        local jobs = 0
        ffiutil.runInSubProcess = function(...) jobs = jobs + 1 return run(...) end
        covers.markFailed, covers.extract = function() end, function() end
        add("full.epub")
        router.tab("library") h.wait(3)
        local once = jobs
        h.assert(once > 0, "nothing was extracted")
        local refreshes = h.watchRefreshes()
        h.wait(3)
        h.assert(jobs == once, "extracted over and over: " .. jobs)
        h.assert(#refreshes == 0, "redrawn while idle: " .. #refreshes)
        ffiutil.runInSubProcess, covers.markFailed, covers.extract = run, mark, extract
    end,
}
