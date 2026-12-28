"""A book as KandleOS shows it: every book of a size gets the same room, fills its width in its own proportions, and
stands on the reading line at the room's foot. Only a book taller than its room is narrower. Nothing is cut off."""
from kandle import *
from kandle import _t

TALLEST = 1.6                       # the room's height for a width of 1: an ebook's usual cover is 1600 x 2560
UNDER = 13                          # below the book: the gap and the reading line
SHELF = (('dune', .4), ('three', .75), ('guide', 0), ('secret', .12), ('kubernetes', 0), ('hamming', 1))   # how much is read

def words_of(read):
    return 'New' if read <= 0 else 'Finished' if read >= 1 else f'{round(100 * (1 - read))}% left'

def edge_depth(w):
    return min(10, max(7, w * .075))

def room(w):
    """Width of the cover, height of the room for it, and all of the height with the pages and the line."""
    d = edge_depth(w); cw = round(w - d); ch = round(cw * TALLEST)
    return cw, ch, ch + d / 2 + UNDER

def pages(w, h, d):
    """The edge of the pages, at the right side and at the foot."""
    dy = d / 2
    s = f'<path d="M{w} 0L{w + d:.1f} {dy:.1f}V{h + dy:.1f}H{d:.1f}L0 {h}H{w}Z" fill="{PAPER}"/>'
    s += ''.join(f'<path d="M{w + d * t:.1f} {dy * t:.1f}V{h + dy * t:.1f}H{d * t:.1f}" fill="none" stroke="{INK}" stroke-width=".7"/>' for t in (.33, .66))
    s += (f'<path d="M{w} 0L{w + d:.1f} {dy:.1f}V{h + dy:.1f}H{d:.1f}L0 {h}M{w} {h}L{w + d:.1f} {h + dy:.1f}" fill="none" '
          f'stroke="{INK}" stroke-width="1.5" stroke-linejoin="round"/>')
    return s + f'<path d="M{w + .6:.1f} 1V{h + .6:.1f}H1" fill="none" stroke="{PAPER}" stroke-width="1.2"/>'    # keeps ink off a dark cover

def reading_line(read, w, y):
    """Thin, and thick as far as you have read. A new book has a dot at the start, a finished one at the end."""
    if read <= 0:
        return f'<circle cx="3.500" cy="{y:.1f}" r="3.500" fill="{INK}"/><path d="M10 {y:.1f}H{w}" stroke="{INK}"/>'
    if read >= 1:
        return f'<path d="M0 {y:.1f}H{w - 10}" stroke="{INK}" stroke-width="5"/><circle cx="{w - 3.5}" cy="{y:.1f}" r="3.500" fill="{INK}"/>'
    return f'<path d="M0 {y:.1f}H{w}" stroke="{INK}"/><path d="M0 {y:.1f}H{w * read:.1f}" stroke="{INK}" stroke-width="5"/>'

def book(kind, read, w, titled=True, frame=False):
    """The cover in its own shape. frame also shows the room."""
    cw, ch, whole = room(w); d = edge_depth(w); art_h = SHAPES.get(kind, (225,))[0]
    k = min(cw / 150, ch / art_h)
    bw, bh = 150 * k, art_h * k
    y0 = ch - bh
    thin = 1.5 / k if k < 1.5 else 1
    drawing = SHAPES[kind][1] if kind in SHAPES else COVERS[kind][2]
    s = (f'<svg x="0" y="{y0:.1f}" width="{bw:.1f}" height="{bh:.1f}" viewBox="0 0 150 {art_h}">{drawing(titled)}'
         f'<rect x="{thin / 2:.2f}" y="{thin / 2:.2f}" width="{150 - thin:.2f}" height="{art_h - thin:.2f}" fill="none" stroke="{INK}" stroke-width="{thin:.2f}"/></svg>')
    s += f'<g transform="translate(0 {y0:.1f})">{pages(bw, bh, d)}</g>' + reading_line(read, w, ch + d / 2 + 8)
    if frame:
        s = f'<rect x=".5" y=".5" width="{cw - 1}" height="{ch - 1}" fill="none" stroke="{SOFT}" stroke-dasharray="3 4"/>' + s
    return (f'<svg width="{w}" height="{whole:g}" viewBox="0 0 {w} {whole:g}" aria-hidden="true" '
            f'style="display:block;flex:none;overflow:visible">{s}</svg>')

def cell_h(w):
    return round(room(w)[2]) + 3 + 44

def cell(kind, read, w=144):
    """In the Library: the book, its name in two lines, and no words about how much is left."""
    title = COVERS[kind][0]
    name = f'<span style="display:block;margin-top:3px;height:44px;font-family:{SERIF};font-size:17px;line-height:22px;{clamp(2)}">{title}</span>'
    return control(book(kind, read, w) + name, f'display:block;width:{w}px;height:{cell_h(w)}px;color:{INK};',
                   'Reader' if kind == 'dune' else None, f'{title}, {words_of(read)}')

