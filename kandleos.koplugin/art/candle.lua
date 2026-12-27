-- The lockscreen candle as SVG, 552x576: design/lib/kandle.py candle() in Lua. candle(left, state) with
-- left = share of the book still to read, 0..1; state "lit" or "out" (start-up pictures): no height scale.
local bit = require("bit")
local sin, cos, min, max, floor, pi = math.sin, math.cos, math.min, math.max, math.floor, math.pi
local fmt = string.format
local INK, PAPER = "#000000", "#ffffff"

--- Python's random.Random(seed).uniform (MT19937), so the cuts land where the design has them.
local function seeded(seed)
    local function u32(v) return v % 4294967296 end
    local function mul(a, b) return u32((a % 65536) * b + ((floor(a / 65536) * b) % 65536) * 65536) end
    local function mix(a) return u32(bit.bxor(a, bit.rshift(a, 30))) end
    local mt, i = { [0] = 19650218 }, 1
    for n = 1, 623 do mt[n] = u32(mul(mix(mt[n - 1]), 1812433253) + n) end
    local function step(factor, add)
        mt[i] = u32(u32(bit.bxor(mt[i], mul(mix(mt[i - 1]), factor))) + add)
        i = i + 1
        if i >= 624 then mt[0], i = mt[623], 1 end
    end
    for _ = 1, 624 do step(1664525, seed) end
    for _ = 1, 623 do step(1566083941, -i) end
    mt[0] = 2147483648
    local index = 624
    local function next32()
        if index >= 624 then
            for n = 0, 623 do
                local y = bit.bor(bit.band(mt[n], 0x80000000), bit.band(mt[(n + 1) % 624], 0x7fffffff))
                local v = bit.bxor(mt[(n + 397) % 624], bit.rshift(y, 1))
                if y % 2 ~= 0 then v = bit.bxor(v, 0x9908b0df) end
                mt[n] = u32(v)
            end
            index = 0
        end
        local y = mt[index]
        index = index + 1
        y = bit.bxor(y, bit.rshift(y, 11))
        y = bit.bxor(y, bit.band(bit.lshift(y, 7), 0x9d2c5680))
        y = bit.bxor(y, bit.band(bit.lshift(y, 15), 0xefc60000))
        return u32(bit.bxor(y, bit.rshift(y, 18)))
    end
    return function(a, b)
        local high, low = floor(next32() / 32), floor(next32() / 64)
        return a + (b - a) * (high * 67108864 + low) / 9007199254740992
    end
end

local function path(d, fill, extra) return fmt('<path d="%s" fill="%s" %s/>', d, fill or INK, extra or "") end

local function stroke(d, w, color)
    return fmt('<path d="%s" fill="none" stroke="%s" stroke-width="%g" stroke-linecap="round" stroke-linejoin="round"/>',
               d, color or INK, w)
end

--- A cut: broad where the blade enters, a point where it leaves.
local function gouge(x1, y1, x2, y2, w, color, bend)
    local dx, dy = x2 - x1, y2 - y1
    local len = math.sqrt(dx * dx + dy * dy)
    if len == 0 then len = 1 end
    local nx, ny, b = -dy / len, dx / len, bend or 0
    local mx, my = (x1 + x2) / 2 + nx * b, (y1 + y2) / 2 + ny * b
    return path(fmt("M%.1f %.1fQ%.1f %.1f %.1f %.1fQ%.1f %.1f %.1f %.1fQ%.1f %.1f %.1f %.1fZ",
        x1 + nx * w / 2, y1 + ny * w / 2, mx + nx * w * .3, my + ny * w * .3, x2, y2,
        mx - nx * w * .3, my - ny * w * .3, x1 - nx * w / 2, y1 - ny * w / 2,
        x1 - dx / len * w * .6, y1 - dy / len * w * .6, x1 + nx * w / 2, y1 + ny * w / 2), color or PAPER)
end

