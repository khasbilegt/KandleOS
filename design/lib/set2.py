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
    b += box(M, 56, CW, 392, picture('welcome', 504))
    b += box(M, 476, CW, 48, text('Welcome to KandleOS', 40, SERIF, 500, italic=True, lh=48))
    b += box(M, 536, CW, 84, text('A quiet place to read. Your own books, one tap from the page. '
                                  'Nothing is written to Amazon&#8217;s system.', 19, SERIF, lh=28))
    b += rule(M, 660, CW)
    b += box(M, 676, CW, 22, text('Step 1 of 3', 17, SANS, 600, lh=22))
    b += box(M, 720, CW, 56, row([key('Exit to Kindle', 244, 56, size=19),
                                  key('Next', 244, 56, 'Setup2.dc.html', True, size=19)], 16))
    return shell('KandleOS Welcome', b)

def add_books(title='Add books', back='Library', href='Library.dc.html', page='Add books'):
    """The QR screen. Back is named for where you came from; the title for the task."""
    b = screen_head(title, back, href)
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
    return add_books(back='Setup', href='Setup3.dc.html', page='Add books, from setup')

def send_photo():
    return add_books('Send a photo', 'Lockscreen', 'LockPicker.dc.html', page='Send a photo')

def phone_key():
    return add_books('Add your key', 'AI key', 'AddKey.dc.html', page='Add your key')

def phone_key_page():
    return add_books('Add your key', 'Page', 'Reader.dc.html', 'Add your key, from the page')

def empty():
    b = tabs('Library')
    b += box(168, 144, 264, 184, picture('empty', 264))
    b += center('No books yet', 360, 30, SERIF, 500, italic=True, lh=48)
    b += box(96, 420, 408, 56, text('Send them from your phone.<br>EPUB, PDF, MOBI, FB2 and CBZ all open.',
                                    19, SERIF, lh=28, style='text-align:center'))
    b += box(144, 508, 312, 56, key('Add books', 312, 56, 'AddBooks.dc.html', True, lead='add', size=19))
    b += rule(M, 716, CW)
    b += footnote(M, 732, CW, 'Books bought from Amazon are locked to Amazon&#8217;s reader and do not open here.')
    return shell('KandleOS Library, empty', b)

def thumb(kind):
    return picture('lock_' + kind.lower(), 138)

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
    b = screen_head('Lockscreen', 'Settings', 'Settings.dc.html')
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
    title, author, _ = COVERS['guide']    # a two-line title, unread
    b = box(108, 24, 384, 576, cover('guide', 384, titled=False))
    return shell('KandleOS Lockscreen, cover', b + lock_words(1.0, title, author))

def lock_quote():
    mark = '<span style="margin-left:-0.45em">&#8220;</span>'
    quote = text(mark + PICKED + '&#8221;', 34, SERIF, italic=True, lh=50,
                 style='text-align:center;text-wrap:balance;' + clamp(7))
    where = text(SAMPLE['chapter'], 17, color=SOFT, lh=22, style='text-align:center')
    group = column([f'<div style="display:flex;justify-content:center">{picture('quote_mark', 100)}</div>', quote, where], 20)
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

# The words just before RIDGES (Modern sets more on a page)
BEFORE = ('and what the desert covers it does not always give back, and never in the place where it was left by those who '
          'lost it. ')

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
