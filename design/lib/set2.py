"""Set 2: setup, lockscreens, themes, phone. Builds on kandle; never edits it.

Usage: python3 -B design/lib/set2.py [Name ...]   writes design/project/<Name>.dc.html
"""
import math, os, random, re, sys

LIB = os.path.dirname(os.path.abspath(__file__))
DESIGN = os.path.dirname(LIB)
sys.path[:0] = [LIB, DESIGN]
from kandle import *
import build   # the lead's screens; importing writes nothing

# ---------------------------------------------------------------- helpers
def center(s, y, size=17, face=SANS, weight=400, color=INK, italic=False, lh=None, x=M, w=CW, style=''):
    lh = lh or round(size * 1.3)
    return box(x, y, w, lh * (style.count('\n') + 1),
               text(s, size, face, weight, color, italic, lh, 'text-align:center;' + style))

def switch_row(label, on, sub='', w=CW, h=56):
    """A setting that is on or off: label, then an On | Off bar with the state boxed."""
    st = f'font-family:{SANS};font-size:17px'
    sw = choice_bar([('On', f'{label}: on', st), ('Off', f'{label}: off', st)], 0 if on else 1, 132, 48, label)
    return (f'<div style="display:flex;align-items:center;justify-content:space-between;width:{w}px;height:{h}px;'
            f'border-bottom:1px solid {INK};box-sizing:border-box">'
            f'<span style="font-family:{SERIF};font-size:21px;white-space:nowrap">{label}</span>{sw}</div>')

def field(w, h):
    """The black inked block with a slightly uneven edge, as under the candle print."""
    return path(f'M0 3Q{w*.27:.0f} -1 {w*.56:.0f} 2T{w} 0Q{w-3} {h*.45:.0f} {w} {h-2}'
                f'Q{w*.72:.0f} {h+1} {w*.47:.0f} {h-1}T1 {h}Q-1 {h*.59:.0f} 0 3Z')

# ---------------------------------------------------------------- woodcuts
def welcome_art(w=504, h=392):
    """Setup print: a lit candle over an open book."""
    r = random.Random(11)
    s = field(w, h)
    cx, top = 252, 196                     # wax top
    fh = 80
    fy = top - 10 - fh * .46
    for r0, r1, n, wd in ((56, 90, 22, 8), (104, 146, 34, 6.5), (162, 204, 46, 4.5), (220, 256, 58, 3)):
        for i in range(n):
            a = 2*math.pi*(i + r.uniform(-.18, .18))/n
            pts = [(cx + q*math.sin(a), fy - q*math.cos(a)) for q in (r0 + r.uniform(-4, 6), (r0+r1)/2, r1 + r.uniform(-12, 9))]
            if any(x < 18 or x > w-18 or y < 18 or y > 268 or (cx-50 < x < cx+50 and y > top-16) for x, y in pts):
                continue
            s += gouge(*pts[0], *pts[2], wd)
    # candle
    s += path(f'M{cx-32} {top}C{cx-28} {top-9} {cx+28} {top-9} {cx+32} {top}V290H{cx-32}Z', PAPER)
    s += stroke(f'M{cx-30} {top+1}C{cx-18} {top+10} {cx+18} {top+10} {cx+30} {top+1}', 3)
    s += stroke(f'M{cx-23} {top+8}c2 12-2 18-1 30', 3) + stroke(f'M{cx-13} {top+9}c-2 8 0 14-2 20', 3)
    for gx, t, wd in ((24, 22, 8), (12, 46, 5), (0, 66, 3)):
        s += gouge(cx+gx, 290, cx+gx-1, top+t, wd, INK, 2)
    s += flame(cx+1, top-10, fh)
    s += stroke(f'M{cx} {top}c0-8-1-12 3-20', 5, INK) + stroke(f'M{cx} {top}c0-4 0-7 1-9', 3, PAPER)
    # open book, two leaves and the boards under them
    s += path('M40 300Q146 262 252 300Q358 262 464 300L486 356Q366 326 252 366Q138 326 18 356Z', PAPER, f'stroke="{INK}" stroke-width="6"')
    s += path('M252 282Q146 244 52 284L32 340Q146 308 252 348Q358 308 472 340L452 284Q358 244 252 282Z', PAPER, f'stroke="{INK}" stroke-width="5"')
    s += stroke('M252 282V348', 4)
    for i in range(3):
        y = 280 + i*13
        for side in (-1, 1):
            a, b = (252 + side*24, y + 3), (252 + side*(176 + i*4), y + 4)
            s += gouge(*a, *b, 4.2, INK, side*15)
    for x, y, ln in ((36, 376, 62), (128, 381, 40), (196, 377, 30), (284, 380, 54), (368, 376, 34), (426, 381, 44)):
        s += gouge(x, y, x + ln, y - 2, 5)
    return svg(w, h, s, f'0 0 {w} {h}')