# ---------------------------------------------------------------- the rule, with covers of other shapes
def _frankenstein(titled):          # an ebook's cover, 1:1.6
    s = f'<rect width="150" height="240" fill="{INK}"/><circle cx="104" cy="104" r="23" fill="{PAPER}"/>'
    s += path('M0 240V196L30 176L44 184L58 150V118H53V110H59V104H65V110H71V104H77V110H83V104H89V110H95V118H90V150L104 188L126 178L150 200V240Z', PAPER)
    s += path('M69 128h10v16h-10Z') + path('M66 168h16v72h-16Z')
    for x, y, k in ((8, 210, 26), (34, 200, 22), (96, 206, 24), (118, 200, 26), (14, 226, 30), (100, 226, 34)):
        s += gouge(x, y, x + k, y + 6, 3.4, INK, 2)
    s += path('M30 78L18 112H27L20 140L42 102H32L40 78Z', PAPER)
    return s + _t(75, 36, 'Frankenstein', 20, PAPER, 700) + _t(75, 58, 'Mary Shelley', 16, PAPER, 400, True)

def _euclid(titled):                # A4, a PDF
    s = f'<rect width="150" height="212" fill="{PAPER}"/>'
    s += f'<circle cx="75" cy="118" r="44" fill="none" stroke="{INK}" stroke-width="3"/>' + path('M75 74L113.100 140H36.900Z')
    s += f'<circle cx="75" cy="118" r="21" fill="{PAPER}"/>' + path('M60 103h30v30h-30Z')
    return s + _t(75, 34, 'Elements', 20, weight=700) + _t(75, 196, 'Euclid', 16, weight=400, italic=True)

def _rabbit(titled):                # a square picture book
    s = f'<rect width="150" height="150" fill="{PAPER}"/>'
    s += path('M58 92C44 70 46 48 56 46C66 48 68 70 68 88ZM92 92C106 70 104 48 94 46C84 48 82 70 82 88Z')
    s += path('M75 82C98 82 108 100 108 118C108 136 100 150 100 150H50C50 150 42 136 42 118C42 100 52 82 75 82Z')
    s += gouge(57, 82, 56, 56, 5) + gouge(93, 82, 94, 56, 5)
    s += ''.join(f'<circle cx="{x}" cy="112" r="4.500" fill="{PAPER}"/><circle cx="{x}" cy="112" r="2" fill="{INK}"/>' for x in (62, 88))
    s += path('M70 122h10l-5 6Z', PAPER)
    for y in (126, 132):
        s += gouge(66, y, 46, y - 3 + (y - 126), 2) + gouge(84, y, 104, y - 3 + (y - 126), 2)
    return s + _t(75, 32, 'Peter Rabbit', 19, weight=700)

def _fuji(titled):                  # wider than high: an album
    s = f'<rect width="150" height="105" fill="{PAPER}"/><circle cx="116" cy="36" r="11" fill="{INK}"/>'
    s += path('M8 88C40 80 52 52 62 44H82C92 52 106 80 142 88Z') + path('M62 44H82L88 51L81 58L76 51L71 60L65 52L58 56L56 50Z', PAPER)
    s += path('M0 86Q12 79 25 86T50 86T75 86T100 86T125 86T152 85V105H0Z')
    for x in range(-6, 150, 26):
        s += gouge(x, 97, x + 20, 93, 3, PAPER, -4)
    return s + _t(46, 26, 'Mount Fuji', 16, weight=700)

def _forest(titled):                # a guide for the pocket, 1:2
    s = f'<rect width="150" height="300" fill="{PAPER}"/><rect x="0" y="0" width="150" height="86" fill="{INK}"/>'
    s += path('M75 104L96 160H86L106 206H92L116 262H82V286H68V262H34L58 206H44L64 160H54Z')
    for y, k in ((150, 9), (196, 14), (246, 20)):
        s += gouge(75 - k, y, 75 + k, y - 5, 4)
    return s + _t(75, 42, 'Forest', 25, PAPER, 700) + _t(75, 68, 'A pocket guide', 17, PAPER, 400, True)

SHAPES = {'fuji': (105, _fuji), 'rabbit': (150, _rabbit), 'euclid': (212, _euclid), 'frankenstein': (240, _frankenstein), 'forest': (300, _forest)}

def cover_shapes():
    b = box(M, 20, CW, 44, text('One room, every shape', 30, SERIF, 500, italic=True, lh=44))
    b += box(M, 66, CW, 72, text('Each book gets the same room (dashed). The cover fills its width, keeps its own shape and stands on the reading line. '
                                 'Only one taller than the room is made narrower. Nothing is cut off.', 17, SANS, lh=24))
    for i, (kind, note, read) in enumerate((('fuji', 'Album, wide', 0), ('rabbit', 'Square', 1), ('euclid', 'PDF page, A4', 0),
                                            ('dune', 'Print, 2:3', .4), ('frankenstein', 'Ebook, 1:1.6', .75), ('forest', 'Very tall', 0))):
        b += box(M + (i % 3) * 180, 160 + (i // 3) * 296, 144, 270, column([book(kind, read, 144, True, True), text(note, 17, SANS, 600, lh=26)], 4))
    return shell('Cover shapes', b)
