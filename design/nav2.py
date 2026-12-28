"""Two more takes on the bottom tabs (nav.py is the first). Run: python3 -B design/nav2.py OUT_DIR
B: icon and word in a low bar, big covers. C: a compact pill, page keys on its line."""
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from nav import *
from marks import marked_cover

BOOKS = (('dune', .4), ('three', .75), ('guide', 0), ('secret', .12), ('crime', 0), ('anna', 1))   # how much is read

def words_of(read):
    return 'New' if read <= 0 else 'Finished' if read >= 1 else f'{round(100 * (1 - read))}% left'

def _arc(read, r, c=14):
    a = 2 * math.pi * min(max(read, .06), .94)            # a little read, or a little left, still shows
    return f'{c + r * math.sin(a):.2f} {c - r * math.cos(a):.2f}', int(a > math.pi)

TICK = 'M8.500 14.500l4 4 7.500-9'
def start(size=20, c=INK):
    """A new book: the same circle with a start mark in it, so it asks for a tap."""
    return svg(size, size, f'<circle cx="14" cy="14" r="11" fill="none" stroke="{c}" stroke-width="2"/>' + path('M10.800 8.200L20 14L10.800 19.800Z', c), '0 0 28 28')

def pie(read, size=20, c=INK):
    """Fills clockwise as the book is read. New has the start mark, finished is black with a tick."""
    if read <= 0:
        return start(size, c)
    s = f'<circle cx="14" cy="14" r="11" fill="{c if read >= 1 else "none"}" stroke="{c}" stroke-width="2"/>'
    if read >= 1:
        s += stroke(TICK, 2.6, PAPER)
    elif read > 0:
        end, big = _arc(read, 11)
        s += path(f'M14 14V3A11 11 0 {big} 1 {end}Z', c)
    return svg(size, size, s, '0 0 28 28')

def ring(read, size=20, c=INK):
    s = f'<circle cx="14" cy="14" r="10" fill="none" stroke="{c}" stroke-width="{5 if read >= 1 else 1.5}"/>'
    if read >= 1:
        s += stroke('M10 14.300l3 3 5-6', 2.2, c)
    elif read > 0:
        end, big = _arc(read, 10)
        s += f'<path d="M14 4A10 10 0 {big} 1 {end}" fill="none" stroke="{c}" stroke-width="5"/>'
    return svg(size, size, s, '0 0 28 28')

def taper(read, size=20, c=INK):
    """The lockscreen's candle: what is left of it is what is left of the book."""
    h = 15 * (1 - read)
    s = path('M5 24h18v2.500H5Z', c)
    if read < 1:
        s += path(f'M10 {24 - max(h, 1.5):.1f}h8V24h-8Z', c)
    if 0 < read < 1:
        y = 22 - max(h, 1.5)
        s += path(f'M14 {y - 7:.1f}c2.500 3 3 4 3 5a3 3 0 01-6 0c0-1 .5-2 3-5Z', c)
    return svg(size, size, s, '0 0 28 28')
HOUSE = 'M4 13L14 4l10 9v11H4Z'
register_icon('home', lambda c: stroke(HOUSE, 2.2, c) + stroke('M11 24v-7h6v7', 2.2, c))
register_icon('home_on', lambda c: path(HOUSE, c) + stroke(HOUSE, 2.2, c) + path('M11 25.200v-8h6v8Z', PAPER))
SPINES = 'M4 4h6v20H4Z', 'M10 8h6v16h-6Z', 'M17.500 8.500l5-1.500 4 16-5 1.300Z'
register_icon('library', lambda c: ''.join(stroke(d, 2.2, c) for d in SPINES))
register_icon('library_on', lambda c: path('M3 3h6.500v22H3Z', c) + path('M11 7h5.500v18H11Z', c) + path('M17.500 8l5.500-1.500 4.300 17-5.500 1.500Z', c))
register_icon('night', lambda c: f'<circle cx="14" cy="14" r="10" fill="none" stroke="{c}" stroke-width="2.2"/>' + path('M14 4a10 10 0 010 20Z', c))

DESCENT = ';padding-bottom:6px;margin-bottom:-6px'      # the tail of a y is not clipped