def shelf_art(w=264, h=184):
    """Empty library: a bare shelf and an unlit chamberstick, lit from a window at the upper left."""
    r = random.Random(3)
    s = field(w, h)
    # light: parallel cuts falling from the upper left, thinner and sparser the farther they get
    for row_ in range(9):
        for col in range(8):
            x = 14 + col*34 + (row_ % 2)*17 + r.uniform(-4, 4)
            y = 14 + row_*14 + r.uniform(-2, 2) + col*2
            far = math.hypot(x, y*1.4) / 270
            if far > .92 or y > 118 or x > w-30 or (86 < x+12 < 214 and y+10 > 56):
                continue
            ln = 24*(1-far) + 7
            s += gouge(x, y, x+ln, y+ln*.42, 6*(1-far) + 1.2)
    # shelf, solid brackets, its shadow
    s += path(f'M22 136Q132 132 244 135L243 147Q130 145 23 148Z', PAPER)
    s += path('M48 151h30L48 176Z', PAPER) + path('M216 150h-30l30 25Z', PAPER)
    s += gouge(196, 158, 92, 160, 3) + gouge(176, 168, 112, 169, 2.4)
    # chamberstick: handle, dish, unlit candle with a bent wick
    s += stroke('M176 122c20-18 44-12 41 3-2 11-18 15-33 10', 8, PAPER)
    s += f'<ellipse cx="150" cy="127" rx="42" ry="10" fill="{PAPER}" stroke="{INK}" stroke-width="3"/>'
    s += f'<ellipse cx="150" cy="124" rx="30" ry="4.5" fill="none" stroke="{INK}" stroke-width="2.5"/>'
    s += path('M133 76Q134 70 150 70T167 76L166 124Q150 130 134 124Z', PAPER, f'stroke="{INK}" stroke-width="3"')
    s += stroke('M135 77Q150 84 165 77', 2.5) + stroke('M141 81v13a4 4 0 008 0v-11', 2.5)
    s += gouge(160, 122, 159, 88, 7, INK, 2)
    s += stroke('M150 71c0-6-1-10 6-14', 3.5, PAPER)
    # a bookmark ribbon left hanging over the edge
    s += path('M94 132h13l1 40-7-7-7 7Z', PAPER, f'stroke="{INK}" stroke-width="3"')
    return svg(w, h, s, f'0 0 {w} {h}')

# ---------------------------------------------------------------- QR (sample pattern, not decodable)
def qr(px=9, n=29, seed=4827):
    r = random.Random(seed)
    g = [[r.random() < .47 for _ in range(n)] for _ in range(n)]
    def put(x, y, v):
        if 0 <= x < n and 0 <= y < n:
            g[y][x] = v
    for ox, oy in ((0, 0), (n-7, 0), (0, n-7)):            # finders with their white margin
        for y in range(-1, 8):
            for x in range(-1, 8):
                d = max(abs(x-3), abs(y-3))
                put(ox+x, oy+y, d in (0, 1, 3))
    for i in range(8, n-8):                                # timing
        put(i, 6, i % 2 == 0); put(6, i, i % 2 == 0)
    for y in range(-2, 3):                                 # alignment
        for x in range(-2, 3):
            put(n-7+x, n-7+y, max(abs(x), abs(y)) != 1)
    d = ''.join(f'M{x*px} {y*px}h{px}v{px}h-{px}z' for y in range(n) for x in range(n) if g[y][x])
    return svg(n*px, n*px, path(d))

