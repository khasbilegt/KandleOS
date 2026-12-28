"""Status bars over version B (canvas page "Bottom tabs"). Run: python3 -B design/nav3.py OUT_DIR"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from nav2 import *

ARCS = 'M3 11c6-6 16-6 22 0M7.500 16c4-4 9-4 13 0'
register_icon('wifi_off', lambda c: stroke(ARCS, 2.4, c) + f'<circle cx="14" cy="21.500" r="2.600" fill="{c}"/>' + stroke('M5 25L23 4', 2.6, c))
register_icon('wifi_none', lambda c: stroke(ARCS, 2.4, c) + stroke('M10.500 18.500l7 7M17.500 18.500l-7 7', 2.4, c))
def cell(level):
    """The battery, filled as far as it is charged."""
    return lambda c: (drawn.ICONS['battery'] + f'<rect x="4.7" y="10.7" width="{16.6 * level:.1f}" height="6.6" fill="#000"/>').replace('#000', c)
register_icon('bat76', cell(.76)); register_icon('bat9', cell(.12))
register_icon('charging', lambda c: stroke('M9 8H2v12h6M17 8h6v12h-7', 2.2, c) + path('M24.500 11.500h2.300v5h-2.300Z', c) + path('M14 4l-7 11h5l-1.500 9 7.500-12h-5Z', c))

def signs(color=INK, size=22, face=15, icons=('wifi',), battery='bat76', left='76%', weight=400):
    return row([icon(i, size, color) for i in icons]
               + [row([text(left, face, SANS, weight, color, lh=24), icon(battery, size + 2, color)], 6, 'align-items:center')], 12, 'align-items:center')

def bar(inner, h, style='', w=W):
    """The whole bar is one target: a tap opens the panel, as a swipe down does."""
    return box(0, 0, w, h, control(inner, f'display:block;width:{w}px;height:{h}px;', 'BarPanel.dc.html', 'Time and status. Opens the panel'), style)

def three(left, mid, right, h, pad=0):
    side = 'flex:1;display:flex;align-items:center;'
    return (f'<span style="display:flex;align-items:center;box-sizing:border-box;width:{W}px;height:{h}px;padding:{pad}px {M}px 0">'
            f'<span style="{side}">{left}</span><span style="display:flex;align-items:center">{mid}</span>'
            f'<span style="{side}justify-content:flex-end">{right}</span></span>')

def bar_a(**s):
    return bar(three(row([text('21:47', 15, SANS, 600, lh=24), text('Fri 25 Dec', 15, SANS, lh=24)], 10), '', signs(**s), 32, 4), 32)
def bar_b():
    return bar(three(text('Friday 25 December', 15, SANS, lh=24), text('21:47', 17, SANS, 700, lh=24), signs(), 35), 35) + rule(0, 35, W)
def bar_c():
    return bar(three('', text('Friday 25 December, 21:47. Wi-Fi on. Battery 76%.', 17, SERIF, italic=True, lh=24), '', 34, 4), 34)
def bar_d():
    return bar(three(text('21:47', 15, SANS, 600, PAPER, lh=24), text('Friday 25 December', 15, SANS, 400, PAPER, lh=24), signs(PAPER), 34), 34, f'background:{INK}')
def bar_e():
    t = row([text('21:47', 30, SERIF, 500, lh=48), text('Friday 25 December', 17, lh=48)], 16, 'align-items:center')
    return bar(three(t, '', signs(size=24, face=17), 62), 62) + rule(M, 62, CW)

# name, title, bar, Home (top, cover width), Library (keys y, grid y, cover width)
BARS = [('A', 'time left, signs right', bar_a, (40, 204), (40, 104, 156)),
        ('B', 'ruled, time in the middle', bar_b, (50, 196), (48, 112, 156)),
        ('C', 'in words', bar_c, (42, 202), (42, 106, 156)),
        ('D', 'black strip', bar_d, (50, 196), (48, 110, 156)),
        ('E', 'large clock', bar_e, (78, 178), (74, 134, 156))]

def states():
    """Bar A in each state it can be in."""
    rows = [('Wi-Fi on, connected', {}), ('Wi-Fi on, no network', dict(icons=('wifi_none',))), ('Wi-Fi off', dict(icons=('wifi_off',))),
            ('Airplane mode', dict(icons=('plane',))),
            ('Charging', dict(battery='charging')), ('Battery low', dict(battery='bat9', left='9%', weight=700))]
    b = box(M, 32, CW, 48, text('What the signs mean', 30, SERIF, 500, italic=True, lh=48))
    for i, (name, s) in enumerate(rows):
        y = 96 + i * 104
        b += rule(M, y, CW) + box(M, y + 12, CW, 24, text(name, 17, SANS, 600, lh=24))
        b += box(M, y + 44, CW, 28, row([row([text('21:47', 15, SANS, 600, lh=24), text('Fri 25 Dec', 15, SANS, lh=24)], 10), signs(**s)], 0,
                                        'justify-content:space-between;align-items:center'))
    return shell('KandleOS Status signs', b)

def progress():
    """Three signs for how much of a book is read, at three sizes of use."""
    steps = (0, .1, .25, .5, .75, .95, 1)
    names = ('New', '10%', '25%', '50%', '75%', '95%', 'Done')
    b = box(M, 32, CW, 48, text('How much is read', 30, SERIF, 500, italic=True, lh=48))
    for i, (name, sign, note) in enumerate((('Circle', pie, 'Fills as you read. Used in these drawings.'), ('Ring', ring, 'Lighter; the edge fills instead.'),
                                            ('Candle', taper, 'Burns down as you read, like your lockscreen.'))):
        y = 100 + i * 224
        b += rule(M, y, CW)
        b += box(M, y + 14, CW, 24, row([text(name, 17, SANS, 600, lh=24), text(note, 15, SANS, color=SOFT, lh=24)], 12))
        cells = [column([sign(r, 32), text(n, 15, SANS, color=SOFT, lh=20)], 6, 'width:72px;align-items:center') for r, n in zip(steps, names)]
        b += box(M, y + 54, CW, 60, row(cells, 0))
        titles = [row([text(COVERS[k][0], 17, SERIF, lh=22), sign(r, 20)], 8, 'align-items:center') for k, r in (('dune', .4), ('three', 0), ('anna', 1))]
        b += box(M, y + 140, CW, 32, row(titles, 24, 'justify-content:space-between;align-items:center'))
    return shell('KandleOS Reading progress', b)

SCREENS, ROWS = {}, []
homes, libs = [], []
for letter, title, fn, (top, cw), lib in BARS:
    SCREENS[f'BarHome{letter}'] = lambda fn=fn, top=top, cw=cw: shell('KandleOS Home', home_b_body(top, cw) + fn())
    SCREENS[f'BarLibrary{letter}'] = lambda fn=fn, lib=lib: shell('KandleOS Library', library_b_body(*lib) + fn())
    homes.append((f'BarHome{letter}', f'Home, {letter}: {title}')); libs.append((f'BarLibrary{letter}', f'Library, {letter}: {title}'))
SCREENS['BarPanel'] = panel_b
SCREENS['BarStates'] = states
SCREENS['BarProgress'] = progress
ROWS = [('Status bar on Home', homes), ('The same on Library', libs),
        ('Panel and signs', [('BarPanel', 'Pull-down panel'), ('BarStates', 'What the signs mean'), ('BarProgress', 'Reading progress, three signs')])]

if __name__ == '__main__':
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    for name, fn in SCREENS.items():
        h = fn()
        for old, new in (('NavHomeB.dc', 'BarHomeA.dc'), ('NavLibraryB.dc', 'BarLibraryA.dc'), ('NavPanelB.dc', 'BarPanel.dc'), ('NavSettings.dc', 'AiMain.dc')):
            h = h.replace(old, new)
        if name[:-1] in ('BarHome', 'BarLibrary'):                 # the tabs stay within one variation
            for p in ('BarHome', 'BarLibrary'):
                h = h.replace(f'{p}A.dc', f'{p}{name[-1]}.dc')
        with open(os.path.join(out, name + '.dc.html'), 'w') as f:
            f.write(h)
