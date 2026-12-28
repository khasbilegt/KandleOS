"""The 1.0 screens (canvas page "1.0"): candles, icons, updates from GitHub, how KandleOS opens.
Run: python3 -B design/v1/screens.py OUT_DIR"""
import os, re, sys
ROOT = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [ROOT, os.path.dirname(ROOT)]
from nav3 import *
from tabs import *
import art, kandle, pictures
import set2



def drawn(name, size, color=INK):
    return svg(size, size, art.ICONS[name].replace('#000', color), '0 0 28 28')


# ---------------------------------------------------------------- candles
def lock(which, left):
    words = lock_words(left)
    pic = box(24, 24, 552, 576, svg(552, 576, art.CANDLES[which](left)))
    if which != 'C':
        return shell('KandleOS Lockscreen', pic + words)
    return shell('KandleOS Lockscreen', pic + re.sub(r'#(000|333|555)\b', PAPER, words), INK, PAPER)


def burning():
    b = box(M, 20, CW, 44, text('From new to the last page', 30, SERIF, 500, italic=True, lh=44))
    for i, (k, name) in enumerate((('A', 'A. Line'), ('B', 'B. Light'), ('C', 'C. Night'))):
        y = 76 + i * 236
        b += rule(M, y, CW) + box(M, y + 8, CW, 24, text(name, 17, SANS, 600, lh=24))
        for j, left in enumerate((1, .7, .4, .15, 0)):
            pic = svg(98, 162, art.CANDLES[k](left), '100 0 352 576')
            b += box(M + j * 101.5, y + 40, 98, 162, pic)
            b += box(M + j * 101.5, y + 206, 98, 20, text('New' if left == 1 else f'{round(left * 100)}% left' if left else 'Last page', 15, SANS, color=SOFT, lh=20,
                                                      style='text-align:center'))
    return shell('KandleOS Candles', b)


# ---------------------------------------------------------------- one candle in every picture
def starting(name, title, line, weight=400):
    words = column([text(title, 40, SERIF, 500, italic=True, lh=46), text(line, 20, SANS, weight, lh=28, style='margin-top:6px')])
    return shell('KandleOS ' + line, box(24, 24, 552, 576, picture(name, 552))
                 + box(M, 608, CW, 154, words, 'display:flex;flex-direction:column;justify-content:center;text-align:center'))


def no_books():
    b = status() + box(168, 144, 264, 184, picture('empty', 264))
    b += box(M, 360, CW, 48, text('No books yet', 30, SERIF, 500, italic=True, lh=48), 'text-align:center')
    b += box(M, 420, CW, 56, text('Send them from your phone.<br>EPUB, PDF, MOBI, FB2 and CBZ all open.', 19, SERIF, lh=28), 'text-align:center')
    b += box(144, 508, 312, 56, key('Add books', 312, 56, 'AddBooks.dc.html', True, lead='add', size=19))
    return shell('KandleOS No books yet', b + rule(M, 668, CW)
                 + footnote(M, 682, CW, 'Books bought from Amazon are locked to Amazon&#8217;s reader and do not open here.', 2) + tabs_b('Library'))


def lock_styles():
    return set2.lock_picker()


def lock_quote():
    quote = text('&#8220;' + PICKED + '&#8221;', 34, SERIF, italic=True, lh=50, style='text-align:center;text-wrap:balance;' + clamp(7))
    group = column([f'<div style="display:flex;justify-content:center">{picture("quote_mark", 100)}</div>', quote,
                    text(SAMPLE['chapter'], 17, color=SOFT, lh=22, style='text-align:center')], 20)
    return shell('KandleOS Lockscreen, quote', box(M, 24, CW, 560, group, 'display:flex;flex-direction:column;justify-content:center')
                 + rule(276, 596, 48) + lock_words())


