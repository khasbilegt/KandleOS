"""Home, the Library with its search and filter, and the panel under the status bar."""
from books import *

# ---------------------------------------------------------------- status bar and tabs
def status(href='Panel', aria='Time and status. Opens the panel', line=True):
    """One target, one size of type. The panel keeps it in the same place."""
    side = 'flex:1;display:flex;align-items:center;'
    down = lambda name, size, by: f'<span style="display:flex;position:relative;top:{by}px">{icon(name, size)}</span>'   # onto the middle of the figures
    signs = row([down('wifi', 22, .4), row([text('76%', 17, SANS, lh=24), down('battery_76', 24, .8)], 6, 'align-items:center')], 12, 'align-items:center')
    inner = (f'<span style="display:flex;align-items:center;box-sizing:border-box;width:{W}px;height:35px;padding:0 {M}px">'
             f'<span style="{side}">{text("Friday 25 December", 17, SANS, lh=24)}</span>{text("21:47", 17, SANS, 700, lh=24)}'
             f'<span style="{side}justify-content:flex-end">{signs}</span></span>')
    return box(0, 0, W, 35, control(inner, f'display:block;width:{W}px;height:35px;', href, aria)) + (rule(0, 35, W) if line else '')

def tabs(active):
    out = ''
    for name, ic in (('Home', 'home'), ('Library', 'library')):
        on = name == active
        c = INK if on else SOFT
        out += control(icon(ic + ('_on' if on else ''), 26, c) + f'<span>{name}</span>',
                       f'display:flex;align-items:center;justify-content:center;gap:10px;width:{CW // 2}px;height:59px;color:{c};'
                       f'font-family:{SANS};font-size:17px;font-weight:{700 if on else 400}', name, attrs='aria-current="page"' if on else '')
    return rule(0, 740, W) + box(M, 741, CW, 59, out, 'display:flex', 'nav')

# ---------------------------------------------------------------- Home
ABOUT = {
    'three': 'A secret signal sent into space is answered, and decades later scientists begin to doubt their own results.',
    'guide': 'Earth is demolished for a bypass, and Arthur Dent sees the galaxy with a friend, a towel and a very useful book.',
}

def following(kind, read):
    """One of the two books under Next: its name, author, and what it is about."""
    title, author = COVERS[kind][:2]
    words = [text(title, 17, SERIF, lh=22, style=clamp(2)), text(author, 15, SERIF, italic=True, color=SOFT, lh=20, style=ELLIPSIS),
             text(ABOUT[kind], 15, SANS, lh=20, style='margin-top:6px;' + clamp(5))]
    return control(book(kind, read, 108, False) + column(words, 0, 'width:120px;flex:none'),
                   f'display:flex;gap:12px;align-items:flex-start;width:240px;height:178px;color:{INK};', None, f'{title}, {words_of(read)}')

def home_body():
    t = SAMPLE
    words = column([text(t['title'], 40, SERIF, 500, italic=True, lh=44, style=clamp(3)), text(t['author'], 19, SERIF, lh=24, style=ELLIPSIS),
                    f'<div style="width:40px;height:1px;background:{INK};margin:8px 0 6px"></div>', text(t['chapter'], 17, lh=24),
                    text(t['left_text'], 17, lh=24), text(t['hours'][0].upper() + t['hours'][1:], 17, lh=24)], 6)
    side = column([words, key('Continue reading', 284, 56, 'Reader', True, size=19)], 0, 'width:284px;height:294px;justify-content:space-between')
    b = box(M, 46, CW, 312, row([book('dune', .4, 196, False), side], 24))
    stopped = column([text('Where you stopped', 17, SANS, 600, lh=22),
                      text('&#8220;' + PICKED + '&#8221;', 20, SERIF, italic=True, lh=30,
                           style=clamp(3) + ';width:460px;text-indent:-0.45em;padding-left:0.45em;margin-left:-0.45em')], 6)
    b += box(M, 370, CW, 126, control(stopped + chevron(24), f'display:flex;align-items:center;justify-content:space-between;width:{CW}px;'
                                                             f'height:126px;color:{INK};', 'Reader'))
    b += rule(M, 502, CW) + section('Next', M, 514)
    return b + box(M, 542, CW, 178, row([following(k, r) for k, r in SHELF[1:3]], 24)) + tabs('Home')

def home():
    return shell('Home', home_body() + status())

# ---------------------------------------------------------------- Library
FIELD = (f'display:flex;align-items:center;gap:10px;width:384px;height:48px;flex:none;box-sizing:border-box;'
         f'padding:0 12px;border:1.5px solid {INK};border-radius:6px;background:{PAPER};color:{INK};')