# ---------------------------------------------------------------- screens
def welcome():
    # the swipe-down handle: drawn here, once, and on no other screen
    b = box(272, 8, 56, 5, style=f'background:{INK}')
    b += center('Swipe down from the top for light, Wi-Fi and Exit to Kindle.', 20, 15, color=SOFT, lh=20)
    b += box(M, 56, CW, 392, welcome_art())
    b += box(M, 476, CW, 48, text('Welcome to KandleOS', 40, SERIF, 500, italic=True, lh=48))
    b += box(M, 536, CW, 84, text('A quiet place to read. Your own books, one tap from the page. '
                                  'Nothing is written to Amazon&#8217;s system.', 19, SERIF, lh=28))
    b += rule(M, 660, CW)
    b += box(M, 676, CW, 22, text('Step 1 of 3', 17, SANS, 600, lh=22))
    b += box(M, 720, CW, 56, row([key('Exit to Kindle', 244, 56, size=19),
                                  key('Next', 244, 56, 'Setup2.dc.html', True, size=19)], 16))
    return shell('KandleOS Welcome', b)

def add_books(title='Add books', back='Library', href='Library.dc.html', resume=True, page='Add books'):
    """The QR screen. Back is named for where you came from; the title for the task."""
    b = screen_head(title, back, href, resume)
    b += center('Point your phone&#8217;s camera at this code.', 92, 19, SERIF, lh=28)
    b += box(170, 144, 261, 261, qr())
    b += rule(M, 444, CW)
    b += center('Or type this address on your phone', 468, 17, weight=600, lh=22)
    b += center('192.168.1.24:8765', 500, 36, SANS, 600, lh=44)
    b += center('Then enter this code', 572, 17, weight=600, lh=22)
    b += center('4827', 602, 56, SANS, 600, lh=68, style='letter-spacing:14px;padding-left:14px')
    b += rule(M, 700, CW)
    b += footnote(M, 716, CW, 'Use the same Wi-Fi on both, and only one you trust: the phone page is not encrypted. '
                              'It takes books, an AI key and a lockscreen photo, and closes when you leave this screen.', 3)
    return shell(f'KandleOS {page}', b)

def add_books_settings():
    return add_books(back='Settings', href='Settings.dc.html', page='Add books, from Settings')

def add_books_setup():
    return add_books(back='Setup', href='Setup3.dc.html', resume=False, page='Add books, from setup')

def send_photo():
    return add_books('Send a photo', 'Lockscreen', 'LockPicker.dc.html', page='Send a photo')

def phone_key():
    return add_books('Add your key', 'AI key', 'AIKey.dc.html', page='Add your key')

def phone_key_page():
    return add_books('Add your key', 'Page', 'Reader.dc.html', False, 'Add your key, from the page')

def empty():
    b = tabs('Library', resume=False)
    b += box(168, 144, 264, 184, shelf_art())
    b += center('No books yet', 360, 30, SERIF, 500, italic=True, lh=48)
    b += box(96, 420, 408, 56, text('Send them from your phone.<br>EPUB, PDF, MOBI, FB2 and CBZ all open.',
                                    19, SERIF, lh=28, style='text-align:center'))
    b += box(144, 508, 312, 56, key('Add books', 312, 56, 'AddBooks.dc.html', True, lead='add', size=19))
    b += rule(M, 716, CW)
    b += footnote(M, 732, CW, 'Books bought from Amazon are locked to Amazon&#8217;s reader and do not open here.')
    return shell('KandleOS Library, empty', b)

def mini_candle(w=132, h=140):
    """The Quote screen's mark, cut from the same parts as the lock print: rays, flame, rim, drip."""
    cx, top, base = 66, 92, 138          # drawn on 132x140, scaled to w x h
    s = ''
    fy = 58
    for i in range(17):
        a = math.radians(-120 + 15*i)
        r0, r1 = 30, 52 if i % 2 == 0 else 43
        if abs(a) > math.radians(108) and i % 2:
            continue
        s += gouge(cx + r0*math.sin(a), fy - r0*math.cos(a), cx + r1*math.sin(a), fy - r1*math.cos(a), 5, INK)
    s += path(f'M{cx-21} {top}C{cx-18} {top-5} {cx+18} {top-5} {cx+21} {top}L{cx+20} {base}Q{cx} {base+4} {cx-20} {base}Z',
              PAPER, f'stroke="{INK}" stroke-width="3.5"')
    s += stroke(f'M{cx-19} {top+1}Q{cx} {top+9} {cx+19} {top+1}', 2.5)
    s += stroke(f'M{cx-13} {top+6}v15a3.500 3.500 0 007 0v-13', 2.5)
    s += gouge(cx+13, base-1, cx+12, top+10, 8, INK, 1.5) + gouge(cx+4, base-1, cx+4, top+26, 3.5, INK)
    s += flame(cx+1, top-13, 44, INK, PAPER)
    s += stroke(f'M{cx} {top}c0-5-1-8 1-13', 3.5)
    return svg(w, h, s, '0 0 132 140')