def library_cover(w):
    name = ('<text x="300" y="806" text-anchor="middle" font-family="Piazzolla, serif" font-style="italic" font-weight="500" '
            'font-size="112">KandleOS</text>')
    edge = '<path d="M3 3H597V897H3Z" fill="none" stroke="#000" stroke-width="6"/>'
    return svg(w, round(w * 1.5), pictures.library_cover() + name + edge, '0 0 600 900')


def amazon_library():
    """A sketch of Amazon's library, only to show the KandleOS cover among other books. Not Amazon's own drawing."""
    grey = lambda w, h: f'<div style="width:{w}px;height:{h}px;box-sizing:border-box;border:1.5px solid #999;background:#eee"></div>'
    cells = [library_cover(152)] + [grey(152, 228) for _ in range(5)]
    b = box(M, 24, CW, 32, row([text('Library', 22, SANS, 600, lh=32), text('A sketch, not Amazon&#8217;s own screen', 15, SANS, color=SOFT, lh=32)],
                               12, 'justify-content:space-between'))
    b += rule(M, 68, CW) + box(M, 92, CW, 496, grid(cells, 3, 152, 24, 40))
    b += rule(M, 620, CW) + box(M, 636, CW, 80, row([library_cover(52), column([text('KandleOS', 21, SANS, 600, lh=28),
                                                                               text('KandleOS', 17, SANS, color=SOFT, lh=24)], 0)], 20))
    return shell('KandleOS in Amazon&#8217;s library', b + footnote(M, 740, CW, 'As a cover above, and as a row in the list below.', 1))


def every_picture():
    b = box(M, 16, CW, 40, text('One candle, every picture', 30, SERIF, 500, italic=True, lh=40)) + rule(M, 64, CW)
    rows = ((78, 150, (('candle_unlit', 'First seconds'), ('candle_lit', 'Opening'), ('candle_out', 'Handing over'))),
            (270, 132, (('empty', 'No books yet'), ('quote_mark', 'Quote'), (None, 'Amazon&#8217;s library'))),
            (444, 118, (('lock_candle', 'Candle'), ('lock_cover', 'Cover'), ('lock_quote', 'Quote'), ('lock_photo', 'Photo'), ('lock_plain', 'Plain'))),
            (604, 138, (('dune', 'dune'), ('three_body', 'three'), ('guide', 'guide'), ('kubernetes', 'kubernetes'), ('hamming', 'hamming'))))
    for y, h, items in rows:
        w = CW / len(items)
        for i, (name, label) in enumerate(items):
            if name is None:
                inner = library_cover(round(h / 1.5))
            elif label in COVERS:
                inner, label = cover(label, round(h / 1.5)), ''    # the cover says it
            else:
                vw, vh, _ = pictures.PICTURES[name]
                inner = picture(name, round(h * vw / vh))
            b += box(M + i * w, y, w, h, inner, 'display:flex;justify-content:center')
            b += box(M + i * w, y + h + 6, w, 20, text(label, 14, SANS, color=SOFT, lh=20, style='text-align:center;' + ELLIPSIS))
    return shell('KandleOS Pictures', b)


# ---------------------------------------------------------------- icons
NAMES = [n for n in art.ICONS]


