"""The 1.0 art: icons and candles. Plain paths only, because the Kindle draws them with NanoSVG (no clip paths,
masks or text). python3 -B design/v1/art.py OUT writes the comparison sheets as HTML."""
import math, sys
from pathlib import Path

W = 1.9     # every line in every icon, on a 28 grid with 4 of air


def line(d, w=W):
    return f'<path d="{d}" fill="none" stroke="#000" stroke-width="{w}" stroke-linecap="round" stroke-linejoin="round"/>'


def solid(d, c="#000"): return f'<path d="{d}" fill="{c}"/>'
def ring(x, y, r, w=W): return f'<circle cx="{x}" cy="{y}" r="{r}" fill="none" stroke="#000" stroke-width="{w}"/>'
def dot(x, y, r): return f'<circle cx="{x}" cy="{y}" r="{r}" fill="#000"/>'


HOUSE = "M5 12.2L14 4.8l9 7.4V23H5Z"
BOOK = "M14 8C11.500 6 8.200 5.500 4 5.500v15c4.200 0 7.500.500 10 2.500 2.500-2 5.800-2.500 10-2.500v-15C19.800 5.500 16.500 6 14 8Z"
MARK = "M8 4.500h12v19l-6-4.600-6 4.600Z"
ARCS = "M4 11.500a14.200 14.200 0 0120 0M8.200 16a8.300 8.300 0 0111.600 0"
FLAME = "M14.500 3.800c.300 4.300 6.300 7 6.300 13.200a6.800 6.800 0 01-13.600 0c0-2.900 1.200-4.700 2.500-6.300.400 1.700 1.200 2.600 2.400 3-.700-3.700.100-7.400 2.400-9.900Z"
CELL = "M4.500 8.500h17a2 2 0 012 2v7a2 2 0 01-2 2h-17a2 2 0 01-2-2v-7a2 2 0 012-2ZM26 12.500v3"

ICONS = {
    "home": line(HOUSE), "home_on": solid(HOUSE) + line(HOUSE),
    "library": line(BOOK) + line("M14 8v15"),
    "library_on": solid(BOOK) + line(BOOK) + '<path d="M14 9.200v12.600" stroke="#fff" stroke-width="1.600" fill="none"/>',
    "search": ring(12.5, 12.5, 7.5) + line("M18.200 18.200L23.500 23.500"),
    "filter": line("M5 8.500h18M8.500 14h11M12 19.500h4"),
    "add": line("M14 5.500v17M5.500 14h17"), "minus": line("M5.500 14h17"),
    "close": line("M7.500 7.500l13 13M20.500 7.500l-13 13"), "check": line("M5.500 14.800l5.500 5.700L22.500 8"),
    "back": line("M17 5.500L8.500 14l8.500 8.500"), "open": line("M11 5.500l8.500 8.500-8.500 8.500"),
    "choose": line("M5.500 10.500l8.500 8.500 8.500-8.500"),
    "settings": line("M14 3.500l9.100 5.250v10.500L14 24.500l-9.100-5.250V8.750Z") + ring(14, 14, 3.7),
    "sleep": line("M23 16.700A9.700 9.700 0 1111.300 5a7.700 7.700 0 0011.700 11.700Z"),
    "night": ring(14, 14, 9.5) + solid("M14 4.500a9.500 9.500 0 010 19Z"),
    "wifi": line(ARCS) + dot(14, 21, 1.9),
    "wifi_off": line(ARCS) + dot(14, 21, 1.9) + line("M5.500 24L22.500 4.500"),
    "wifi_none": line(ARCS) + line("M11.700 19l4.600 4.600M16.300 19l-4.600 4.600"),
    "battery": line(CELL),
    "charging": line(CELL) + solid("M14.200 9.800l-5 5h3.300l-1 3.900 5.300-5.300h-3.400Z"),
    "explain": line(FLAME),
    "translate": line("M4 7h11M9.500 4.500V7M13 7c-.800 4.500-4 8-8.500 9.800M6.500 10.200c1.500 2.800 3.700 5 6.700 6.400")
                 + line("M14 24l4.800-11.500L23.600 24M15.700 20h6.200"),
    "ask": line("M7 5.500h14a3 3 0 013 3v8a3 3 0 01-3 3h-7.500L8.500 24v-4.500H7a3 3 0 01-3-3v-8a3 3 0 013-3Z"),
    "highlight": line("M9.600 15.200L17.800 4.600l4.700 3.600-8.200 10.600-5.500 1.400ZM5 24h18"),
    "note": line("M7 4.500h14v19H7ZM11 10.500h6M11 15h6"),
    "mark": line(MARK), "marked": solid(MARK) + line(MARK),
    "marks": line("M5.500 8.500h10.500v15l-5.250-4-5.250 4Z") + line("M11 4.500h11.500v15"),
    "contents": line("M10.500 7.500H23.500M10.500 14H23.500M10.500 20.500H23.500") + dot(5.5, 7.5, 1.3) + dot(5.5, 14, 1.3) + dot(5.5, 20.5, 1.3),
    "type": line("M3.500 22L9.500 6l6 16M5.700 16.500h7.600") + ring(20.5, 18, 3.9) + line("M24.400 14v8"),
    "globe": ring(14, 14, 9.7) + line("M4.300 14h19.400M14 4.300c-5.200 5.400-5.200 14 0 19.400M14 4.300c5.200 5.400 5.200 14 0 19.400"),
    "leave": line("M12 5H5.500v18H12M11.500 14h12M18.500 9l5 5-5 5"),
    "shift": line("M14 5L5 14.500h4.700V22h8.600v-7.500H23Z"),
    "delete": line("M10 6.500h14v15H10L4 14ZM14.500 11.500l5 5M19.500 11.500l-5 5"),
}