# thumbnails: 138x184 miniatures of each real layout. Nothing below y 172.
def _bars(y, widths, color=INK, h=5, gap=11, cx=69):
    return ''.join(f'<rect x="{cx-wd/2:.1f}" y="{y+i*gap}" width="{wd}" height="{h}" fill="{color}"/>'
                   for i, wd in enumerate(widths))

def _words():
    return _bars(142, (66,), h=8) + _bars(156, (48, 30))

def thumb(kind):
    if kind == 'Candle':
        inner = f'<g transform="translate(9 9)">{candle(.60, 120, 125)}</g>' + _words()
    elif kind == 'Cover':
        inner = f'<g transform="translate(27 9)">{cover("moby", 84, titled=False)}</g>' + _words()
    elif kind == 'Quote':
        inner = f'<g transform="translate(43 8)">{mini_candle(52, 55)}</g>'
        for i, (a, b_) in enumerate(((22, 116), (16, 122), (24, 114), (18, 118), (40, 98))):
            inner += gouge(a, 72 + i*13, b_, 71 + i*13, 5, INK, 1)
        inner += _words()
    elif kind == 'Photo':
        art = path('M0 0H120V125H0Z')
        art += f'<circle cx="84" cy="34" r="13" fill="{PAPER}"/>'
        art += path('M0 84L34 50l24 26 22-18 40 34v5Q60 90 0 98Z', PAPER)
        for i, (y, wd) in enumerate(((104, 3.6), (112, 3), (119, 2.4))):
            for x in range(6 + i*9, 100, 34):
                art += gouge(x, y, x+24, y-2, wd, PAPER, -3)
        for x, y, x2 in ((12, 20, 40), (24, 30, 46), (100, 56, 116)):
            art += gouge(x, y, x2, y, 2.6)
        inner = f'<g transform="translate(9 9)">{art}</g>' + _words()
    else:
        inner = _bars(62, (90,), h=11) + _bars(81, (62,)) + _bars(98, (24,), h=1.5) + _bars(110, (36,), h=6)
    return svg(138, 184, inner)

def style_tile(name, on=False):
    """Lockscreen choice: thumbnail and name. Selected = 4 border, bold underlined name (as theme tiles)."""
    frame = (f'<span style="display:block;position:relative;width:138px;height:184px">{thumb(name)}'
             f'<span style="position:absolute;left:0;top:0;width:138px;height:184px;box-sizing:border-box;'
             f'border:{4 if on else 1.5}px solid {INK};border-radius:6px"></span></span>')
    label = (f'<span style="font-family:{SANS};font-size:17px;line-height:22px;font-weight:{700 if on else 400};'
             f'text-decoration:{"underline" if on else "none"};text-underline-offset:4px;text-decoration-thickness:2px">{name}</span>')
    return control(frame + label, f'display:flex;flex-direction:column;align-items:center;gap:6px;width:138px;height:212px;color:{INK};',
                   label=f'{name} lockscreen' + (', selected' if on else ''), attrs=f'aria-pressed="{"true" if on else "false"}"')

def lock_picker():
    b = screen_head('Lockscreen', 'Settings', 'Settings.dc.html', True)
    note = column([text('The candle is as tall as what is left of your book.', 17, SERIF, italic=True, lh=24, color=SOFT),
                   key('Send a photo', 138, 48, 'SendPhoto.dc.html')], 16,
                  'width:138px;height:184px;justify-content:center')
    tiles = [style_tile(n, n == 'Candle') for n in ('Candle', 'Cover', 'Quote', 'Photo', 'Plain')] + [note]
    b += box(M, 88, CW, 440, grid(tiles, 3, 138, 45, 16))
    b += rule(M, 544, CW)
    b += box(M, 545, CW, 180, column([switch_row(n, True, h=60) for n in ('Title and author', 'Progress', 'If found line')]))
    b += footnote(M, 740, CW, 'Change the &#8220;if found&#8221; words on your phone, from the same page as photos.')
    return shell('KandleOS Lockscreen style', b)

