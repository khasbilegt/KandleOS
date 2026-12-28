"""Every picture in KandleOS 1.0, drawn from one candle (art.candle_disc): the lockscreen, the start-up pictures, the
empty library, the lock style previews, the quote mark, the cover in Amazon's library and the sample books' covers.
Plain paths only: the Kindle draws them with NanoSVG. PICTURES: name -> (width, height, body)."""
import math
from art import BASE, FULL, X, bar, candle_disc, flame, solid

INK, PAPER = "#000", "#fff"


def at(x, y, k, body): return f'<g transform="translate({x:g} {y:g}) scale({k:g})">{body}</g>'
def disc(x, y, r, c=INK): return f'<circle cx="{x:g}" cy="{y:g}" r="{r:g}" fill="{c}"/>'


def line(d, w, c=INK):
    return f'<path d="{d}" fill="none" stroke="{c}" stroke-width="{w}" stroke-linecap="round" stroke-linejoin="round"/>'


# ---- the candle's other two states, both without light
def unlit():
    top = BASE - FULL
    return bar(X-23, top, 46, FULL, INK) + bar(X-1.75, top-18, 3.5, 18, INK) + bar(X-190, BASE-2, 380, 4, INK)


def out():
    top = BASE - FULL
    smoke = f"M{X} {top-28}C{X-26} {top-62} {X+24} {top-92} {X} {top-126}S{X-10} {top-150} {X+1} {top-164}"
    return unlit() + line(smoke, 3.5)


# ---- small pictures
def empty():
    """No books yet: a candle on one closed book. 264 x 184."""
    base, x = 178, 132
    book = solid("M60 150H204V174H60a12 12 0 010-24Z") + solid("M62 154.500H204V169.500H62a7.500 7.500 0 010-15Z", PAPER)
    book += bar(66, 158.6, 138, 1.4, INK) + bar(66, 163.6, 138, 1.4, INK)
    top, r, hw = 92, 56, 10
    cy = top - 15
    edge = cy + math.sqrt(r*r - hw*hw)
    s = disc(x, cy, r) + solid(f"M{x-hw} {top}H{x+hw}V{edge:.1f}A{r} {r} 0 0 1 {x-hw} {edge:.1f}Z", PAPER)
    s += solid(f"M{x-hw} {edge:.1f}A{r} {r} 0 0 0 {x+hw} {edge:.1f}V150H{x-hw}Z")
    s += bar(x-.9, top-8, 1.8, 8, PAPER) + flame(x, top-5, 31, PAPER)
    return s + book + bar(12, base-2, 240, 2, INK)


def welcome():
    """Setup: the candle over an open book. 504 x 392."""
    x, top, r, hw, foot = 252, 150, 112, 20, 300
    cy = top - 26
    edge = cy + math.sqrt(r*r - hw*hw)
    s = disc(x, cy, r) + solid(f"M{x-hw} {top}H{x+hw}V{edge:.1f}A{r} {r} 0 0 1 {x-hw} {edge:.1f}Z", PAPER)
    s += solid(f"M{x-hw} {edge:.1f}A{r} {r} 0 0 0 {x+hw} {edge:.1f}V{foot}H{x-hw}Z")
    s += bar(x-1.75, top-16, 3.5, 16, PAPER) + flame(x, top-10, 62, PAPER)
    leaf = lambda k: (f"M{x} 316C{x+k*50} 288 {x+k*120} 284 {x+k*190} 296V356C{x+k*120} 344 {x+k*50} 348 {x} 376Z")
    s += solid(leaf(1)) + solid(leaf(-1))
    for i in range(3):
        for k in (1, -1):
            s += line(f"M{x+k*26} {322+i*15}C{x+k*70} {304+i*15} {x+k*120} {301+i*15} {x+k*166} {307+i*15}", 2.2, PAPER)
    return s + line(f"M{x} 318V374", 2.2, PAPER)


def quote_mark():
    """Two flames where the quotation marks would be. 132 x 140."""
    return "".join(f'<g transform="rotate(14 {x} 70)">{flame(x, 118, 92, INK)}</g>' for x in (42, 92))


def lines(cx, y, rows):
    s = ""
    for w, h, gap in rows:
        s += bar(cx - w/2, y, w, h, INK)
        y += h + gap
    return s


UNDER = ((66, 8, 6), (48, 5, 6), (30, 5, 0))


def preview(kind):
    """The lock style tiles, 138 x 184."""
    if kind == "candle": return at(8, 4, .222, candle_disc(.7)) + lines(69, 143, UNDER)
    if kind == "cover": return (at(27, 9, .56, dune()) + f'<path d="M27 9h84v126h-84Z" fill="none" stroke="{INK}" stroke-width="1"/>'
                                + lines(69, 143, UNDER))
    if kind == "quote": return (at(49, 8, .3, quote_mark()) + lines(69, 60, ((96, 5, 9), (106, 5, 9), (92, 5, 9), (100, 5, 9), (58, 5, 0)))
                                + lines(69, 143, UNDER))
    if kind == "photo": return (bar(9, 9, 120, 126, INK) + disc(88, 44, 15, PAPER)
                                + solid("M9 104L46 66l25 25 19-15 39 31V135H9Z", PAPER) + solid("M9 118Q60 106 129 116V135H9Z")
                                + lines(69, 143, UNDER))
    return lines(69, 62, ((90, 11, 8), (62, 5, 12), (24, 1.5, 11), (36, 6, 0)))


