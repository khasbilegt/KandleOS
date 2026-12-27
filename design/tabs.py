"""The chosen tabs: status bar B, bottom bar, search in the Library's top row, panel under the same bar.
Canvas page "Bottom tabs", row "Chosen". Run: python3 -B design/tabs.py OUT_DIR"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from nav3 import *
from nav3 import bar, three                        # not hidden by a later import
import marks, lines

def nudged(name, size, down):
    """An icon moved onto the middle of the figures beside it (measured from the render)."""
    return f'<span style="display:flex;position:relative;top:{down}px">{icon(name, size)}</span>'

def right_signs():
    left = row([text('76%', 17, SANS, lh=24), nudged('bat76', 24, .8)], 6, 'align-items:center')
    return row([nudged('wifi', 22, .4), left], 12, 'align-items:center')

def status(href='BarPanel.dc.html', aria='Time and status. Opens the panel', line=True):
    """One size of type, so date, time and battery share a baseline. The panel keeps it in the same place."""
    b = bar(three(text('Friday 25 December', 17, SANS, lh=24), text('21:47', 17, SANS, 700, lh=24), right_signs(), 35), 35)
    return b.replace('BarPanel.dc.html', href).replace('Time and status. Opens the panel', aria) + (rule(0, 35, W) if line else '')

FIELD_W = CW - 2 * (48 + 12)
FIELD = (f'display:flex;align-items:center;gap:10px;width:{FIELD_W}px;height:48px;flex:none;box-sizing:border-box;'
         f'padding:0 12px;border:1.5px solid {INK};border-radius:6px;background:{PAPER};color:{INK};')

def search_row(typed=None):
    """Add, search, filter. While typing nothing moves: the filter key becomes the key that clears the search."""
    add = key('', 48, 48, 'AddBooks.dc.html', lead='add', aria='Add books')
    if typed is None:
        field = control(icon('search', 22) + text('Title or author', 19, SERIF, italic=True, color=SOFT, lh=44), FIELD,
                        'TabSearch.dc.html', 'Search by title or author')
        last = key('', 48, 48, 'FilterSheet.dc.html', lead='filter', aria='Filter')
    else:
        word, caret = typed
        field = (f'<div style="{FIELD}">{icon("search", 22)}<div style="display:flex;align-items:center;flex:1;min-width:0">'
                 f'<input type="text" value="{word}" aria-label="Search by title or author" style="width:{caret}px;flex:none;height:44px;'
                 f'margin:0;padding:0;border:0;outline:0;background:transparent;color:{INK};font-family:{SERIF};font-size:21px">'
                 f'<span aria-hidden="true" style="width:2px;height:28px;background:{INK}"></span></div></div>')
        last = key('', 48, 48, 'TabLibrary.dc.html', lead='close', aria='Clear search')
    return box(M, 48, CW, 48, row([add, field, last], 12))

CHOICE = lines.line            # books with a little depth, standing on a line that fills as you read

def tab_home():
    return tab_home_marked(CHOICE)

def tab_home_stacked():
    return shell('KandleOS Home, stacked', home_b_body(50, 196, True) + status())

def tab_home_columns():
    return shell('KandleOS Home, two columns', home_b_body(50, 196, 'columns') + status())

def tab_home_marked(mark):
    return shell('KandleOS Home', home_b_body(50, 196, 'columns', mark) + status())

def tab_library(mark=None):
    return shell('KandleOS Library', status() + search_row() + big_grid(112, 144, 14, mark)
                 + box(M, 680, CW, 48, pager(1, 3)) + tabs_b('Library'))

def tab_search():
    found = [shelf_cell(k, r, None, 144, CHOICE) for k, r in BOOKS if k in ('walden', 'pride')]
    b = status() + search_row(('de', 22)) + box(M, 112, CW, 24, text('2 books', 17, SANS, 600, lh=24))
    b += box(M, 146, CW, 266, row(found, 36))
    b += rule(0, 536, W) + box(37, 552, 526, 234, keyboard('Done', 'TabLibrary.dc.html'))
    return shell('KandleOS Library, searching', b)

def panel():
    b = box(0, 0, W, 353, style=f'background:{PAPER};border-bottom:3px solid {INK}')
    b += status('TabHome.dc.html', 'Time and status. Closes the panel', False) + level('Light', 14, 24, 54) + level('Warmth', 8, 24, 146)
    b += box(M, 254, CW, 68, segmented([('wifi', 'Harbour', None), ('night', 'Night', None), ('sleep', 'Sleep', 'Lock.dc.html'),
                                        ('settings', 'Settings', 'NavSettings.dc.html')], CW, 68))
    return shell('KandleOS Panel', home_b_body(50, 196, 'columns', CHOICE) + b)

def solid(size=20):
    return svg(size, size, f'<circle cx="14" cy="14" r="12" fill="{INK}"/>' + path('M10.800 8.200L20 14L10.800 19.800Z', PAPER), '0 0 28 28')

def opens(size=20):
    """An open book."""
    return svg(size, size, stroke('M14 8.500C11 6 7 5.500 3 6V21.500C7 21 11 21.500 14 24C17 21.500 21 21 25 21.500V6C21 5.500 17 6 14 8.500ZM14 8.500V23', 2.2, INK), '0 0 28 28')

def tag(size=20):
    k = size / 20
    return (f'<span style="display:inline-flex;align-items:center;justify-content:center;width:{42*k:.0f}px;height:{22*k:.0f}px;box-sizing:border-box;'
            f'border:1.5px solid {INK};border-radius:{11*k:.0f}px;font-family:{SANS};font-size:{14*k:.0f}px;font-weight:600;line-height:1">New</span>')

def all_icons():
    """Every small sign drawn so far, from new to finished, large and at the size it has beside a name."""
    b = box(M, 20, CW, 44, text('Icons for how much is read', 30, SERIF, 500, italic=True, lh=44))
    states = ((0, 'New'), (.1, '10%'), (.25, '25%'), (.5, '50%'), (.75, '75%'), (.95, '95%'), (1, 'Done'))
    for i, (name, sign, note) in enumerate((('Moon', lines.moon_icon, 'Grows from new to full.'), ('Circle', pie, 'Fills like a clock.'),
                                            ('Ring', ring, 'The edge fills.'), ('Candle', taper, 'Burns down, like your lockscreen.'))):
        y = 72 + i * 180
        b += rule(M, y, CW) + box(M, y + 8, CW, 24, row([text(name, 17, SANS, 600, lh=24), text(note, 15, SANS, color=SOFT, lh=24)], 12))
        b += box(M, y + 42, CW, 72, row([column([sign(r, 40), text(n, 15, SANS, color=SOFT, lh=20)], 6, 'width:72px;align-items:center') for r, n in states], 0))
        b += box(M, y + 130, CW, 28, row([row([text(COVERS[k][0], 17, SERIF, lh=22), sign(r, 20)], 8, 'align-items:center') for k, r in (('moby', .4), ('pride', 0), ('anna', 1))],
                                         0, 'justify-content:space-between;align-items:center'))
    return shell('KandleOS Icons for how much is read', b)

def new_signs():
    b = box(M, 32, CW, 48, text('A book you have not opened', 30, SERIF, 500, italic=True, lh=48))
    signs_ = (('1. Start', start, 'The same circle with a start mark. Used in the screens.'), ('2. Solid start', solid, 'Stronger, like a black button.'),
              ('3. Open book', opens, 'Says read me, but is no circle.'), ('4. New', tag, 'The word, in a small key.'))
    for i, (name, sign, note) in enumerate(signs_):
        y = 100 + i * 168
        b += rule(M, y, CW) + box(M, y + 14, CW, 24, row([text(name, 17, SANS, 600, lh=24), text(note, 15, SANS, color=SOFT, lh=24)], 12))
        b += box(M, y + 58, 96, 88, sign(44), 'display:flex;align-items:center')
        for j, (k, s) in enumerate((('moby', pie(.4)), ('pride', sign(20)), ('anna', pie(1)))):
            b += box(M + 144, y + 50 + j * 34, CW - 144, 30, row([text(COVERS[k][0], 19, SERIF, lh=30), s], 0, 'justify-content:space-between;align-items:center'))
    return shell('KandleOS New book signs', b)

CHOSEN = [('TabHome', 'Home', tab_home), ('TabLibrary', 'Library', lambda: tab_library(CHOICE)),
          ('TabSearch', 'Library, typing a search', tab_search), ('BarPanel', 'Pull-down panel', panel),
          ('TabHomeStacked', 'Home, stacked, circle', tab_home_stacked), ('TabHomeColumns', 'Home, two columns, circle', tab_home_columns),
          ('TabHomeBadge', 'Home, page edge', lambda: tab_home_marked(marks.edge)), ('TabLibraryBadge', 'Library, page edge', lambda: tab_library(marks.edge))]
IDEAS = [('BarIdeas', 'Four ideas', marks.ideas), ('IdeaRibbon', 'Library, 1. Ribbon', lambda: tab_library(marks.ribbon)),
         ('IdeaMoon', 'Library, 2. Moon', lambda: tab_library(marks.moon)), ('IdeaBand', 'Library, 3. Paper band', lambda: tab_library(marks.band)),
         ('IdeaEdge', 'Library, 4. Page edge', lambda: tab_library(marks.edge))]
LINES = [('LineIdeas', 'Four sideways ideas', lines.lines_board)] + [
    (f'Line{n}{s}', f'{t}, {name}', fn) for n, name, mark in (('Foot', 'A. Foot', lines.foot), ('Rule', 'B. Line', lines.line), ('Steps', 'C. Ten pages', lines.steps), ('Moon', 'D. Moon', lines.path_moon))
    for s, t, fn in (('Home', 'Home', lambda mark=mark: tab_home_marked(mark)), ('Library', 'Library', lambda mark=mark: tab_library(mark)))]
ICONS = [('IconAll', 'All the icons', all_icons), ('IconNew', 'New book, four signs', new_signs)] + [
    (f'Icon{n}{s}', f'{t}, {n.lower()}', fn) for n, sign in (('Moon', lines.moon_icon), ('Circle', pie), ('Ring', ring), ('Candle', taper))
    for s, t, fn in (('Home', 'Home', lambda m=lines.with_sign(sign): tab_home_marked(m)), ('Library', 'Library', lambda m=lines.with_sign(sign): tab_library(m)))]
SIGNS = [('BarNew', 'New book, four signs', new_signs), ('BarProgress', 'Reading progress, three signs', progress)]

if __name__ == '__main__':
    for name, _, fn in CHOSEN + IDEAS + LINES + ICONS + SIGNS:
        h = fn()
        for old, new in (('NavHomeB.dc', 'TabHome.dc'), ('NavLibraryB.dc', 'TabLibrary.dc'), ('NavSettings.dc', 'AiMain.dc')):
            h = h.replace(old, new)
        if name.endswith('Badge') or name.startswith('Idea'):                                  # the tabs stay within the badge version
            h = h.replace('TabHome.dc', 'TabHomeBadge.dc').replace('TabLibrary.dc', 'TabLibraryBadge.dc')
        if name.startswith(('Line', 'Icon')) and name.endswith(('Home', 'Library')):   # the tabs stay within one idea
            stem = name.removesuffix('Home').removesuffix('Library')
            h = h.replace('TabHome.dc', stem + 'Home.dc').replace('TabLibrary.dc', stem + 'Library.dc')
        with open(os.path.join(sys.argv[1], name + '.dc.html'), 'w') as f:
            f.write(h)
