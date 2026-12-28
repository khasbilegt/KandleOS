"""Covers in their own shape: every book gets the same room, fills its width and keeps its proportions; it stands on
the reading line. Only a book taller than its room is narrower. Nothing is cut off.
Canvas page "Cover shapes". Run: python3 -B design/covers.py OUT_DIR"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from tabs import *
from lib.kandle import _t
from marks import edge_depth
import lines, nav2

TALLEST = 1.6                       # the room's height for a width of 1: an ebook's usual cover is 1600 x 2560
HEIGHT = {}                         # kind: height of its art for a width of 150; 225 (2:3) when not named

def shaped(key_, title, author, h, art):
    register_cover(key_, title, author, art); HEIGHT[key_] = h

# ---------------------------------------------------------------- covers of other shapes
def art_frank(titled):              # 1:1.6
    s = f'<rect width="150" height="240" fill="{INK}"/><circle cx="104" cy="104" r="23" fill="{PAPER}"/>'
    s += path('M0 240V196L30 176L44 184L58 150V118H53V110H59V104H65V110H71V104H77V110H83V104H89V110H95V118H90V150L104 188L126 178L150 200V240Z', PAPER)
    s += path('M69 128h10v16h-10Z') + path('M66 168h16v72h-16Z')
    for x, y, k in ((8, 210, 26), (34, 200, 22), (96, 206, 24), (118, 200, 26), (14, 226, 30), (100, 226, 34)):
        s += gouge(x, y, x + k, y + 6, 3.4, INK, 2)
    s += path('M30 78L18 112H27L20 140L42 102H32L40 78Z', PAPER)
    if titled:
        s += _t(75, 36, 'Frankenstein', 20, PAPER, 700) + _t(75, 58, 'Mary Shelley', 16, PAPER, 400, True)
    return s

def art_euclid(titled):             # A4, a PDF
    s = f'<rect width="150" height="212" fill="{PAPER}"/>'
    s += f'<circle cx="75" cy="118" r="44" fill="none" stroke="{INK}" stroke-width="3"/>' + path('M75 74L113.100 140H36.900Z')
    s += f'<circle cx="75" cy="118" r="21" fill="{PAPER}"/>' + path('M60 103h30v30h-30Z')
    if titled:
        s += _t(75, 34, 'Elements', 20, weight=700) + _t(75, 196, 'Euclid', 16, weight=400, italic=True)
    return s

def art_rabbit(titled):             # a square picture book
    s = f'<rect width="150" height="150" fill="{PAPER}"/>'
    s += path('M58 92C44 70 46 48 56 46C66 48 68 70 68 88ZM92 92C106 70 104 48 94 46C84 48 82 70 82 88Z')
    s += path('M75 82C98 82 108 100 108 118C108 136 100 150 100 150H50C50 150 42 136 42 118C42 100 52 82 75 82Z')
    s += gouge(57, 82, 56, 56, 5) + gouge(93, 82, 94, 56, 5)
    s += ''.join(f'<circle cx="{x}" cy="112" r="4.500" fill="{PAPER}"/><circle cx="{x}" cy="112" r="2" fill="{INK}"/>' for x in (62, 88))
    s += path('M70 122h10l-5 6Z', PAPER)
    for y in (126, 132):
        s += gouge(66, y, 46, y - 3 + (y - 126), 2) + gouge(84, y, 104, y - 3 + (y - 126), 2)
    if titled:
        s += _t(75, 32, 'Peter Rabbit', 19, weight=700)
    return s

def art_fuji(titled):               # wider than high: an album
    s = f'<rect width="150" height="105" fill="{PAPER}"/><circle cx="116" cy="{36 if titled else 28}" r="11" fill="{INK}"/>'
    s += path('M8 88C40 80 52 52 62 44H82C92 52 106 80 142 88Z') + path('M62 44H82L88 51L81 58L76 51L71 60L65 52L58 56L56 50Z', PAPER)
    s += path('M0 86Q12 79 25 86T50 86T75 86T100 86T125 86T152 85V105H0Z')
    for x in range(-6, 150, 26):
        s += gouge(x, 97, x + 20, 93, 3, PAPER, -4)
    if titled:
        s += _t(46, 26, 'Mount Fuji', 16, weight=700)
    return s

def art_tall(titled):               # a guide for the pocket, 1:2
    s = f'<rect width="150" height="300" fill="{PAPER}"/><rect x="0" y="0" width="150" height="86" fill="{INK}"/>'
    s += path('M75 104L96 160H86L106 206H92L116 262H82V286H68V262H34L58 206H44L64 160H54Z')
    for y, k in ((150, 9), (196, 14), (246, 20)):
        s += gouge(75 - k, y, 75 + k, y - 5, 4)
    if titled:
        s += _t(75, 42, 'Forest', 25, PAPER, 700) + _t(75, 68, 'A pocket guide', 17, PAPER, 400, True)
    return s

def plain(title, author, h=225):    # the cover KandleOS makes for a book that has none
    words = title.split('|')
    def art(titled):
        s = (f'<rect width="150" height="{h}" fill="{PAPER}"/><rect x="7" y="7" width="136" height="{h - 14}" fill="none" stroke="{INK}" stroke-width="4"/>'
             f'<rect x="13" y="13" width="124" height="{h - 26}" fill="none" stroke="{INK}" stroke-width="1"/><path d="M55 124H95" stroke="{INK}"/>')
        return s + ''.join(_t(75, 40 + 23 * i, t, 20, weight=700) for i, t in enumerate(words)) + _t(75, 180, author, 16, weight=400, italic=True)
    return art

shaped('frank', 'Frankenstein', 'Mary Shelley', 240, art_frank)
shaped('euclid', 'Elements', 'Euclid', 212, art_euclid)
shaped('rabbit', 'Peter Rabbit', 'Beatrix Potter', 150, art_rabbit)
shaped('fuji', 'Views of Mount Fuji', 'Hokusai', 105, art_fuji)
shaped('tall', 'Forest, a pocket guide', '', 300, art_tall)
shaped('emma', 'Emma', 'Jane Austen', 225, plain('Emma', 'Jane Austen'))
shaped('time', 'The Time Machine', 'H. G. Wells', 225, plain('The Time|Machine', 'H. G. Wells'))
shaped('tamir', 'Тунгалаг Тамир', 'Ч. Лодойдамба', 225, plain('Тунгалаг|Тамир', 'Ч. Лодойдамба'))
shaped('dracula', 'Dracula', 'Bram Stoker', 225, plain('Dracula', 'Bram Stoker'))

# ---------------------------------------------------------------- a book in its room
UNDER = lines.line.under

def room(w):
    """Width of the cover, height of the room for it, and all of the height with the pages and the line."""
    d = edge_depth(w); cw = round(w - d); ch = round(cw * TALLEST)
    return cw, ch, ch + d / 2 + UNDER

def book(kind, read, w, titled=True, frame=False, top=False):
    """The cover in its own shape. frame: also shows the room. top: hangs from the top of the room instead."""
    cw, ch, whole = room(w); d = edge_depth(w); art_h = HEIGHT.get(kind, 225)
    k = min(cw / 150, ch / art_h)
    bw, bh = 150 * k, art_h * k
    y0 = 0 if top else ch - bh
    thin = 1.5 / k if k < 1.5 else 1
    s = (f'<svg x="0" y="{y0:.1f}" width="{bw:.1f}" height="{bh:.1f}" viewBox="0 0 150 {art_h}">{COVERS[kind][2](titled)}'
         f'<rect x="{thin / 2:.2f}" y="{thin / 2:.2f}" width="{150 - thin:.2f}" height="{art_h - thin:.2f}" fill="none" stroke="{INK}" stroke-width="{thin:.2f}"/></svg>')
    s += f'<g transform="translate(0 {y0:.1f})">{lines.block(bw, bh, d / 2) if bw > 90 else _pages(bw, bh, d)}</g>'
    s += line_under(read, w, (y0 + bh if top else ch) + d / 2 + 8)
    if frame:
        s = f'<rect x=".5" y=".5" width="{cw - 1}" height="{ch - 1}" fill="none" stroke="{SOFT}" stroke-dasharray="3 4"/>' + s
    return (f'<svg width="{w}" height="{whole:g}" viewBox="0 0 {w} {whole:g}" aria-hidden="true" '
            f'style="display:block;flex:none;overflow:visible">{s}</svg>')

def _pages(w, h, d):
    """lines.block with the depth of the room, not of the narrower book."""
    keep, lines.edge_depth = lines.edge_depth, lambda _w: d
    try:
        return lines.block(w, h, d / 2)
    finally:
        lines.edge_depth = keep

def line_under(read, w, y):
    """lines.line without its book: always as wide as the room, so the lines of a row are level and equal."""
    if read <= 0:
        return f'<circle cx="3.500" cy="{y:.1f}" r="3.500" fill="{INK}"/><path d="M10 {y:.1f}H{w}" stroke="{INK}"/>'
    if read >= 1:
        return f'<path d="M0 {y:.1f}H{w - 10}" stroke="{INK}" stroke-width="5"/><circle cx="{w - 3.5}" cy="{y:.1f}" r="3.500" fill="{INK}"/>'
    return f'<path d="M0 {y:.1f}H{w}" stroke="{INK}"/><path d="M0 {y:.1f}H{w * read:.1f}" stroke="{INK}" stroke-width="5"/>'

def cell_h(w, name_lines): return round(room(w)[2]) + 3 + 22 * name_lines

def cell(kind, read, w, name_lines=2):
    title = COVERS[kind][0]
    name = (f'<span style="display:block;margin-top:3px;height:{22 * name_lines}px;font-family:{SERIF};font-size:17px;line-height:22px;'
            f'{clamp(name_lines) if name_lines > 1 else ELLIPSIS}">{title}</span>')
    return control(book(kind, read, w) + name, f'display:block;width:{w}px;height:{cell_h(w, name_lines)}px;color:{INK};',
                   'Reader.dc.html' if kind == 'dune' else None, f'{title}, {words_of(read)}')

# ---------------------------------------------------------------- screens
SHELF = (('dune', .4), ('three', .75), ('fuji', 0), ('rabbit', 1), ('secret', .12), ('euclid', 0), ('guide', 0), ('frank', 0), ('tamir', .3),
         ('anna', 1), ('walden', 0), ('time', .55), ('crime', 0), ('tall', 0), ('emma', 1), ('dracula', 0))

def library(cols, rows, w, name_lines, y, gap, pages):
    cells = [cell(k, r, w, name_lines) for k, r in SHELF[:cols * rows]]
    h = rows * cell_h(w, name_lines) + (rows - 1) * gap
    assert y + h <= 680, (cols, y + h)
    return shell('KandleOS Library, own shapes', status() + search_row() + box(M, y, CW, h, grid(cells, cols, w, (CW - cols * w) / (cols - 1), gap))
                 + box(M, 680, CW, 48, pager(1, pages)) + tabs_b('Library'))

HERO = {'dune': ('Dune', 'Frank Herbert'), 'frank': ('Frankenstein', 'Mary Shelley'), 'rabbit': ('Peter Rabbit', 'Beatrix Potter'),
        'fuji': ('Views of Mount Fuji', 'Hokusai')}

def home(kind, following=(('three', .75), ('guide', 0))):
    """The body of Home with the current book and the next two in their own shapes."""
    title, author = HERO[kind]
    keep = nav2.marked_cover, nav2.BOOKS, dict(SAMPLE), dict(nav2.SYNOPSIS)
    nav2.marked_cover = lambda k, r, w, _mark, titled=True: hero(kind, r) if w == 196 else book(k, r, w, titled)
    nav2.BOOKS = (('dune', .4),) + tuple(following)
    SAMPLE.update(title=title, author=author)
    nav2.SYNOPSIS.update(fuji='Forty-six prints of one mountain, from the sea, the fields and the streets of Edo.',
                         rabbit='Peter goes into Mr. McGregor&#8217;s garden, though his mother told him not to.')
    try:
        # The room is taller than the 2:3 cover was: the book starts 4 higher, "Where you stopped" 6 lower.
        body = nav2.home_b_body(46, 196, 'columns', CHOICE)
        assert body.count('top:364px') == 1
        return shell('KandleOS Home, own shapes', body.replace('top:364px', 'top:370px') + status())
    finally:
        nav2.marked_cover, nav2.BOOKS = keep[:2]
        SAMPLE.clear(); SAMPLE.update(keep[2]); nav2.SYNOPSIS.clear(); nav2.SYNOPSIS.update(keep[3])

def hero(kind, read): return book(kind, read, 196, False)

SHAPES = (('fuji', 'Album, wide'), ('rabbit', 'Square'), ('euclid', 'PDF page, A4'), ('dune', 'Print, 2:3'), ('frank', 'Ebook, 1:1.6'), ('tall', 'Very tall'))

def rule_board():
    b = box(M, 20, CW, 44, text('One room, every shape', 30, SERIF, 500, italic=True, lh=44))
    b += box(M, 66, CW, 72, text('Each book gets the same room (dashed). The cover fills its width, keeps its own shape and stands on the reading line. '
                                 'Only one taller than the room is made narrower. Nothing is cut off.', 17, SANS, lh=24))
    w, step = 144, 180
    for i, (k, note) in enumerate(SHAPES):
        x, y = M + (i % 3) * step, 160 + (i // 3) * 296
        b += box(x, y, w, 270, column([book(k, (0, 1, 0, .4, .75, 0)[i], w, True, True), text(note, 17, SANS, 600, lh=26)], 4))
    return shell('KandleOS Cover shapes', b)

def before_after():
    """The same three books: cut to one shape as now, and in their own."""
    def cut(kind, w):
        cw = edge_depth(w); cw = round(w - cw); h = round(cw * 1.5); art_h = HEIGHT.get(kind, 225)
        k = max(cw / 150, h / art_h)
        art = (f'<svg width="{cw}" height="{h}" viewBox="0 0 {cw} {h}" style="position:absolute;left:0;top:0;overflow:hidden">'
               f'<g transform="translate({(cw - 150 * k) / 2:.1f} {(h - art_h * k) / 2:.1f}) scale({k:.3f})">{COVERS[kind][2](True)}</g>'
               f'<rect x=".75" y=".75" width="{cw - 1.5}" height="{h - 1.5}" fill="none" stroke="{INK}" stroke-width="1.5"/></svg>')
        over = f'<svg width="{cw}" height="{h}" style="position:absolute;left:0;top:0;overflow:visible">{lines.line(.4, cw, h)}</svg>'
        return f'<span style="position:relative;display:block;width:{w}px;height:{h + 18}px">{art}{over}</span>'
    b = box(M, 24, CW, 32, text('Now: cut to one shape', 21, SERIF, 500, italic=True, lh=32))
    b += box(M, 80, CW, 230, row([cut(k, 144) for k in ('fuji', 'rabbit', 'frank')], 36))
    b += rule(M, 352, CW) + box(M, 376, CW, 32, text('New: each in its own shape', 21, SERIF, 500, italic=True, lh=32))
    b += box(M, 428, CW, 240, row([book(k, .4, 144) for k in ('fuji', 'rabbit', 'frank')], 36))
    return shell('KandleOS Covers, now and new', b)

SCREENS = [('CoverRule', 'The rule', rule_board), ('CoverBefore', 'Now and new', before_after),
           ('CoverLarge', 'Library, large: 6 books', lambda: library(3, 2, 144, 2, 106, 12, 3)),
           ('CoverMedium', 'Library, medium: 8 books', lambda: library(4, 2, 111, 2, 116, 36, 2)),
           ('CoverSmall', 'Library, small: 15 books', lambda: library(5, 3, 86, 1, 110, 16, 2)),
           ('CoverHome', 'Home, print', lambda: home('dune')), ('CoverHomeTall', 'Home, ebook', lambda: home('frank', (('fuji', 0), ('rabbit', .3)))),
           ('CoverHomeSquare', 'Home, square', lambda: home('rabbit', (('secret', .75), ('fuji', 0))))]

if __name__ == '__main__':
    for name, _title, fn in SCREENS:
        h = fn().replace('NavHomeB.dc', 'CoverHome.dc').replace('NavLibraryB.dc', 'CoverLarge.dc').replace('NavSettings.dc', 'AiMain.dc')
        with open(os.path.join(sys.argv[1], name + '.dc.html'), 'w') as f:
            f.write(h)
