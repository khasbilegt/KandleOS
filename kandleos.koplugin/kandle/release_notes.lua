--- Reads what a version changed: CHANGELOG.md in this folder's parent, and the releases as GitHub tells them.
--- Text only; nothing of KOReader but its JSON, so that the specs load it on bare luajit.
local format = {}

local MAX_NOTES, MAX_LINE = 40, 600

--- Markdown as far as these notes use it. Paragraph lines are joined, as Markdown means them.
function format.notes(text)
    local notes, open = {}, false
    for line in (tostring(text or "") .. "\n"):gsub("\r", ""):gmatch("([^\n]*)\n") do
        local bullet = line:match("^%s*[%-%*]%s+(.*)$")
        local words = (bullet or line):gsub("%[([^%]]*)%]%([^%)]*%)", "%1"):gsub("[`*]", ""):gsub("<[^>]*>", "")
        words = words:gsub("^#+%s*", ""):gsub("[%z\1-\31\127]", " "):gsub("%s+", " "):gsub("'", "\226\128\153"):match("^%s*(.-)%s*$")
        if words == "" then
            open = false
        elseif open and not bullet then
            local last = notes[#notes]
            last.text = last.text .. " " .. words
        elseif #notes < MAX_NOTES then
            notes[#notes + 1] = { text = words, bullet = bullet and true or false }
            open = true
        else
            open = false
        end
    end
    for _i, note in ipairs(notes) do
        if #note.text > MAX_LINE then note.text = note.text:sub(1, MAX_LINE):gsub("[\194-\244][\128-\191]*$", "") .. "\226\128\166" end
    end
    return notes
end

--- CHANGELOG.md: "## 1.0.0 (2026-12-28)" and what follows it.
function format.changelog(text)
    local list, now = {}, nil
    for line in (tostring(text or "") .. "\n"):gmatch("([^\n]*)\n") do
        local version, date = line:match("^## ([%w%.%+%-]+) %((%d%d%d%d%-%d%d%-%d%d)%)%s*$")
        if version then
            now = { version = version, date = date, body = {} }
            list[#list + 1] = now
        elseif now then
            now.body[#now.body + 1] = line
        end
    end
    for _i, release in ipairs(list) do
        release.notes, release.body = format.notes(table.concat(release.body, "\n")), nil
    end
    return list
end

--- GitHub's answer as our list; nil if it is something else. A release without a package of ours is left out.
function format.parse(text)
    local ok, all = pcall(function() return require("rapidjson").decode(text) end)
    if not ok or type(all) ~= "table" or (all[1] == nil and next(all) ~= nil) then return end
    local list = {}
    for _i, item in ipairs(all) do
        if type(item) == "table" and item.draft == false and item.prerelease == false and type(item.assets) == "table" then
            local release = { date = tostring(item.published_at):match("^%d%d%d%d%-%d%d%-%d%d"),
                              notes = format.notes(type(item.body) == "string" and item.body or "") }
            for _j, asset in ipairs(item.assets) do
                local name = type(asset) == "table" and tostring(asset.name) or ""
                local version, build = name:match("^kandleos%-([%w%.%+]+)%-(%d+)%.kandle$")
                local whole
                if not version then
                    version, build = name:match("^kandleos%-([%w%.%+]+)%-(%d+)%-full%.kandle$")
                    whole = version ~= nil
                end
                if version and #version <= 32 and #build <= 15 and type(asset.browser_download_url) == "string"
                        and type(asset.size) == "number" and asset.size > 0 then
                    release.version, release.build = version, tonumber(build)
                    release[whole and "full" or "update"] = { url = asset.browser_download_url, size = asset.size }
                end
            end
            if release.version and (release.update or release.full) then list[#list + 1] = release end
        end
    end
    table.sort(list, function(a, b) return a.build > b.build end)
    return list
end

return format