local function flame(cx, base, h)
    local w, t = h * .46, base - h
    return path(fmt("M%.1f %.1fC%.1f %.1f %.1f %.1f %.1f %.1fC%.1f %.1f %.1f %.1f %.1f %.1f"
            .. "C%.1f %.1f %.1f %.1f %.1f %.1fC%.1f %.1f %.1f %.1f %.1f %.1fZ",
            cx + h * .04, t, cx + w * .12, t + h * .3, cx + w * .62, t + h * .44, cx + w * .5, t + h * .72,
            cx + w * .42, t + h * .92, cx + w * .2, base, cx, base,
            cx - w * .3, base, cx - w * .52, t + h * .9, cx - w * .5, t + h * .68,
            cx - w * .46, t + h * .42, cx + w * .02, t + h * .32, cx + h * .04, t), PAPER)
        .. path(fmt("M%.1f %.1fC%.1f %.1f %.1f %.1f %.1f %.1fC%.1f %.1f %.1f %.1f %.1f %.1fC%.1f %.1f %.1f %.1f %.1f %.1fZ",
            cx + h * .01, t + h * .36, cx + w * .02, t + h * .56, cx + w * .27, t + h * .66, cx + w * .22, t + h * .8,
            cx + w * .18, t + h * .93, cx - w * .22, t + h * .93, cx - w * .23, t + h * .78,
            cx - w * .22, t + h * .62, cx, t + h * .55, cx + h * .01, t + h * .36))
end

local VW, VH, cx, base, full, scale_x, fh = 552, 576, 290, 466, 250, 62, 112