def shelf_cell(kind, read, href, w, mark=None):
    """Cover, then the title with its circle at the right end of the first line. No line of status."""
    title = COVERS[kind][0]
    if mark:
        under = getattr(mark, 'under', 0)
        name = f'<span style="display:block;flex:1;min-width:0;height:44px;font-family:{SERIF};font-size:17px;line-height:22px;{clamp(2)}">{title}</span>'
        sign = [f'<span style="padding-top:1px;flex:none">{mark.sign(read)}</span>'] if hasattr(mark, 'sign') else []
        name = row([name] + sign, 6, f'flex:none;margin-top:{3 if under > 9 else 6}px')
        return control(marked_cover(kind, read, w, mark) + name, f'display:flex;flex-direction:column;justify-content:flex-start;align-items:stretch;width:{w}px;height:{round(w * 1.5) + 50}px;color:{INK};', href, f'{title}, {words_of(read)}')
    under = row([f'<span style="flex:1;min-width:0;height:44px;font-family:{SERIF};font-size:17px;line-height:22px;{clamp(2)}">{title}</span>',
                 f'<span style="padding-top:1px;flex:none">{pie(read)}</span>'], 6, 'margin-top:6px')
    return control(cover(kind, w) + under, f'display:block;width:{w}px;height:{round(w * 1.5) + 50}px;color:{INK};', href, f'{title}, {words_of(read)}')

def big_grid(y, w=156, gap=22, mark=None):
    h = 2 * (round(w * 1.5) + 50) + gap
    return box(M, y, CW, h, grid([shelf_cell(k, r, 'Reader.dc.html' if k == 'dune' else None, w, mark) for k, r in BOOKS], 3, w, (CW - 3 * w) / 2, gap))

def quote(lines, w):
    return text('&#8220;' + PICKED + '&#8221;', 20, SERIF, italic=True, lh=30,
                style=f'{clamp(lines)};width:{w}px;text-indent:-0.45em;padding-left:0.45em;margin-left:-0.45em')

def level(label, value, top, y):
    head = row([text(label, 17, SANS, 600, lh=22), text(f'{value} of {top}', 17, SANS, lh=22)], 16, 'justify-content:space-between')
    line = row([key('', 56, lead='minus', aria=f'{label} down'), set1.slider(360, value, top, label),
                key('', 56, lead='add', aria=f'{label} up')], 16)
    return box(M, y, CW, 22, head) + box(M, y + 28, CW, 48, line)

def clock(last=''):
    items = [text('21:47', 30, SERIF, 500, lh=48), text('Friday 25 December', 17, lh=48, style='flex:1'),
             row([icon('battery', 26), text('76%', 17, lh=48)], 8, 'align-items:center')]
    return box(M, 14, CW, 48, row(items + ([last] if last else []), 16, 'align-items:center')) + rule(M, 76, CW)

# ---------------------------------------------------------------- B
def tabs_b(active):
    out = ''
    for name, ic, href in (('Home', 'home', 'NavHomeB'), ('Library', 'library', 'NavLibraryB')):
        on = name == active
        c = INK if on else SOFT
        out += control(icon(ic + ('_on' if on else ''), 26, c) + f'<span>{name}</span>',
                       f'display:flex;align-items:center;justify-content:center;gap:10px;width:{CW // 2}px;height:59px;color:{c};'
                       f'font-family:{SANS};font-size:17px;font-weight:{700 if on else 400}', href + '.dc.html',
                       attrs='aria-current="page"' if on else '')
    return rule(0, 740, W) + box(M, 741, CW, 59, out, 'display:flex', 'nav')

def hint_b():
    return box(W / 2 - 48, 0, 96, 28, control(icon('choose', 20), 'width:96px;height:28px;display:flex;justify-content:center;padding-top:4px;',
                                             'NavPanelB.dc.html', 'Open the panel'))

SYNOPSIS = {
    'three': 'A secret signal sent into space is answered, and decades later scientists begin to doubt their own results.',
    'guide': 'Earth is demolished for a bypass, and Arthur Dent sees the galaxy with a friend, a towel and a very useful book.',
    'secret': 'Чингис хааны удам угсаа, амьдрал тэмцэл, Их Монгол Улс байгуулагдсан түүхийг өгүүлсэн XIII зууны сурвалж бичиг.',
    'pride': 'Elizabeth Bennet meets the proud Mr Darcy at a country ball, and both have to think again about their first impressions.',
}
def next_two():
    """Two books in rows. Right of the thumbnail: name with its circle at the right end, author, synopsis.
    Always three lines under the name: a book with no author gives that line to the synopsis."""
    out, cw, h = '', 60, 90
    for i, (k, s) in enumerate(BOOKS[1:3]):
        title, author = COVERS[k][:2]
        head = row([f'<span style="flex:1;min-width:0;font-family:{SERIF};font-size:21px;line-height:26px;{ELLIPSIS}">{title}</span>',
                    f'<span style="flex:none">{pie(s)}</span>'], 12, 'align-items:center')
        words = [head] + ([text(author, 15, SERIF, italic=True, color=SOFT, lh=20, style=ELLIPSIS)] if author else [])
        words.append(f'<span style="font-family:{SANS};font-size:15px;line-height:20px;{clamp(2 if author else 3)}">{SYNOPSIS[k]}</span>')
        out += box(M, 535 + i * (h + 10), CW, h, control(cover(k, cw, titled=False) + column(words, 1, 'flex:1;min-width:0'),
                   f'display:flex;gap:16px;align-items:flex-start;width:{CW}px;height:{h}px;color:{INK};', None, f'{title}, {words_of(s)}'))
    return rule(M, 498, CW) + section('Next', M, 506) + out