# ---- the candle, on 552 x 576. left: the share of the book still to read.
BASE, FULL, X = 512, 300, 276


def flame(x, y, h, c):
    """A flame whose foot is at x, y."""
    w = h * .23
    return solid(f"M{x} {y-h:.1f}C{x+w*.35:.1f} {y-h*.72:.1f} {x+w*1.25:.1f} {y-h*.5:.1f} {x+w:.1f} {y-h*.22:.1f}"
                 f"C{x+w*.8:.1f} {y-h*.03:.1f} {x+w*.35:.1f} {y} {x} {y}"
                 f"C{x-w*.35:.1f} {y} {x-w*.8:.1f} {y-h*.03:.1f} {x-w:.1f} {y-h*.22:.1f}"
                 f"C{x-w*1.2:.1f} {y-h*.48:.1f} {x-w*.3:.1f} {y-h*.66:.1f} {x} {y-h:.1f}Z", c)


def bar(x, y, w, h, c): return f'<rect x="{x:.1f}" y="{y:.1f}" width="{w:.1f}" height="{h:.1f}" fill="{c}"/>'
def wax(left): return max(12, FULL * min(1, max(0, left)))


def candle_line(left):
    top, hw = BASE - wax(left), 24
    return (f'<path d="M{X-hw} {BASE}V{top:.1f}H{X+hw}V{BASE}" fill="none" stroke="#000" stroke-width="4" stroke-linejoin="round"/>'
            + bar(X-1.75, top-20, 3.5, 20, "#000") + flame(X, top-14, 74, "#000")
            + bar(X-130, BASE-2, 260, 4, "#000"))


def candle_disc(left):
    """The light is a black disc that goes down with the wax and sets behind the table. Where the candle stands
    in the light it is white, below it black."""
    top, hw, r = BASE - wax(left), 23, 128
    cy = top - 34
    if cy + r > BASE:       # setting
        half = math.sqrt(r*r - (BASE-cy)**2)
        big = 1 if BASE > cy else 0
        s = solid(f"M{X-half:.1f} {BASE}A{r} {r} 0 {big} 1 {X+half:.1f} {BASE}Z")
        s += bar(X-hw, top, 2*hw, BASE-top, "#fff")
    else:
        s = f'<circle cx="{X}" cy="{cy:.1f}" r="{r}" fill="#000"/>'
        edge = cy + math.sqrt(r*r - hw*hw)
        s += solid(f"M{X-hw} {top:.1f}H{X+hw}V{edge:.1f}A{r} {r} 0 0 1 {X-hw} {edge:.1f}Z", "#fff")
        s += solid(f"M{X-hw} {edge:.1f}A{r} {r} 0 0 0 {X+hw} {edge:.1f}V{BASE}H{X-hw}Z")
    return s + bar(X-1.75, top-18, 3.5, 18, "#fff") + flame(X, top-12, 70, "#fff") + bar(X-190, BASE-2, 380, 4, "#000")


def candle_night(left):
    top, hw = BASE - wax(left), 23
    return (bar(0, 0, 552, 576, "#000") + bar(X-hw, top, 2*hw, BASE-top, "#fff")
            + bar(X-1.75, top-18, 3.5, 18, "#fff") + flame(X, top-12, 70, "#fff")
            + f'<circle cx="{X}" cy="{top-40:.1f}" r="104" fill="none" stroke="#fff" stroke-width="2.5"/>'
            + bar(0, BASE, 552, 64, "#000")
            + bar(X-hw, top, 2*hw, min(70, BASE-top), "#fff") + bar(X-190, BASE-1.5, 380, 3, "#fff"))


CANDLES = {"A": candle_line, "B": candle_disc, "C": candle_night}


def svg(body, w, h, size=None):
    return f'<svg xmlns="http://www.w3.org/2000/svg" width="{size or w}" height="{(size or w)*h/w:g}" viewBox="0 0 {w} {h}">{body}</svg>'