def search_row(typed=None):
    """Add, search, filter. While typing nothing moves: the filter key becomes the key that ends the search."""
    if typed is None:
        field = control(icon('search', 22) + text('Title or author', 19, SERIF, italic=True, color=SOFT, lh=44), FIELD, 'LibrarySearch',
                        'Search by title or author')
        last = key('', 48, 48, 'Filter', lead='filter', aria='Filter')
    else:
        word, caret = typed
        field = (f'<div style="{FIELD}">{icon("search", 22)}<div style="display:flex;align-items:center;flex:1;min-width:0">'
                 f'<input type="text" value="{word}" aria-label="Search by title or author" style="width:{caret}px;flex:none;height:44px;'
                 f'margin:0;padding:0;border:0;outline:0;background:transparent;color:{INK};font-family:{SERIF};font-size:21px">'
                 f'<span aria-hidden="true" style="width:2px;height:28px;background:{INK}"></span></div></div>')
        last = key('', 48, 48, 'Library', lead='close', aria='End the search')
    return box(M, 48, CW, 48, row([key('', 48, 48, 'AddBooks', lead='add', aria='Add books'), field, last], 12))

def library_body():
    h = 2 * cell_h(144) + 12
    return (status() + search_row() + box(M, 106, CW, h, grid([cell(k, r) for k, r in SHELF], 3, 144, 36, 12))
            + box(M, 680, CW, 48, pager(1, 3)) + tabs('Library'))

def library():
    return shell('Library', library_body())

def library_search():
    found = [cell(k, r) for k, r in SHELF if k in ('three', 'guide')]
    b = status() + search_row(('th', 22)) + box(M, 112, CW, 24, text('2 books', 17, SANS, 600, lh=24))
    return shell('Library, searching', b + box(M, 142, CW, cell_h(144), row(found, 36))
                 + rule(0, 536, W) + box(37, 552, 526, 234, keyboard('Done', 'Library')))

def library_empty():
    b = status() + box(168, 144, 264, 184, picture('empty', 264))
    b += box(M, 360, CW, 48, text('No books yet', 30, SERIF, 500, italic=True, lh=48), 'text-align:center')
    b += box(M, 420, CW, 56, text('Send them from your phone.<br>EPUB, PDF, MOBI, FB2 and CBZ all open.', 19, SERIF, lh=28), 'text-align:center')
    b += box(144, 508, 312, 56, key('Add books', 312, 56, 'AddBooks', True, lead='add', size=19))
    return shell('No books yet', b + rule(M, 668, CW)
                 + footnote(M, 682, CW, 'Books bought from Amazon are locked to Amazon&#8217;s reader and do not open here.', 2) + tabs('Library'))

def filter_sheet():
    def group(name, choices):
        def choice(label, on):
            return control(label, f'flex:1;min-width:0;height:48px;display:flex;align-items:center;justify-content:center;border:{4 if on else 1.5}px solid {INK};'
                           f'border-radius:6px;font-family:{SANS};font-size:17px;font-weight:{700 if on else 500};line-height:21px;white-space:nowrap;',
                           attrs=f'aria-pressed="{"true" if on else "false"}"')
        return column([text(name, 15, SANS, color=SOFT, lh=20), row([choice(c, i == 0) for i, c in enumerate(choices)], 12)], 8)
    b = library_body() + box(0, 230, W, 570, style=f'background:{PAPER};border-top:3px solid {INK}')
    b += box(M, 252, CW, 48, text('Filter', 30, SERIF, 500, italic=True, lh=48))
    b += box(M, 316, CW, 276, column([group('Show', ('All books', 'New', 'Being read', 'Finished')), group('Sort', ('Recent first', 'Title', 'Author')),
                                      group('Type', ('All types', 'EPUB', 'PDF', 'MOBI'))], 24))
    b += box(M, 720, CW, 56, row([key('Reset', 244, 56, size=19, disabled=True), key('Done', 244, 56, 'Library', True, size=19)], 16))
    return shell('Filter', b)

# ---------------------------------------------------------------- the panel
def level(label, value, y, w=360, h=48):
    """Light or warmth: a slider between two keys."""
    px = 12 + (w - 24) * value / 24
    s = (f'<rect x="12" y="{h / 2 - 0.5}" width="{w - 24}" height="1" fill="{INK}"/><rect x="12" y="{h / 2 - 3}" width="{px - 12:.1f}" height="6" fill="{INK}"/>'
         f'<circle cx="{px:.1f}" cy="{h / 2}" r="11" fill="{PAPER}" stroke="{INK}" stroke-width="3"/>')
    head = row([text(label, 17, SANS, 600, lh=22), text(f'{value} of 24', 17, SANS, lh=22)], 16, 'justify-content:space-between')
    line = row([key('', 56, lead='minus', aria=f'{label} down'), svg(w, h, s), key('', 56, lead='add', aria=f'{label} up')], 16)
    return box(M, y, CW, 22, head) + box(M, y + 28, CW, 48, line)

def panel():
    b = box(0, 0, W, 353, style=f'background:{PAPER};border-bottom:3px solid {INK}')
    b += status('Home', 'Time and status. Closes the panel', False) + level('Light', 14, 54) + level('Warmth', 8, 146)
    b += box(M, 254, CW, 68, segmented([('wifi', 'Harbour', None), ('night', 'Night', None), ('sleep', 'Sleep', 'Lockscreen'),
                                        ('settings', 'Settings', 'Settings')], CW, 68))
    return shell('The panel', home_body() + b)