def next_columns(mark=None):
    """The same two books side by side: larger covers, narrow words."""
    out, col, cw, h = '', 240, 108, 170
    tw = col - cw - 12
    for i, (k, s) in enumerate(BOOKS[1:3]):
        title, author = COVERS[k][:2]
        name = f'<span style="flex:1;min-width:0;font-family:{SERIF};font-size:17px;line-height:22px;{clamp(2)}">{title}</span>'
        sign = getattr(mark, 'sign', None) if mark else pie
        words = [row([name] + ([f'<span style="flex:none;padding-top:2px">{sign(s, 18)}</span>'] if sign else []), 5)]
        if author:
            words.append(text(author, 15, SERIF, italic=True, color=SOFT, lh=20, style=ELLIPSIS))
        words.append(f'<span style="font-family:{SANS};margin-top:6px;font-size:15px;line-height:20px;{clamp(5 if author else 6)}">{SYNOPSIS[k]}</span>')
        out += box(M + i * (CW - col), 546, col, h, control((marked_cover(k, s, cw, mark, False) if mark else cover(k, cw, titled=False)) + column(words, 0, f'width:{tw}px;flex:none'),
                   f'display:flex;gap:12px;align-items:flex-start;width:{col}px;height:{h}px;color:{INK};', None, f'{title}, {words_of(s)}'))
    return rule(M, 502, CW) + section('Next', M, 514) + out

def home_b_body(top=36, cw=208, two=False, mark=None):
    """top + the cover's height must stay under 348, where the next part begins."""
    t, ch, kw = SAMPLE, round(cw * 1.5), CW - cw - 24
    words = column([text(t['title'], 40, SERIF, 500, italic=True, lh=44, style=clamp(3) + DESCENT),
                    text(t['author'], 19, SERIF, lh=24, style=ELLIPSIS),
                    f'<div style="width:40px;height:1px;background:{INK};margin:8px 0 6px"></div>',
                    text(t['chapter'], 17, lh=24), row(([mark.sign(.4)] if hasattr(mark, 'sign') else [] if mark else [pie(.4)]) + [text(t['left_text'], 17, lh=24)], 8, 'align-items:center'), text(t['hours'][0].upper() + t['hours'][1:], 17, lh=24)], 6)
    side = column([words, key('Continue reading', kw, 56, 'Reader.dc.html', True, size=19)], 0, f'height:{ch}px;justify-content:space-between')
    b = box(M, top, CW, ch, row([marked_cover('dune', .4, cw, mark, False) if mark else cover('dune', cw, titled=False), f'<div style="width:{kw}px">{side}</div>'], 24))
    b += box(M, 364, CW, 126, control(column([text('Where you stopped', 17, SANS, 600, lh=22), quote(3, 460)], 6) + chevron(24),
             f'display:flex;align-items:center;justify-content:space-between;width:{CW}px;height:126px;color:{INK};', 'Reader.dc.html'))
    if two:
        return b + (next_two() if two is True else next_columns(mark)) + tabs_b('Home')
    b += rule(M, 502, CW) + section('Next', M, 514)
    cells = [control(cover(k, 102) + f'<span style="display:block;margin-top:7px">{pie(s)}</span>',
                     f'width:102px;height:180px;color:{INK};', None, f'{COVERS[k][0]}, {words_of(s)}') for k, s in BOOKS[1:5]]
    return b + box(M, 546, CW, 180, row(cells, 32)) + tabs_b('Home')

def home_b():
    return shell('KandleOS Home B', hint_b() + home_b_body())

def library_b_body(y=32, grid_y=100, w=156):
    pages = row([key('', 48, lead='back', aria='Previous page', disabled=True),
                 text('1 of 3', 19, SERIF, italic=True, lh=48, style='width:64px;text-align:center'),
                 key('', 48, lead='open', aria='Next page')], 8)
    head = row([key('Filter', 132, 48, 'FilterSheet.dc.html', lead='filter'),
                key('', 48, 48, 'LibrarySearch.dc.html', lead='search', aria='Search the library'),
                key('', 48, 48, 'AddBooks.dc.html', lead='add', aria='Add books'), '<div style="flex:1"></div>', pages], 12)
    return box(M, y, CW, 48, head) + big_grid(grid_y, w) + tabs_b('Library')

