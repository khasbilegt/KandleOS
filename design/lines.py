"""Books with a little depth, and how much is read shown sideways: at the foot of the book or on a line under it.
Each mark(read, w, h) is svg in the cover's units, as in marks.py; .under is the height it needs below the book."""
from marks import *
from marks import edge_depth, marked_cover

def block(w, h, dy=None, read=0):
    """The pages at the right side and at the foot. read inks the foot from the left."""
    d = edge_depth(w); dy = dy or d * .5
    s = f'<path d="M{w} 0L{w + d:.1f} {dy:.1f}V{h + dy:.1f}H{d:.1f}L0 {h}H{w}Z" fill="{PAPER}"/>'
    s += ''.join(f'<path d="M{w + d * t:.1f} {dy * t:.1f}V{h + dy * t:.1f}H{d * t:.1f}" fill="none" stroke="{INK}" stroke-width=".7"/>' for t in (.33, .66))
    if read > 0:
        e = w * min(read, 1)
        s += f'<path d="M0 {h}H{e:.1f}L{e + d:.1f} {h + dy:.1f}H{d:.1f}Z" fill="{INK}"/>'
    s += f'<path d="M{w} 0L{w + d:.1f} {dy:.1f}V{h + dy:.1f}H{d:.1f}L0 {h}M{w} {h}L{w + d:.1f} {h + dy:.1f}" fill="none" stroke="{INK}" stroke-width="1.5" stroke-linejoin="round"/>'
    return s + f'<path d="M{w + .6:.1f} 1V{h + .6:.1f}H1" fill="none" stroke="{PAPER}" stroke-width="1.2"/>'

def _below(w, h):
    d = edge_depth(w)
    return w + d, h + d * .5 + 8                          # full width of the book, middle of the line

def _start(y):
    return f'<path d="M1 {y - 5.5:.1f}L10.500 {y:.1f}L1 {y + 5.5:.1f}Z" fill="{INK}"/>'

def foot(read, w, h):
    """The foot of the pages is inked from left to right."""
    return block(w, h, 9, read)
foot.under = 5

def line(read, w, h):
    """The book stands on a line that thickens as you read. A new book has a dot at the start, a finished one at the end."""
    W_, y = _below(w, h)
    s = block(w, h)
    if read <= 0:
        return s + f'<circle cx="3.500" cy="{y:.1f}" r="3.500" fill="{INK}"/><path d="M10 {y:.1f}H{W_:.1f}" stroke="{INK}" stroke-width="1"/>'
    if read >= 1:
        return s + f'<path d="M0 {y:.1f}H{W_ - 10:.1f}" stroke="{INK}" stroke-width="5"/><circle cx="{W_ - 3.5:.1f}" cy="{y:.1f}" r="3.500" fill="{INK}"/>'
    x = W_ * read
    return s + f'<path d="M0 {y:.1f}H{W_:.1f}" stroke="{INK}" stroke-width="1"/><path d="M0 {y:.1f}H{x:.1f}" stroke="{INK}" stroke-width="5"/>'
line.under = 13

def steps(read, w, h):
    """Ten small pages; each one read is black."""
    W_, y = _below(w, h)
    gap = 3; one = (W_ - 9 * gap) / 10; done = 0 if read <= 0 else max(1, round(read * 10))
    s = block(w, h)
    for i in range(10):
        x = i * (one + gap)
        if read <= 0 and i == 0:
            s += f'<path d="M0 {y - 4.6:.1f}L{one + .5:.1f} {y:.1f}L0 {y + 4.6:.1f}Z" fill="{INK}"/>'
        elif i < done:
            s += f'<rect x="{x:.1f}" y="{y - 4:.1f}" width="{one:.1f}" height="8" fill="{INK}"/>'
        else:
            s += f'<rect x="{x + .6:.1f}" y="{y - 3.4:.1f}" width="{one - 1.2:.1f}" height="6.800" fill="{PAPER}" stroke="{INK}" stroke-width="1.200"/>'
    return s
steps.under = 13

def moon_at(cx, cy, R, read):
    """The moon alone: new with a star, waxing, full. Shared by the line below and the icon."""
    r = R * .86
    s = f'<circle cx="{cx:.1f}" cy="{cy:.1f}" r="{R:.1f}" fill="{INK}"/>'
    if read <= 0:
        a, b = r * .84, r * .2
        return s + (f'<path d="M{cx:.2f} {cy - a:.2f}L{cx + b:.2f} {cy - b:.2f}L{cx + a:.2f} {cy:.2f}L{cx + b:.2f} {cy + b:.2f}L{cx:.2f} {cy + a:.2f}'
                    f'L{cx - b:.2f} {cy + b:.2f}L{cx - a:.2f} {cy:.2f}L{cx - b:.2f} {cy - b:.2f}Z" fill="{PAPER}"/>')
    if read >= 1:
        seas = ''.join(f'<circle cx="{cx + r * x:.2f}" cy="{cy + r * y:.2f}" r="{r * q:.2f}" fill="{INK}"/>' for x, y, q in ((-.35, -.3, .2), (.3, .05, .13), (-.1, .45, .16)))
        return s + f'<circle cx="{cx:.1f}" cy="{cy:.1f}" r="{r:.2f}" fill="{PAPER}"/>' + seas
    return s + (f'<path d="M{cx:.2f} {cy - r:.2f}A{r:.2f} {r:.2f} 0 0 1 {cx:.2f} {cy + r:.2f}A{abs(1 - 2 * read) * r:.2f} {r:.2f} 0 0 {int(read > .5)} {cx:.2f} {cy - r:.2f}Z" fill="{PAPER}"/>')

def path_moon(read, w, h):
    """The moon crosses the sky under the book, and grows on its way."""
    W_, y = _below(w, h); R = 7; x = R + (W_ - 2 * R) * min(max(read, 0), 1)
    s = block(w, h)
    if x - R > 3:
        s += f'<path d="M0 {y:.1f}H{x - R - 3:.1f}" stroke="{INK}" stroke-width="2.500"/>'
    if x + R + 3 < W_:
        s += f'<path d="M{x + R + 3:.1f} {y:.1f}H{W_:.1f}" stroke="{INK}" stroke-width="1" stroke-dasharray="1 4" stroke-linecap="round"/>'
    return s + moon_at(x, y, R, read)
path_moon.under = 14

def moon_icon(read, size=20):
    return svg(size, size, moon_at(14, 14, 12.5, read), '0 0 28 28')

def with_sign(sign):
    """A book with depth and nothing on it; the sign goes beside the name."""
    def mark(read, w, h):
        return block(w, h)
    mark.under, mark.sign = 0, sign
    return mark

LINES = (('A. Foot of the pages', foot, 'The pages you have read are inked, left to right.'), ('B. Line', line, 'The book stands on a line that fills.'),
         ('C. Ten pages', steps, 'One small page for every tenth.'), ('D. Moon on its way', path_moon, 'It crosses under the book and grows.'))

def lines_board():
    b = box(M, 20, CW, 44, text('Progress, sideways', 30, SERIF, 500, italic=True, lh=44))
    for i, (name, mark, note) in enumerate(LINES):
        y = 70 + i * 182
        b += rule(M, y, CW) + box(M, y + 5, CW, 24, row([text(name, 17, SANS, 600, lh=24), text(note, 15, SANS, color=SOFT, lh=24)], 12))
        for j, (k, r) in enumerate((('kubernetes', 0), ('walden', .25), ('secret', .75), ('anna', 1))):
            b += box(M + j * 138, y + 34, 90, 144, marked_cover(k, r, 90, mark))
    return shell('KandleOS Progress, sideways', b)
