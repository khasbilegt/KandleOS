"""Reading progress drawn on the cover itself. Each mark(read, w, h) is svg in the cover's own units (1 = 1 design unit).
It may reach a little past the cover's edge. Pure black and white, always with a white edge so it holds on dark covers."""
from lib.kandle import *

def peel(w, h, c):
    """A corner that lifts and shows the page under it. For a book not yet begun."""
    x, y = w - c, h - c
    P = lambda a, b: f'{x + c * a:.1f} {y + c * b:.1f}'                      # 0..1 inside the corner square
    page = f'<path d="M{P(-.04, 1.03)}L{P(1.03, -.04)}V{h + 1:.1f}Z" fill="{PAPER}"/><path d="M{P(0, .98)}H{w - .6:.1f}V{P(0, 0).split()[1]}" fill="none" stroke="{INK}" stroke-width="1.2"/>'
    shadow = f'<path d="M{P(0, 1)}C{P(.42, .86)} {P(.86, .42)} {P(1, 0)}C{P(.66, .30)} {P(.30, .66)} {P(0, 1)}Z" fill="{INK}"/>'
    flap = (f'<path d="M{P(0, 1)}C{P(.12, .74)} {P(.14, .46)} {P(.10, .26)}Q{P(.08, .08)} {P(.26, .10)}C{P(.46, .14)} {P(.74, .12)} {P(1, 0)}'
            f'C{P(.66, .30)} {P(.30, .66)} {P(0, 1)}Z" fill="{PAPER}" stroke="{INK}" stroke-width="1.5" stroke-linejoin="round"/>')
    return page + shadow + flap

def ribbon(read, w, h):
    """A ribbon marker: it hangs further down the further you are, and past the bottom when finished."""
    if read <= 0:
        return peel(w, h, w * .27)
    rw = max(9, w * .085); x = w - rw - w * .055
    y = h + 9 if read >= 1 else h * (.10 + .84 * read)
    d = f'M{x:.1f} -5H{x + rw:.1f}V{y:.1f}L{x + rw / 2:.1f} {y - rw * .62:.1f}L{x:.1f} {y:.1f}Z'
    return (f'<path d="{d}" fill="{PAPER}" stroke="{PAPER}" stroke-width="3" stroke-linejoin="round"/><path d="{d}" fill="{INK}"/>'
            f'<path d="M{x + 2.2:.1f} -5V{y - 3:.1f}M{x + rw - 2.2:.1f} -5V{y - 3:.1f}" stroke="{PAPER}" stroke-width=".8"/>')

def moon(read, w, h):
    """The moon waxes as you read. A new book is a dark moon with a star, a finished one is full."""
    R = max(12, w * .115); cx, cy = w - R - w * .06, h - R - w * .06; r = R - 1.8
    s = f'<circle cx="{cx:.1f}" cy="{cy:.1f}" r="{R + 3:.1f}" fill="{PAPER}"/><circle cx="{cx:.1f}" cy="{cy:.1f}" r="{R:.1f}" fill="{INK}"/>'
    if read <= 0:
        a, b = r * .82, r * .17
        return s + (f'<path d="M{cx:.1f} {cy - a:.1f}L{cx + b:.1f} {cy - b:.1f}L{cx + a:.1f} {cy:.1f}L{cx + b:.1f} {cy + b:.1f}L{cx:.1f} {cy + a:.1f}'
                    f'L{cx - b:.1f} {cy + b:.1f}L{cx - a:.1f} {cy:.1f}L{cx - b:.1f} {cy - b:.1f}Z" fill="{PAPER}"/>')
    if read >= 1:
        seas = ''.join(f'<circle cx="{cx + r * x:.1f}" cy="{cy + r * y:.1f}" r="{r * q:.1f}" fill="{INK}"/>' for x, y, q in ((-.35, -.3, .2), (.3, .05, .13), (-.1, .45, .16)))
        return s + f'<circle cx="{cx:.1f}" cy="{cy:.1f}" r="{r:.1f}" fill="{PAPER}"/>' + seas
    rx = abs(1 - 2 * read) * r
    return s + (f'<path d="M{cx:.1f} {cy - r:.1f}A{r:.1f} {r:.1f} 0 0 1 {cx:.1f} {cy + r:.1f}A{rx:.2f} {r:.1f} 0 0 {int(read > .5)} {cx:.1f} {cy - r:.1f}Z" fill="{PAPER}"/>')

