-- The candle as SVG, 552x576: candle_disc(), unlit() and out() of design/v1 in Lua. candle(left, state) with
-- left = share of the book still to read, 0..1. Its light is a black disc that goes down with the wax and sets
-- behind the table. state, for the start-up pictures: "unlit", or "out" with a thread of smoke.
-- Plain paths only: NanoSVG draws it.
local fmt, sqrt = string.format, math.sqrt
local INK, PAPER = "#000000", "#ffffff"
local W, H = 552, 576
local BASE, FULL, X = 512, 300, 276 -- the table, a whole candle, the middle
local HALF, R = 23, 128 -- half the candle's width, the light

local function solid(d, color) return fmt('<path d="%s" fill="%s"/>', d, color or INK) end

local function bar(x, y, w, h, color)
    return fmt('<rect x="%.1f" y="%.1f" width="%.1f" height="%.1f" fill="%s"/>', x, y, w, h, color or INK)
end

--- A flame, h high, whose foot is at x, y.
local function flame(x, y, h, color)
    local w = h * 0.23
    return solid(fmt("M%.1f %.1fC%.1f %.1f %.1f %.1f %.1f %.1f", x, y - h, x + w * 0.35, y - h * 0.72,
                     x + w * 1.25, y - h * 0.5, x + w, y - h * 0.22)
              .. fmt("C%.1f %.1f %.1f %.1f %.1f %.1f", x + w * 0.8, y - h * 0.03, x + w * 0.35, y, x, y)
              .. fmt("C%.1f %.1f %.1f %.1f %.1f %.1f", x - w * 0.35, y, x - w * 0.8, y - h * 0.03, x - w, y - h * 0.22)
              .. fmt("C%.1f %.1f %.1f %.1f %.1f %.1fZ", x - w * 1.2, y - h * 0.48, x - w * 0.3, y - h * 0.66, x, y - h),
                 color)
end

local TABLE = bar(X - 190, BASE - 2, 380, 4)

local function dark(smoke)
    local top = BASE - FULL
    local s = bar(X - HALF, top, 2 * HALF, FULL) .. bar(X - 1.75, top - 18, 3.5, 18) .. TABLE
    if not smoke then return s end
    return s .. fmt('<path d="M%d %dC%d %d %d %d %d %dS%d %d %d %d" fill="none" stroke="%s" stroke-width="3.5" '
                    .. 'stroke-linecap="round"/>', X, top - 28, X - 26, top - 62, X + 24, top - 92, X, top - 126,
                    X - 10, top - 150, X + 1, top - 164, INK)
end

local function lit(left)
    local top = BASE - math.max(12, FULL * math.min(1, math.max(0, left)))
    local cy, s = top - 34, nil
    if cy + R > BASE then -- setting
        local half = sqrt(R * R - (BASE - cy) ^ 2)
        s = solid(fmt("M%.1f %dA%d %d 0 %d 1 %.1f %dZ", X - half, BASE, R, R, BASE > cy and 1 or 0, X + half, BASE))
            .. bar(X - HALF, top, 2 * HALF, BASE - top, PAPER)
    else
        -- The candle is white where it stands in the light, and black below it.
        local edge = cy + sqrt(R * R - HALF * HALF)
        s = fmt('<circle cx="%d" cy="%.1f" r="%d" fill="%s"/>', X, cy, R, INK)
            .. solid(fmt("M%d %.1fH%dV%.1fA%d %d 0 0 1 %d %.1fZ", X - HALF, top, X + HALF, edge, R, R, X - HALF, edge), PAPER)
            .. solid(fmt("M%d %.1fA%d %d 0 0 0 %d %.1fV%dH%dZ", X - HALF, edge, R, R, X + HALF, edge, BASE, X - HALF))
    end
    return s .. bar(X - 1.75, top - 18, 3.5, 18, PAPER) .. flame(X, top - 12, 70, PAPER) .. TABLE
end

return function(left, state)
    local body = (state == "unlit" or state == "out") and dark(state == "out") or lit(left)
    return fmt('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d">', W, H, W, H)
           .. body .. "</svg>\n"
end