def icon_sheet(title, draw):
    b = box(M, 20, CW, 44, text(title, 30, SERIF, 500, italic=True, lh=44)) + rule(M, 76, CW)
    for i, n in enumerate(NAMES):
        x, y = M + (i % 5) * 101, 96 + (i // 5) * 98
        b += box(x, y, 100, 52, draw(n, 48), 'display:flex;justify-content:center')
        b += box(x, y + 56, 100, 20, text(n.replace('_', ' '), 15, SANS, color=SOFT, lh=20, style='text-align:center'))
    return shell('KandleOS ' + title, b)


# ---------------------------------------------------------------- updates
def says(s, y, lines=1, size=19, lh=28):
    return box(M, y, CW, lh * lines, text(s, size, SERIF, lh=lh))


def wide(label, y, href=None, primary=False):
    return box(M, y, CW, 56, key(label, CW, 56, href, primary, size=19))


def notes(items, y, h, size=19, lh=28):
    li = ''.join(f'<div style="display:flex;gap:12px"><span>&#8226;</span><span>{t}</span></div>' for t in items)
    return box(M, y, CW, h, f'<div style="display:flex;flex-direction:column;gap:6px;font-family:{SERIF};font-size:{size}px;line-height:{lh}px">{li}</div>')


def title_line(left, right, y):
    return box(M, y, CW, 40, row([text(left, 27, SERIF, 500, italic=True, lh=40), text(right, 15, SANS, color=SOFT, lh=40)], 12,
                                 'justify-content:space-between'))


def page(body, title='Software update', back='Settings', href='OneSettings.dc.html'):
    return shell('KandleOS ' + title, screen_head(title, back, href) + body)


FOOT = lambda y: (rule(M, y, CW) + box(M, y + 12, CW, 52, leader_row('Look for updates', 'Every day', href='OneUpdates.dc.html'))
                  + box(M, y + 64, CW, 52, leader_row('What&#8217;s new', '1.0.0', href='OneNews.dc.html'))
                  + box(M, y + 116, CW, 52, leader_row('Send from a computer', '', href='Update.dc.html')))


def up_to_date():
    return page(title_line('KandleOS 1.0.0', '28 December 2026', 96) + says('This is the newest version.', 140)
                + wide('Look now', 192, 'OneFound.dc.html') + FOOT(280))


def found():
    return page(title_line('KandleOS 1.1.0 is ready', '5 MB', 96) + says('You have 1.0.0.', 140)
                + notes(['Books can be sorted into collections.', 'The clock corrects itself over Wi-Fi.', 'Pages in large PDF files turn faster.'], 184, 102)
                + wide('Download and install', 312, 'OneDownload.dc.html', True) + FOOT(400))


def downloading():
    bar = (f'<div style="width:{CW}px;height:12px;box-sizing:border-box;border:1.5px solid {INK};border-radius:6px;overflow:hidden">'
           f'<div style="width:60%;height:100%;background:{INK}"></div></div>')
    return page(title_line('KandleOS 1.1.0', '60%', 96) + box(M, 148, CW, 12, bar) + says('Downloading. You can keep reading.', 180)
                + wide('Cancel', 232, 'OneFound.dc.html'))


def ready():
    return page(title_line('KandleOS 1.1.0 is installed', '', 96) + says('It starts with the next restart. If it does not start, the version you have now comes back.', 140, 2)
                + wide('Restart now', 220, None, True) + wide('Later', 292, 'OneSettings.dc.html'))


def news():
    b = title_line('1.0.0', '28 December 2026', 88)
    b += notes(['A new candle and new icons.', 'Updates come from GitHub, over Wi-Fi.', 'Every version&#8217;s changes can be read here.',
                'The AI key is stored encrypted.', 'Opens as an app, or starts with the Kindle.'], 132, 170)
    b += rule(M, 318, CW) + title_line('0.5.2', '27 December 2026', 330)
    b += notes(['Asking again about the same words adds the answer under the first.', 'A long note scrolls with a swipe.',
                'The covers on the page you see are drawn first.'], 374, 130)
    b += rule(M, 526, CW) + title_line('0.5.1', '26 December 2026', 538)
    b += notes(['Covers keep their own shape.', 'The panel opens over a book&#8217;s top bar.'], 582, 62)
    return page(b + box(M, 720, CW, 48, pager(1, 4)), 'What&#8217;s new', 'Back', 'OneUpdates.dc.html')


def settings_list(update):
    rows = [('Theme', 'Paper'), ('Add books', 'From your phone'), ('Lockscreen', 'Candle'), ('AI', 'Claude'), ('Sleep after', '15 minutes'),
            ('Time zone', 'Ulaanbaatar'), ('Start-up', 'KandleOS'), ('Software update', update)]
    to = {'Start-up': 'OneStart.dc.html', 'Software update': 'OneFound.dc.html'}
    b = box(M, 84, CW, 400, column([leader_row(t, v, href=to.get(t), h=50) for t, v in rows]))
    return page(b + rule(M, 492, CW) + box(M, 500, CW, 50, leader_row('Restart or turn off', '', h=50)), 'Settings', 'Home', 'OneHome.dc.html')


# ---------------------------------------------------------------- app or whole system
def start():
    def choice(title, lines, on, y):
        sign = (f'<span style="width:26px;height:26px;flex:none;box-sizing:border-box;border:{8 if on else 2}px solid {INK};border-radius:13px;margin-top:3px"></span>')
        words = column([text(title, 21, SERIF, 600 if on else 400, lh=30), text(lines, 17, SERIF, color=SOFT, lh=24)], 2)
        return box(M, y, CW, 106, control(sign + words, f'width:{CW}px;height:106px;display:flex;gap:16px;align-items:flex-start;color:{INK};'))
    b = choice('KandleOS', 'The Kindle starts straight into KandleOS. Amazon&#8217;s system stays hidden, for recovery.', True, 100)
    b += choice('Amazon&#8217;s system', 'KandleOS is an app: open it from Amazon&#8217;s library, and close it to go back.', False, 218)
    b += rule(M, 340, CW) + footnote(M, 356, CW, 'Both use the same books, notes and settings. You can change this at any time.', 2)
    return page(b, 'Start-up')


SCREENS = [   # row, file, title, how
    ('Lockscreen candle', [('OneLockA', 'A. Line', lambda: lock('A', .75)), ('OneLockB', 'B. Light (recommended)', lambda: lock('B', .75)),
                           ('OneLockC', 'C. Night', lambda: lock('C', .75)), ('OneBurn', 'How each burns down', burning),
                           ('OneLockLast', 'B, near the end', lambda: lock('B', .12))]),
    ('One candle, every picture', [('OnePictures', 'Every picture', every_picture),
                                   ('OneTap', 'Start-up, first three seconds', lambda: starting('candle_unlit', 'KandleOS', 'Tap anywhere for Amazon&#8217;s system', 600)),
                                   ('OneOpening', 'Start-up, opening', lambda: starting('candle_lit', 'KandleOS', 'Opening your library')),
                                   ('OneAmazon', 'Handing over', lambda: starting('candle_out', 'Amazon&#8217;s system', 'Starting. This takes about two minutes.')),
                                   ('OneEmpty', 'Empty library', no_books), ('OneStyles', 'Lockscreen styles', lock_styles), ('OneQuote', 'Lockscreen, quote', lock_quote),
                                   ('OneAmazonLibrary', 'KandleOS in Amazon&#8217;s library', amazon_library)]),
    ('Icons', [('OneIconsNew', 'New', lambda: icon_sheet('New icons', drawn)),
               ('OneHome', 'New icons on Home', tab_home), ('OneLibrary', 'New icons in the Library', lambda: tab_library(CHOICE)),
               ('OnePanel', 'New icons in the panel', panel)]),
    ('Updates from GitHub', [('OneSettings', 'Settings, a version is ready', lambda: settings_list('1.1.0 is ready')), ('OneUpdates', 'Up to date', up_to_date),
                             ('OneFound', 'A new version', found), ('OneDownload', 'Downloading', downloading), ('OneReady', 'Installed', ready),
                             ('OneNews', 'What is new, every version', news)]),
    ('App or whole system', [('OneStart', 'What the Kindle starts with', start)]),
]

if __name__ == '__main__':
    for _, items in SCREENS:
        for name, _, fn in items:
            h = fn()
            for a, z in (('TabHome.dc', 'OneHome.dc'), ('TabLibrary.dc', 'OneLibrary.dc'), ('NavHomeB.dc', 'OneHome.dc'), ('NavLibraryB.dc', 'OneLibrary.dc'),
                         ('BarPanel.dc', 'OnePanel.dc'), ('NavSettings.dc', 'OneSettings.dc')):
                h = h.replace(a, z)
            with open(os.path.join(sys.argv[1], name + '.dc.html'), 'w') as f:
                f.write(h)