# ---- sample books. Our own drawings, 150 x 225, without the title.
def dune():
    return (bar(0, 0, 150, 225, PAPER) + disc(104, 50, 25) + disc(56, 30, 6.5)
            + solid("M0 146C36 116 62 120 88 138S132 156 150 142V225H0Z")
            + line("M-4 184C40 150 78 160 104 178S138 192 154 184", 2.2, PAPER) + line("M89.500 141C76 148 72 156 80 165.500", 2.2, PAPER))


def three_body():
    s = bar(0, 0, 150, 225, PAPER)
    s += line("M75 26A57 57 0 0175 140A57 57 0 0175 26Z", 1.4) + line("M75 53A30 30 0 0175 113A30 30 0 0175 53Z", 1.4)
    return s + disc(83, 27, 19) + disc(31, 119, 12) + disc(103, 94, 7) + disc(75, 83, 2.4)


def guide():
    s = bar(0, 0, 150, 225, INK)
    for x, y, r in ((12, 14, 1.3), (138, 20, 1.6), (136, 84, 1.2), (15, 88, 1.5), (30, 188, 1.6), (54, 184, 1), (118, 180, 1.3),
                    (100, 84, 1), (46, 82, 1), (140, 150, 1.5), (12, 166, 1), (136, 206, 1.6), (16, 212, 1.2)):
        s += disc(x, y, r, PAPER)
    ring = lambda w, c, d: f'<g transform="rotate(-20 75 132)">{line(d, w, c)}</g>'
    s += ring(1.8, PAPER, "M17 132A58 12 0 01133 132") + disc(75, 132, 34, PAPER)
    return s + ring(6, INK, "M17 132A58 12 0 00133 132") + ring(1.8, PAPER, "M17 132A58 12 0 00133 132")


def kubernetes():
    """A ship's wheel over the sea."""
    x, y = 75, 124
    s = bar(0, 0, 150, 225, PAPER)
    for i in range(8):
        a = math.pi * i / 4
        u, v = math.sin(a), -math.cos(a)
        s += line(f"M{x+12*u:.1f} {y+12*v:.1f}L{x+44*u:.1f} {y+44*v:.1f}", 3)
        s += line(f"M{x+44*u:.1f} {y+44*v:.1f}L{x+55*u:.1f} {y+55*v:.1f}", 6)
    s += line(f"M{x} {y-36}A36 36 0 01{x} {y+36}A36 36 0 01{x} {y-36}Z", 7) + disc(x, y, 12) + disc(x, y, 4, PAPER)
    for k in (0, 9):
        s += line(f"M-4 {190+k}" + "".join("q9.900 -7 19.800 0t19.800 0" for _ in range(4)), 2.2)
    return s


def hamming():
    """Seven words of the Hamming (7,4) code, one in a row: a full dot is 1, an open one 0."""
    s = bar(0, 0, 150, 225, INK)
    for row, (a, b, c, d) in enumerate(((1, 0, 1, 1), (0, 1, 1, 0), (1, 1, 0, 0), (0, 0, 1, 1), (1, 1, 1, 1), (0, 1, 0, 1), (1, 0, 0, 0))):
        for column, bit in enumerate((a ^ b ^ d, a ^ c ^ d, a, b ^ c ^ d, b, c, d)):
            x, y = 27 + 16 * column, 89 + 16 * row
            s += disc(x, y, 5.4, PAPER) + ("" if bit else disc(x, y, 4, INK))
    return s


# ---- KandleOS among the books in Amazon's library. 600 x 900; the name is set in type by whoever draws it.
def library_cover(): return bar(0, 0, 600, 900, PAPER) + at(-60, -14, 1.304, candle_disc(.86))


PICTURES = {
    "candle_lit": (552, 576, lambda: candle_disc(1)), "candle_unlit": (552, 576, unlit), "candle_out": (552, 576, out),
    "empty": (264, 184, empty), "welcome": (504, 392, welcome), "quote_mark": (132, 140, quote_mark), "library_cover": (600, 900, library_cover),
    **{"lock_" + k: (138, 184, lambda k=k: preview(k)) for k in ("candle", "cover", "quote", "photo", "plain")},
    "dune": (150, 225, dune), "three_body": (150, 225, three_body), "guide": (150, 225, guide),
    "kubernetes": (150, 225, kubernetes), "hamming": (150, 225, hamming),
}