return function(left, state)
    local f = min(1, max(0, left))
    local uniform = seeded(7)
    local wax = floor(full * f + .5)
    if wax - full * f == .5 and wax % 2 == 1 then wax = wax - 1 end -- halves to even, as Python
    wax = max(14, wax)
    local top = base - wax
    local fx, fy = cx + 2, top - 14 - fh * .46 -- rays centre on the flame
    local s = { fmt('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d">', VW, VH, VW, VH),
        path("M0 3Q150 -1 310 2T552 0Q549 260 552 574Q400 577 260 575T1 576Q-1 340 0 3Z") }
    local function add(part) s[#s + 1] = part end

    local function hidden(x, y)
        return x < 21 or x > VW - 21 or y < 21 or y > base - 4
            or (x > cx - 84 and x < cx + 84 and y > top - 22)          -- the candle
            or (not state and x < scale_x + 44 and y > base - full - 16)             -- the height scale
            or (x >= cx + 84 and x < cx + 190 and y > base - 34)       -- the dish handle
            or (x > cx - 136 and x < cx + 136 and y > base - 18)       -- the dish
    end
    for _, ring in ipairs(state == "out" and {} or { { 78, 124, 26, 10 }, { 140, 192, 40, 8 }, { 208, 254, 52, 5.5 }, { 270, 308, 62, 3.5 } }) do
        local r0, r1, n, wd = unpack(ring)
        for i = 0, n - 1 do
            local a = 2 * pi * (i + uniform(-.18, .18)) / n
            local a0 = r0 + uniform(-5, 8)
            local a1 = r1 + uniform(-16, 12)
            -- rays that would leave the field are cut short at its edge
            local sn, cs = sin(a), cos(a) * 1.04
            if math.abs(sn) > 1e-6 then a1 = min(a1, (sn > 0 and VW - 22 - fx or fx - 22) / math.abs(sn)) end
            if cs > 1e-6 then a1 = min(a1, (fy - 22) / cs) end
            if a1 - a0 >= 14 then
                local p, seen = {}, true
                for k, q in ipairs({ a0, (a0 + a1) / 2, a1 }) do
                    p[k] = { fx + q * sin(a), fy - q * cos(a) * 1.04 }
                    if hidden(p[k][1], p[k][2]) then seen = false end
                end
                if seen then add(gouge(p[1][1], p[1][2], p[3][1], p[3][2], min(wd, (a1 - a0) / 3))) end
            end
        end
    end
    for _, row in ipairs({ { base + 50, 8, 7 }, { base + 69, 7, 6 }, { base + 89, 6, 4.5 } }) do -- table
        local y, n, wd = unpack(row)
        for i = 0, n - 1 do
            local x = 36 + i * (480 / n) + uniform(-8, 8)
            local len = 480 / n * uniform(.55, .85)
            local y1 = y + uniform(-2, 2)
            add(gouge(x, y1, x + len, y + uniform(-3, 1), wd))
        end
    end
    -- height scale: starts where the candle started, a pointer marks the wax top
    if not state then
    add(stroke(fmt("M%d %dV%d", scale_x, base - full, base), 3, PAPER))
    for i = 0, 4 do
        add(stroke(fmt("M%d %.1fh%d", scale_x, base - i * full / 4, (i == 0 or i == 4) and 24 or 13), 3, PAPER))
    end
    add(path(fmt("M%d %dL%d %dL%d %dZ", scale_x - 30, top - 11, scale_x - 7, top, scale_x - 30, top + 11), PAPER))
    end
    -- dish and handle
    add(fmt('<g transform="translate(%d %d)">', cx - 300, base - 548))
    add(stroke("M398 556c34-30 70-20 66 4-3 18-28 24-52 16", 13, PAPER))
    add(fmt('<ellipse cx="300" cy="560" rx="122" ry="27" fill="%s" stroke="%s" stroke-width="5"/>', PAPER, INK))
    add(fmt('<ellipse cx="300" cy="553" rx="92" ry="14" fill="none" stroke="%s" stroke-width="4"/>', INK))
    for i = 0, 16 do
        local x, arc = 200 + i * 12.5, sin(i / 16 * pi)
        add(gouge(x, 574 + 6 * arc, x + 5, 585 + 4 * arc, 5, INK))
    end
    add("</g>")
    local edge = function(w) return fmt('stroke="%s" stroke-width="%d"', INK, w) end
    if f < .35 then -- spent wax pools as the candle burns down
        local k = (.35 - f) / .35
        add(path(fmt("M%.0f %dq8 %.0f 30 %.0fh%.0fq22 %.0f %.0f %.0fq-10 12 -38 10q-24 9 -52 3q-34 6 -%.0f -6Z",
            cx - 62 - 18 * k, base + 3, -12 * k - 3, -6 * k, 64 + 36 * k, -6 * k, 30 + 18 * k, 6 * k + 1, 52 + 18 * k),
            PAPER, edge(3)))
    end
    local L, R = cx - 62, cx + 62 -- wax body
    add(path(fmt("M%d %dC%d %d %d %d %d %dC%d %d %d %d %d %dL%d %dQ%d %d %d %dZ", L, top, L + 2, top - 9, cx - 30, top - 11,
        cx, top - 10, cx + 35, top - 11, R, top - 8, R, top + 2, R - 2, base, cx, base + 22, L + 2, base), PAPER, edge(5)))
    local lip = min(13, wax * .4)
    add(stroke(fmt("M%d %dC%d %.0f %d %.0f %d %d", L + 3, top + 2, cx - 38, top + 2 + lip, cx + 38, top + 2 + lip, R - 3, top + 2), 4))
    local function drip(x, dw, d, y0)
        local r = dw / 2
        add(path(fmt("M%.1f %.1fC%.1f %.1f %.1f %.1f %.1f %.1fV%.1fC%.1f %.1f %.1f %.1f %.1f %.1f"
            .. "V%.1fC%.1f %.1f %.1f %.1f %.1f %.1fZ",
            x - 3, y0, x + 1, y0 + 6, x, y0 + 10, x, y0 + 16, top + d - r,
            x, top + d + r * .35, x + dw, top + d + r * .35, x + dw, top + d - r,
            y0 + 14, x + dw, y0 + 8, x + dw + 2, y0 + 4, x + dw + 7, y0 + 3), PAPER, edge(4)))
    end
    -- drips are a share of the wax: one below 0.3, none below 0.18
    if f >= .18 then local d = min(84, .45 * wax); drip(L + 7, min(19, d / 2.2), d, top + 3) end
    if f >= .3 then local d = min(54, .28 * wax); drip(cx + 24, min(13, d / 2.4), d, top + 7) end
    for _, cut in ipairs({ { 18, 52, 11 }, { 44, 40, 7 }, { 80, 29, 4.5 }, { 116, 19, 2.8 } }) do -- shade
        local off, gx, wd = unpack(cut)
        if top + off < base - 24 then add(gouge(cx + gx, base - 2, cx + gx - 1, top + off, wd, INK, 2)) end
    end
    if wax > 90 then add(gouge(cx - 47, base - 2, cx - 48, max(base - 80, top + 96), 3.5, INK)) end
    if state == "out" then -- smoke
        add(stroke(fmt("M%d %dc-13-20 14-34 3-56s-19-31-2-56 8-20 3-32", cx + 4, top - 30), 5, PAPER))
    else
        add(flame(fx, top - 14, fh))
    end
    add(stroke(fmt("M%d %dc0-12-1-20 4-30", cx, top + 3), 7, INK))
    add(stroke(fmt("M%d %dc0-6 0-10 1-14", cx, top + 3), 5, PAPER))
    add("</svg>")
    return table.concat(s, "\n")
end