def lock_cover():
    title, author, _ = COVERS['crime']    # a Cyrillic sample with a two-line title, unread
    b = box(108, 24, 384, 576, cover('crime', 384, titled=False))
    return shell('KandleOS Lockscreen, cover', b + lock_words(1.0, title, author))

def lock_quote():
    mark = '<span style="margin-left:-0.45em">&#8220;</span>'
    quote = text(mark + PICKED + '&#8221;', 34, SERIF, italic=True, lh=50,
                 style='text-align:center;text-wrap:balance;' + clamp(7))
    where = text(SAMPLE['chapter'], 17, color=SOFT, lh=22, style='text-align:center')
    group = column([f'<div style="display:flex;justify-content:center">{mini_candle()}</div>', quote, where], 20)
    b = box(M, 24, CW, 560, group, 'display:flex;flex-direction:column;justify-content:center')
    b += rule(276, 596, 48)
    return shell('KandleOS Lockscreen, quote', b + lock_words())

def lock_plain():
    words = (text(SAMPLE['title'], 40, SERIF, 500, italic=True, lh=46, style=clamp(2) + ';text-wrap:balance')
             + text(SAMPLE['author'], 20, SERIF, lh=26)
             + f'<div style="width:40px;height:1px;background:{INK};margin:20px auto"></div>'
             + text(SAMPLE['left_text'], 20, SANS, 600, lh=28))
    b = box(M, 200, CW, 320, words, 'display:flex;flex-direction:column;justify-content:center;text-align:center')
    return shell('KandleOS Lockscreen, plain', b + found())

def lock_low():
    return build.lock(0.03).replace('<title>KandleOS Lockscreen</title>', '<title>KandleOS Lockscreen, 3% left</title>')

# ---------------------------------------------------------------- themes
NIGHT_MAP = {INK: PAPER, PAPER: INK, SOFT: '#ccc', MID: '#aaa'}

def night():
    """Home under the Night theme: greys swapped in one pass; the printed cover stays a print."""
    html = build.main()
    kept = []
    def keep(m):
        kept.append(re.sub(f'stroke="{INK}" (stroke-width="[0-9.]+"/></svg>)', f'stroke="{PAPER}" \\1', m.group(0)))
        return f'@@{len(kept)-1}@@'
    head, body = html.split('</helmet>')
    body = re.sub(r'<svg [^>]*viewBox="0 0 150 225".*?</svg>', keep, body, flags=re.S)
    body, tail = body.split('<script type="text/x-dc"')
    body = re.sub(r'#(?:000|fff|333|555)(?![0-9a-f])', lambda m: NIGHT_MAP[m.group(0)], body)
    body = body.replace(f'font-family: {SERIF}">', f'font-family: {SERIF}; font-weight: {THEMES["night"]["weight"]}">', 1)
    body = body.replace('font-weight:400', 'font-weight:500')
    body = re.sub(r'@@(\d+)@@', lambda m: kept[int(m.group(1))], body)
    return (head.replace('<title>KandleOS Home', '<title>KandleOS Home, Night') + '</helmet>' + body
            + '<script type="text/x-dc"' + tail)

# Gutenberg 2701, chapter 58: the words just before TIGRESS (Modern sets more on a page)
BEFORE = ('so the sea dashes even the mightiest whales against the rocks, and leaves them there side by side with the '
          'split wrecks of ships. ')

def modern():
    """The reading page in theme Modern: Commissioner 400 20/32, same origin and 22 lines."""
    t = THEMES['modern']
    st = (f'font-family:{t["face"]};font-weight:{t["weight"]};font-size:{t["size"]}px;line-height:{t["lh"]}px;'
          f'text-align:justify;hyphens:auto;-webkit-hyphens:auto;hyphenate-limit-chars:7 3 3;'
          f'-webkit-hyphenate-limit-before:3;-webkit-hyphenate-limit-after:3;font-variant-numeric:lining-nums;overflow:hidden')
    b = box(M, PAGE_TOP, CW, 22 * t['lh'], hyphenate(paragraphs([BEFORE + PAGE[0]] + PAGE[1:])), st)
    b += box(M, 764, CW, 20, f'<span>{SAMPLE["title"]}</span><span>{SAMPLE["page"]}</span>',
             f'display:flex;justify-content:space-between;font-family:{SANS};font-size:15px;line-height:20px;color:{SOFT}')
    return shell('KandleOS Reader, Modern', b)

