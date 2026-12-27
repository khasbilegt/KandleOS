"""Bottom tabs, with Settings behind the pull-down panel. Run: python3 -B design/nav.py OUT_DIR"""
import math, os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [os.path.join(HERE, 'lib'), HERE]
from kandle import *
import set1, build
from build import NEXT

BAR_Y = 728                        # the rule over the tabs; the bar is the 72 units under it

def gear(c):
    """Eight square teeth round a ring, on the 28 grid."""
    pts = []
    for i in range(8):
        for off, r in ((-14, 9.4), (-9, 12.6), (9, 12.6), (14, 9.4)):
            a = math.radians(i * 45 + off)
            pts.append(f'{14 + r * math.sin(a):.2f} {14 - r * math.cos(a):.2f}')
    return (stroke('M' + 'L'.join(pts) + 'Z', 2.2, c)
            + f'<circle cx="14" cy="14" r="4" fill="none" stroke="{c}" stroke-width="2.2"/>')
register_icon('settings', gear)

def bottom_tabs(active):
    """Two halves of the foot; each is one big target. The current one hangs a 3 bar from the rule."""
    out = ''
    for name, href in (('Home', 'NavHome.dc.html'), ('Library', 'NavLibrary.dc.html')):
        on = name == active
        out += (f'<a href="{href}"{" aria-current=" + chr(34) + "page" + chr(34) if on else ""} '
                f'style="display:flex;align-items:center;justify-content:center;width:{CW // 2}px;height:71px;box-sizing:border-box;'
                f'text-decoration:none;color:{INK if on else SOFT};font-family:{SERIF};font-size:22px;padding-bottom:3px;'
                f'font-weight:{500 if on else 400};font-style:{"italic" if on else "normal"};'
                f'border-top:3px solid {INK if on else PAPER}">{name}</a>')
    return rule(M, BAR_Y, CW) + box(M, BAR_Y + 1, CW, 71, out, 'display:flex', 'nav')

def handle():
    """Shows where the panel is pulled from. A tap opens it too."""
    bar = f'<span style="display:block;width:44px;height:4px;background:{INK}"></span>'
    return box(W / 2 - 48, 0, 96, 32, control(bar, 'width:96px;height:32px;display:flex;justify-content:center;padding-top:10px;',
                                             'NavPanel.dc.html', 'Open the panel'))

def home_body():
    t, d = SAMPLE, -56                                  # what the tabs took at the top
    words = column([text(t['title'], 40, SERIF, 500, italic=True, lh=44, style=clamp(2)),
                    text(t['author'], 19, SERIF, lh=24, style=ELLIPSIS),
                    f'<div style="width:40px;height:1px;background:{INK};margin:8px 0 6px"></div>',
                    text(t['chapter'], 17, lh=24, style=ELLIPSIS),
                    text(f"{t['left_text']}, {t['hours']}", 17, lh=24)], 6, 'min-height:0')
    hero = column([words, key('Continue reading', 312, 56, 'Reader.dc.html', True, size=19)], 0,
                  'height:100%;justify-content:space-between')
    b = box(M, 96 + d, CW, 256, row([cover('moby', 168, titled=False),
                                     f'<div style="width:312px;height:256px;margin-top:-4px">{hero}</div>'], 24))
    stopped = (column([text('Where you stopped', 17, SANS, 600, lh=22),
                       text('&#8220;' + PICKED + '&#8221;', 20, SERIF, italic=True, lh=30,
                            style=clamp(3) + ';text-indent:-0.45em;padding-left:0.45em;margin-left:-0.45em')], 6, 'width:468px')
               + chevron(24))
    b += box(M, 370 + d, CW, 134, control(stopped,
             f'display:flex;align-items:center;justify-content:space-between;width:{CW}px;height:134px;color:{INK};', 'Reader.dc.html'))
    b += rule(M, 522 + d, CW) + section('Next', M, 544 + d)
    b += box(M, 576 + d, CW, 180, column([leader_row(n, v, a, h=60, size=22) for n, a, v in NEXT]))
    return b + bottom_tabs('Home')

