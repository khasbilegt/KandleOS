--- The white grounds of the sheets over a book (design/SYSTEM.md, "Overlays: the page never moves"):
--- they end between two lines of the page (ui/page_lines), so that no line is cut in half. The 2 unit
--- rule stands 4 inside a top ground (or at sheet.top_rule, in units: right under the keys, however far
--- down the next gap between lines is) and 3 below the start of a bottom one.
local log = require("kandle/log")
local page_lines = require("kandle/ui/page_lines")
local theme = require("kandle/theme")
local units = require("kandle/units")

local overlay = {}

local REACH = 120 -- units an edge may move from the design's before it stays there (a picture, say)
-- Units a bottom ground may start under the design's: the engine rounds its line grid to whole pixels,
-- and two pixels must not cost a whole line.
local SLACK = 4

--- The stretches of the screen's height that cross no line, from the top down. Lines that overlap a
--- little (tight spacing) are parted in the middle of the overlap.
local function gaps(lines)
    local list = { { -math.huge, lines[1].top } }
    for i = 1, #lines - 1 do
        local a, b = lines[i].bottom, lines[i + 1].top
        if a > b then a = math.floor((a + b) / 2); b = a end
        list[#list + 1] = { a, b }
    end
    list[#list + 1] = { lines[#lines].bottom, math.huge }
    return list
end

--- Where the two grounds end, in units. top: the design's end of the top ground (it may only grow);
--- panel: the least height of the bottom one. Either may be nil.
function overlay.edges(reader, top, panel)
    local lines = page_lines.get(reader)
    local height = require("device").screen:getHeight()
    local found = #lines > 0 and gaps(lines)
    local upper, lower
    if top then
        local want = units.u(top)
        upper = want
        for _i, gap in ipairs(found or {}) do
            if gap[2] >= want then
                upper = math.max(want, gap[1])
                break
            end
        end
        if upper - want > units.u(REACH) then upper = want end
        upper = upper / units.scale()
    end
    if panel then
        local want = height - units.u(panel)
        lower = want
        for i = #(found or {}), 1, -1 do
            local gap = found[i]
            if gap[1] <= want + units.u(SLACK) then
                lower = math.min(gap[2], math.max(gap[1], want))
                break
            end
        end
        if want - lower > units.u(REACH) then lower = want end
        lower = lower / units.scale()
    end
    return upper, lower
end

--- Moves a sheet's grounds (areas in the order of top, bottom) to new edges. True if one moved; the
--- caller then rebuilds the whole sheet over a page that repaints.
function overlay.move(sheet, top, bottom)
    local moved, whole = false, nil
    for _i, area in ipairs(sheet.areas) do
        local edge = area.dock == "top" and top or bottom
        if edge and units.u(edge) ~= units.u(area.edge) then
            moved, area.edge = true, edge
            local y = units.u(edge)
            if area.dock == "top" then
                area.dimen.h = y
            else
                area.dimen.y, area.dimen.h = y, sheet.screen_dimen.h - y
            end
        end
        whole = whole and whole:combine(area.dimen) or area.dimen:copy()
    end
    sheet.dimen = whole
    return moved
end

--- Sheet:paintTo with the reader's thinner rules. A sheet whose page has changed under it sets
--- self.remeasure = fn() -> top, bottom: it is asked here, when the page has just been drawn (KOReader
--- may render a changed book only then), and the panel is rebuilt around the new grounds.
function overlay.paint(sheet, bb)
    local measure = sheet.remeasure
    if measure then
        sheet.remeasure = nil
        local ok, top, bottom = log.try("measure page", measure)
        -- The page's own refresh covers the screen; ask again only should a ground have shrunk.
        if ok and overlay.move(sheet, top, bottom) then
            sheet:compose()
            require("ui/uimanager"):setDirty(nil, "ui", sheet.screen_dimen)
        end
    end
    for _i, area in ipairs(sheet.areas) do
        local d = area.dimen
        bb:paintRect(d.x, d.y, d.w, d.h, theme.color("paper"))
        local y = area.dock == "top" and (sheet.top_rule and units.u(sheet.top_rule) or d.h - units.u(6)) or d.y + units.u(3)
        bb:paintRect(d.x, y, d.w, units.u(theme.size.edge), theme.color("ink"))
    end
    if not sheet.failed and sheet[1] then
        local ok, err = log.try("paint sheet", sheet[1].paintTo, sheet[1], bb, 0, 0)
        if not ok then
            sheet.failed = true
            require("kandle/router").fail(sheet, err)
        end
    end
end

--- Our screens are laid out upright: a book turned to landscape is turned back before one opens over it.
function overlay.upright()
    local reader = package.loaded["apps/reader/readerui"]
    local Screen = require("device").screen
    if reader and reader.instance and Screen:getRotationMode() % 2 == 1 then
        reader.instance:handleEvent(require("ui/event"):new("SetRotationMode", Screen.DEVICE_ROTATED_UPRIGHT))
    end
end

return overlay