def library_b():
    return shell('KandleOS Library B', hint_b() + library_b_body())

def panel_b():
    b = box(0, 0, W, 394, style=f'background:{PAPER};border-bottom:3px solid {INK}')
    b += clock()                       # no Close key: a tap below the panel or a swipe up closes it
    b += level('Light', 14, 24, 92) + level('Warmth', 8, 24, 182)
    b += box(M, 292, CW, 68, segmented([('wifi', 'Harbour', None), ('night', 'Night', None), ('sleep', 'Sleep', 'Lock.dc.html'),
                                        ('settings', 'Settings', 'NavSettings.dc.html')], CW, 68))
    return shell('KandleOS Panel B', home_b_body() + b)

# ---------------------------------------------------------------- C
def tabs_c(active, left='', right=''):
    cells = [('Home', None, f'font-family:{SERIF};font-size:20px'), ('Library', None, f'font-family:{SERIF};font-size:20px')]
    pill = choice_bar(cells, ('Home', 'Library').index(active), 264, 52, 'Places')
    side = '<div style="width:56px;flex:none">%s</div>'
    return box(M, 728, CW, 52, row([side % left, pill, side % right], 0, 'justify-content:space-between;align-items:center'), tag='nav')

def home_c_body():
    t = SAMPLE
    b = box(M, 30, CW, 76, column([text(t['title'], 40, SERIF, 500, italic=True, lh=44, style=ELLIPSIS + DESCENT),
                                   text(t['author'], 19, SERIF, lh=28)]))
    words = column([text(t['chapter'], 17, SANS, 600, lh=22), quote(6, 304)], 6)
    side = column([words, text(f"{t['left_text']}, {t['hours']}", 17, lh=22)], 0, 'height:252px;justify-content:space-between;text-align:left')
    b += box(M, 124, CW, 252, control(cover('dune', 168, titled=False) + f'<div style="width:312px">{side}</div>',
             f'display:flex;gap:24px;width:{CW}px;height:252px;color:{INK};', 'Reader.dc.html', 'Where you stopped'))
    b += box(M, 396, CW, 56, key('Continue reading', CW, 56, 'Reader.dc.html', True, size=19))
    b += section('Next', M, 484) + box(M, 514, CW, 180, column([leader_row(n, v, a, h=60, size=22) for n, a, v in NEXT]))
    return b + tabs_c('Home')

def home_c():
    return shell('KandleOS Home C', handle() + home_c_body())

def library_c():
    head = row([key('Filter', 132, 48, 'FilterSheet.dc.html', lead='filter'),
                text('1 of 3', 19, SERIF, italic=True, lh=48, style='flex:1;text-align:center'),
                key('Add books', 132, 48, 'AddBooks.dc.html', lead='add'),
                key('', 48, 48, 'LibrarySearch.dc.html', lead='search', aria='Search the library')], 12)
    return shell('KandleOS Library C', handle() + box(M, 28, CW, 48, head) + big_grid(94)
                 + tabs_c('Library', key('', 56, 52, lead='back', aria='Previous page', disabled=True), key('', 56, 52, lead='open', aria='Next page')))

def panel_c():
    b = box(0, 0, W, 520, style=f'background:{PAPER};border-bottom:3px solid {INK}') + clock()
    b += level('Light', 14, 24, 92) + level('Warmth', 8, 24, 182) + rule(M, 276, CW)
    b += box(M, 292, CW, 56, row([key('Wi-Fi: On', 244, 56, lead='wifi', size=19), key('Sleep', 244, 56, 'Lock.dc.html', lead='sleep', size=19)], 16))
    b += box(M, 356, CW, 52, leader_row('Network', 'Harbour')) + rule(M, 416, CW)
    b += box(M, 432, CW, 56, row([key('Settings', 244, 56, 'NavSettings.dc.html', lead='settings', size=19),
                                  key('Close', 244, 56, 'NavHomeC.dc.html', True, size=19)], 16))
    return shell('KandleOS Panel C', home_c_body() + b)

SCREENS = {'NavHomeB': home_b, 'NavLibraryB': library_b, 'NavPanelB': panel_b, 'NavHomeC': home_c, 'NavLibraryC': library_c, 'NavPanelC': panel_c}

if __name__ == '__main__':
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    for name, fn in SCREENS.items():
        with open(os.path.join(out, name + '.dc.html'), 'w') as f:
            f.write(fn())
