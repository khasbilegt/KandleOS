-- books: empty
-- portable: yes
-- The KOReader half of dev/add_books_test.py, which sends the requests from outside the container; it does
-- nothing alone. The real screen and the real kandle/receive: only Wi-Fi is stood in for. The two halves
-- take turns through files in /out.
return {
    run = function(h)
        local NetworkMgr = require("ui/network/manager")
        NetworkMgr.isWifiOn = function() return true end
        NetworkMgr.isConnected = function() return true end
        local lfs = require("libs/libkoreader-lfs")
        local library = require("kandle/library")
        local router = require("kandle/router")
        local receive = require("kandle/receive")
        local start, info = receive.start, nil
        receive.start = function(o) -- passed on as it is; we only read what the screen was told
            local a, b = start(o)
            info = a
            h.log("receive.start:", a and a.address or tostring(b))
            return a, b
        end
        local function top() return router.current() and router.current().kandle_screen end
        local function say(name, text)
            local f = assert(io.open(h.out .. "/" .. name .. ".tmp", "w"))
            f:write(text or "")
            f:close()
            os.rename(h.out .. "/" .. name .. ".tmp", h.out .. "/" .. name)
        end
        local function hear(name)
            for _ = 1, 600 do
                if lfs.attributes(h.out .. "/" .. name) then return end
                h.wait(0.2)
            end
            error("the other side never said " .. name)
        end
        local function enter(flag)
            info = nil
            if top() == "home" then h.tap("tab_library"); h.idle() end
            h.tap("add_books"); h.wait(1.5)
            h.assert(top() == "add_books" and info and router.current().view == "ready", "not ready: " .. h.stack())
            say(flag, info.url .. "\n" .. info.address .. "\n" .. info.code)
        end

        h.idle()
        h.assert(top() == router.START, "started on: " .. h.stack())
        h.tap("tab_library"); h.idle()
        h.assert(#library.books() == 0, "the Library is not empty")
        enter("info")
        h.shot("1-ready")

        hear("uploaded") -- two books are there and a third is half way
        h.wait(3)
        h.assert(router.current().view == "list", "no list: " .. router.current().view)
        h.shot("2-arriving")
        h.tap("back"); h.idle(40)
        h.assert(top() == "library", "did not leave: " .. h.stack())
        say("left")
        hear("checked_left")

        h.assert(#library.books() == 2, "books in the Library: " .. #library.books())
        h.shot("3-library")
        for _, file in ipairs({ "moby.epub", "fieldnotes.pdf" }) do
            local at
            for i, book in ipairs(library.books()) do
                if book.file == file then at = i end
            end
            h.assert(at, file .. " is not in the Library")
            h.tap("book_" .. at); h.wait(2); h.idle(40)
            local reader = h.assert(h.reader(), file .. " did not open: " .. h.stack())
            h.assert(reader.document.file:sub(-#file) == file, "opened " .. reader.document.file)
            h.assert(reader:getCurrentPage() == 1 and reader.document:getPageCount() >= 1, file .. ": no pages")
            h.shot("4-" .. file:match("%a+$"))
            local screen = require("device").screen
            h.tap(screen:getWidth() / 2, math.floor(screen:getHeight() * 0.92)); h.idle()
            h.tap("reader_leave"); h.wait(2); h.idle(40)
            -- A closed book leaves us on the start screen.
            h.assert(not h.reader() and top() == router.START, "not back from " .. file .. ": " .. h.stack())
            h.tap("tab_library"); h.idle(40)
        end

        enter("info2")
        hear("under_way")
        h.suspend()
        say("asleep")
        hear("checked_asleep")
        h.resume(); h.wait(1); h.idle()
        h.assert(top() == "library", "after sleep: " .. h.stack())
        h.assert(#library.books() == 2, "a half file became a book")
        h.shot("5-after-sleep")
    end,
}