# ---------------------------------------------------------------- phone page (390x844)
def phone_shell(title, body):
    html = shell(title, '@@BODY@@')
    html = html.replace('width: 600px; height: 800px', 'width: 390px; height: 844px')
    html = html.replace('"width":600,"height":800', '"width":390,"height":844')
    return html.replace('@@BODY@@', body)

def phone():
    P, PW = 24, 342
    def head(s, y):
        return box(P, y, PW, 28, text(s, 22, SERIF, 500, italic=True, lh=28))
    def note(s, y, lines=1):
        return box(P, y, PW, 20 * lines, text(s, 15, SANS, color=SOFT, lh=20))
    b = box(P, 16, PW, 40, text('KandleOS', 30, SERIF, 500, italic=True, lh=40))
    b += box(P, 58, PW, 22, text('Connected to your Kindle', 17, lh=22))
    b += rule(P, 92, PW)
    b += head('Send books', 108)
    b += box(P, 144, PW, 56, key('Choose books', PW, 56, primary=True, lead='add', size=19))
    b += note('EPUB, PDF, MOBI, FB2 and CBZ.', 208)
    b += rule(P, 238, PW)
    sent = (f'<div style="display:flex;justify-content:space-between;gap:12px;font-size:17px;line-height:24px">'
            f'<span style="font-family:{SERIF};{ELLIPSIS}">Анна Каренина.epub</span>'
            f'<span style="font-family:{SANS};white-space:nowrap">On your Kindle</span></div>')
    b += box(P, 249, PW, 24, sent)
    b += rule(P, 284, PW)
    b += head('AI key', 296)
    b += box(P, 330, PW, 48, key('Claude', PW, 48, trail='choose', aria='AI service: Claude'))
    field_ = (f'<input type="password" aria-label="AI key" placeholder="Paste your key here" autocomplete="off" '
              f'style="display:block;width:{PW}px;height:52px;margin:0;box-sizing:border-box;padding:0 14px;'
              f'border:1.5px solid {INK};border-radius:6px;background:{PAPER};color:{INK};font-family:{SANS};font-size:17px">')
    b += box(P, 386, PW, 52, field_)
    b += box(P, 446, PW, 48, key('Save key', PW, 48))
    b += note('This page is not encrypted. Paste a key only on Wi&#8209;Fi you trust. It is stored only on your Kindle.', 500, 3)
    b += rule(P, 568, PW)
    b += head('Lockscreen', 578)
    b += box(P, 610, PW, 48, key('Choose a photo', PW, 48))
    b += note('It will be shown in greys.', 664)
    words = (f'<input type="text" aria-label="If found line" value="{SAMPLE["found"]}" '
             f'style="display:block;width:{PW}px;height:48px;margin:0;box-sizing:border-box;padding:0 12px;'
             f'border:1.5px solid {INK};border-radius:6px;background:{PAPER};color:{INK};font-family:{SANS};font-size:15px">')
    b += box(P, 694, PW, 20, text('If found line', 15, SANS, 600, lh=20))
    b += box(P, 718, PW, 48, words)
    b += box(P, 778, PW, 48, key('Save line', PW, 48))
    return phone_shell('KandleOS on your phone', b)

SCREENS = {'Welcome': welcome, 'AddBooks': add_books, 'AddBooksSettings': add_books_settings,
           'AddBooksSetup': add_books_setup, 'SendPhoto': send_photo, 'PhoneKey': phone_key,
           'PhoneKeyPage': phone_key_page, 'Empty': empty, 'LockPicker': lock_picker,
           'LockCover': lock_cover, 'LockQuote': lock_quote, 'LockPlain': lock_plain, 'LockLow': lock_low,
           'Night': night, 'Modern': modern, 'Phone': phone}

if __name__ == '__main__':
    for name in (sys.argv[1:] or SCREENS):
        if name in CANVAS_WINS:
            continue
        with open(os.path.join(DESIGN, 'project', name + '.dc.html'), 'w') as f:
            f.write(SCREENS[name]())