def home():
    return shell('KandleOS Home, bottom tabs', handle() + home_body())

def library():
    b = handle()
    b += box(M, 28, CW, 48, row([key('Filter', 132, 48, 'FilterSheet.dc.html', lead='filter'),
                                 '<div style="flex:1"></div>',
                                 key('Add books', 132, 48, 'AddBooks.dc.html', lead='add'),
                                 key('', 48, 48, 'LibrarySearch.dc.html', lead='search', aria='Search the library')], 12))
    books = (('moby', '60% left', 'Reader.dc.html'), ('secret', '25% left', None), ('pride', 'New', None),
             ('crime', 'New', None), ('walden', '88% left', None), ('anna', '97% left', None))
    b += box(M, 90, CW, 558, grid([book_cell(*x) for x in books], 3, 132, 54, 14))
    b += box(M, 668, CW, 48, pager(1, 3))
    return shell('KandleOS Library, bottom tabs', b + bottom_tabs('Library'))

def panel():
    """The panel as it is on the Kindle now, with a Settings key at its right end."""
    def level(label, value, top, y):
        head = row([text(label, 17, SANS, 600, lh=22), text(f'{value} of {top}', 17, SANS, lh=22)], 16, 'justify-content:space-between')
        line = row([key('', 56, lead='minus', aria=f'{label} down'), set1.slider(360, value, top, label),
                    key('', 56, lead='add', aria=f'{label} up')], 16)
        return box(M, y, CW, 22, head) + box(M, y + 28, CW, 48, line)
    clock = row([text('21:47', 30, SERIF, 500, lh=48), text('Friday 25 December', 17, lh=48, style='flex:1'),
                 row([icon('battery', 26), text('76%', 17, lh=48)], 8, 'align-items:center'),
                 key('', 48, 48, 'NavSettings.dc.html', lead='settings', aria='Settings')], 16, 'align-items:center')
    edge = 517
    b = box(0, 0, W, edge + 3, style=f'background:{PAPER};border-bottom:3px solid {INK}')
    b += box(M, 14, CW, 48, clock) + rule(M, 76, CW)
    b += level('Light', 14, 24, 92) + level('Warmth', 8, 24, 182) + rule(M, 276, CW)
    b += box(M, 292, CW, 56, row([key('Wi-Fi: On', 244, 56, lead='wifi', size=19),
                                  key('Sleep', 244, 56, 'Lock.dc.html', lead='sleep', size=19)], 16))
    b += box(M, 356, CW, 52, leader_row('Network', 'Harbour')) + rule(M, 416, CW)
    b += box(M, 432, CW, 56, row([key('Amazon&#8217;s system', 244, 56, lead='leave', size=19),
                                  key('Close', 244, 56, 'NavHome.dc.html', True, size=19)], 16))
    return shell('KandleOS Panel with Settings', home_body() + b)

def settings():
    rows = [('Theme', 'Paper', 'AiTheme'), ('Wi-Fi', 'Harbour', None), ('Add books', 'From your phone', 'AddBooks'),
            ('Lockscreen', 'Candle', 'LockPicker'), ('AI', 'Claude', 'AiSettings'), ('Sleep after', '15 minutes', 'SleepAfter'),
            ('Time zone', 'Ulaanbaatar', None), ('Software update', 'Version 0.4.0', 'Update')]
    b = screen_head('Settings', 'Back', 'NavHome.dc.html')
    b += box(M, 84, CW, 400, column([leader_row(n, v, h=50, href=f'{t}.dc.html' if t else None) for n, v, t in rows]))
    b += rule(M, 492, CW) + box(M, 500, CW, 50, leader_row('Restart or turn off', '', h=50, href='AiPower.dc.html'))
    return shell('KandleOS Settings, from the panel', b)

SCREENS = {'NavHome': home, 'NavLibrary': library, 'NavPanel': panel, 'NavSettings': settings}

if __name__ == '__main__':
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    for name, fn in SCREENS.items():
        with open(os.path.join(out, name + '.dc.html'), 'w') as f:
            f.write(fn())