def band(read, w, h):
    """A paper band round the book, as new books are sold: Begin, a line that fills, Finished."""
    bh, y = 26, h * .70
    s = f'<rect x="-3" y="{y:.1f}" width="{w + 6}" height="{bh}" fill="{PAPER}"/><path d="M-3 {y:.1f}H{w + 3}V{y + bh:.1f}H-3Z" fill="none" stroke="{INK}" stroke-width="1.3"/>'
    s += f'<path d="M-3 {y + 3:.1f}H{w + 3}M-3 {y + bh - 3:.1f}H{w + 3}" stroke="{INK}" stroke-width=".7"/>'
    my = y + bh / 2
    if 0 < read < 1:
        a, b = 9, w - 9; x = a + (b - a) * read
        return s + (f'<path d="M{a} {my:.1f}H{b}" stroke="{INK}" stroke-width="1"/><path d="M{a} {my:.1f}H{x:.1f}" stroke="{INK}" stroke-width="4"/>'
                    f'<path d="M{x:.1f} {my - 6:.1f}l6 6l-6 6l-6 -6Z" fill="{INK}" stroke="{PAPER}" stroke-width="1.5"/>')
    word = 'Begin' if read <= 0 else 'Finished'
    s += (f'<text x="{w / 2 - (5 if read <= 0 else 0):.1f}" y="{my + 5:.1f}" text-anchor="middle" font-family="Piazzolla, serif" font-style="italic" font-weight="500" '
          f'font-size="16" fill="{INK}">{word}</text>')
    return s + (f'<path d="M{w / 2 + 19:.1f} {my - 4:.1f}l6 4.500l-6 4.500Z" fill="{INK}"/>' if read <= 0 else '')

def edge_depth(w):
    return min(10, max(7, w * .075))

def edge(read, w, h):
    """The book lies closed and its page edge shows. The pages you have read are inked, from the top."""
    d = edge_depth(w); top, bot = d * .5, h + d * .5
    s = f'<path d="M{w} 0L{w + d:.1f} {top:.1f}V{bot:.1f}L{w} {h}Z" fill="{PAPER}"/>'
    s += f'<path d="M0 {h}L{d:.1f} {bot:.1f}H{w + d:.1f}L{w} {h}Z" fill="{PAPER}"/>'
    s += ''.join(f'<path d="M{w + d * t:.1f} {top * t:.1f}V{h + top * t:.1f}H{d * t:.1f}" fill="none" stroke="{INK}" stroke-width=".7"/>' for t in (.33, .66))
    if read > 0:
        e = h * min(read, 1)
        s += f'<path d="M{w} 0L{w + d:.1f} {top:.1f}V{e + top:.1f}L{w} {e:.1f}Z" fill="{INK}"/>'
    s += f'<path d="M{w} 0L{w + d:.1f} {top:.1f}V{bot:.1f}H{d:.1f}L0 {h}" fill="none" stroke="{INK}" stroke-width="1.6" stroke-linejoin="round"/>'
    s += f'<path d="M{w + .6:.1f} 1V{h + .6:.1f}H1" fill="none" stroke="{PAPER}" stroke-width="1.2"/>'       # keeps ink off a dark cover
    return s + (peel(w, h, w * .27) if read <= 0 else '')

def marked_cover(kind, read, w, mark, titled=True):
    """w is all the width there is: a book with a page edge gets a cover that much narrower."""
    d = edge_depth(w) if mark is edge or hasattr(mark, 'under') else 0
    cw = round(w - d); h = round(cw * 1.5)
    over = f'<svg width="{cw}" height="{h}" viewBox="0 0 {cw} {h}" aria-hidden="true" style="position:absolute;left:0;top:0;overflow:visible">{mark(read, cw, h)}</svg>'
    return f'<span style="position:relative;display:block;flex:none;width:{w}px;height:{h + d / 2 + getattr(mark, 'under', 0):g}px">{cover(kind, cw, titled)}{over}</span>'

def ideas():
    b = box(M, 20, CW, 44, text('Progress on the cover', 30, SERIF, 500, italic=True, lh=44))
    states = (('kubernetes', 0), ('walden', .25), ('secret', .75), ('anna', 1))
    for i, (name, mark, note) in enumerate((('1. Ribbon', ribbon, 'Hangs lower as you read. A new book lifts a corner.'), ('2. Moon', moon, 'New, crescent, almost full, full.'),
                                            ('3. Paper band', band, 'Like the band round a new book in a shop.'), ('4. Page edge', edge, 'The pages you have read are inked.'))):
        y = 72 + i * 180
        b += rule(M, y, CW) + box(M, y + 6, CW, 24, row([text(name, 17, SANS, 600, lh=24), text(note, 15, SANS, color=SOFT, lh=24)], 12))
        for j, (k, r) in enumerate(states):
            b += box(M + j * 138, y + 38, 90, 132, marked_cover(k, r, 90 if mark is edge else 84, mark))
    return shell('KandleOS Progress on the cover', b)
