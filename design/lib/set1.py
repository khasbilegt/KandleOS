#!/usr/bin/env python3
"""Set "controls and AI": Quick, Type, Contents, Search, Define, Ask, Waiting, NoWifi.

Usage: python3 -B design/lib/set1.py [Name ...]. Builds on kandle.py and build.py; edits neither.
"""
import os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path[:0] = [HERE, ROOT]
from kandle import *
import build

# ---------------------------------------------------------------- icons (28 grid)
for _n, _d in {
    'minus':   lambda c: stroke('M6 14h16', 2.6, c),
    'wifi':    lambda c: stroke('M3 11c6-6 16-6 22 0M7.500 16c4-4 9-4 13 0', 2.4, c) + f'<circle cx="14" cy="21.500" r="2.600" fill="{c}"/>',
    'plane':   lambda c: path('M14 2c1.300 0 2 1.500 2 3v6l10 6v3l-10-3v5l3 2.500V27l-5-1.500L9 27v-2.500l3-2.500v-5L2 20v-3l10-6V5c0-1.500.7-3 2-3Z', c),
    'sleep':   lambda c: stroke('M23 17.500A10 10 0 1110.500 5a8.500 8.500 0 0012.500 12.500Z', 2.4, c),
    'leave':   lambda c: stroke('M12 5H5v18h7M11 14h13M19 8l6 6-6 6', 2.4, c),
    'battery': lambda c: stroke('M3 8h19v12H3Z', 2.2, c) + path('M6 11h10v6H6ZM23.500 11.500h2.500v5h-2.500Z', c),
}.items():
    register_icon(_n, _d)

def slider(w, value, top, label, h=48):
    """Scrubber drawing for a setting: fills left to right, knob r11, no ticks, no percent."""
    mid = h / 2
    px = 12 + (w - 24) * value / top
    s = (f'<rect x="12" y="{mid-0.5}" width="{w-24}" height="1" fill="{INK}"/>'
         f'<rect x="12" y="{mid-3}" width="{px-12:.1f}" height="6" fill="{INK}"/>'
         f'<circle cx="{px:.1f}" cy="{mid}" r="11" fill="{PAPER}" stroke="{INK}" stroke-width="3"/>')
    inp = (f'<input type="range" min="0" max="{top}" value="{value}" aria-label="{label}" '
           f'style="position:absolute;left:0;top:0;width:{w}px;height:{h}px;margin:0;padding:0;-webkit-appearance:none;'
           f'appearance:none;background:transparent;border:0;outline:0;color:transparent;clip-path:inset(50%)">')
    return f'<div style="position:relative;width:{w}px;height:{h}px;flex:none">{svg(w, h, s)}{inp}</div>'

def chooser(label, cells, on, w=392, h=56):
    """Label and a choice bar."""
    return row([text(label, 17, SANS, 600, lh=h, style='width:112px;white-space:nowrap'), choice_bar(cells, on, w, h, label)], 0)

# ---------------------------------------------------------------- Quick
def quick():
    def level(label, value, top, y):
        head = row([text(label, 17, SANS, 600, lh=22), text(f'{value} of {top}', 17, SANS, lh=22)],
                   16, 'justify-content:space-between')
        line = row([key('', 56, lead='minus', aria=f'{label} down'), slider(360, value, top, label),
                    key('', 56, lead='add', aria=f'{label} up')], 16)
        return box(M, y, CW, 22, head) + box(M, y + 28, CW, 48, line)
    clock = row([text('21:47', 30, SERIF, 500, lh=48),
                 text('Wednesday 23 December', 17, lh=48, style='flex:1'),
                 row([icon('battery', 26), text('Battery 76%', 17, lh=48)], 8, 'align-items:center')],
                16, 'align-items:center')
    b = box(0, 0, W, 523, style=f'background:{PAPER};border-bottom:3px solid {INK}')
    b += box(M, 16, CW, 48, clock) + rule(M, 76, CW)
    b += level('Light', 14, 24, 92) + level('Warmth', 8, 24, 182)
    b += rule(M, 276, CW)
    b += box(M, 292, CW, 56, row([key('Wi-Fi: On', 244, 56, lead='wifi', size=19),
                                  key('Airplane mode: Off', 244, 56, lead='plane', size=19)], 16))
    b += box(M, 364, CW, 56, key('Sleep', 504, 56, 'Lock.dc.html', lead='sleep', size=19))
    b += rule(M, 436, CW)
    b += sheet_ends(520, key('Exit to Kindle', 244, 56, lead='leave', size=19),
                    key('Close', 244, 56, 'Main.dc.html', True, size=19))
    home = build.main().replace('<title>KandleOS Home</title>', '<title>KandleOS Quick panel</title>')
    return home.replace('\n</div></x-dc>', b + '\n</div></x-dc>')

# ---------------------------------------------------------------- Type
def type_panel():
    y = line_y(12) + 3                               # 431
    sizes = [(f'A', f'Text size {i+1} of 5', f'font-family:{SERIF};font-size:{s}px;line-height:32px')
             for i, s in enumerate((15, 19, 23, 27, 32))]
    fonts = [('Piazzolla', None, f'font-family:{SERIF};font-size:18px'),
             ('Commissioner', None, f'font-family:{SANS};font-size:17px'),
             ('Book&#8217;s own', None, f'font-family:{SANS};font-size:17px')]
    words = lambda *ws: [(w, None, f'font-family:{SANS};font-size:17px') for w in ws]
    rows = column([chooser('Size', sizes, 2), chooser('Font', fonts, 0),
                   chooser('Line spacing', words('Tight', 'Normal', 'Open'), 1),
                   chooser('Margins', words('Narrow', 'Normal', 'Wide'), 1)], 12)
    b = sample_page()
    b += box(0, y - 3, W, H - y + 3, style=f'background:{PAPER}') + rule(0, y, W, 2)
    b += box(M, y + 15, CW, 260, rows)
    b += box(M, 724, CW, 56, key('Done', CW, 56, 'Reader.dc.html', True, size=19))
    return shell('KandleOS Type', b)

# ---------------------------------------------------------------- Contents
CHAPTERS = (   # Gutenberg 2701 titles; page numbers are samples
    (51, 'The Spirit-Spout', 161), (52, 'The Albatross', 169), (53, 'The Gam', 173),
    (54, 'The Town-Ho&#8217;s Story', 181), (55, 'Of the Monstrous Pictures of Whales', 223),
    (56, ('Of the Less Erroneous Pictures of Whales, and', 'the True Pictures of Whaling Scenes'), 233),
    (57, ('Of Whales in Paint; in Teeth; in Wood;', 'in Sheet-Iron; in Stone; in Mountains;', 'in Stars'), 240),
    (58, 'Brit', 245), (59, 'Squid', 251), (60, 'The Line', 256))

def chapter_row(n, title, pg, current=False):
    """One line 56 high. A long title is a pair (two lines, 80 high): leader and page sit on the last."""
    lines = title if isinstance(title, tuple) else (title,)
    h = 56 + 24 * (len(lines) - 1)
    wt = 700 if current else 400
    bar = (f'<span style="position:absolute;left:-16px;top:12px;width:6px;height:{h-24}px;background:{INK}"></span>') if current else ''
    here = (f'<span style="font-family:{SERIF};font-style:italic;font-size:17px;white-space:nowrap;margin-left:12px">'
            'You are here</span>') if current else ''
    face = f'font-family:{SERIF};font-size:21px;line-height:28px;font-weight:{wt};white-space:nowrap'
    last = (f'<span style="display:flex;align-items:center;height:28px"><span style="{face}">{lines[-1]}</span>{here}'
            f'<span style="flex:1;min-width:0;margin:0 10px;border-bottom:2px dotted {MID};height:0;position:relative;top:5px"></span>'
            f'<span style="font-family:{SANS};font-size:17px;font-weight:{wt}">{pg}</span>'
            f'<span style="display:flex;margin-left:8px;margin-right:-5px">{chevron(20)}</span></span>')
    first = ''.join(f'<span style="display:block;{face}">{l}</span>' for l in lines[:-1])
    inner = (bar + f'<span style="width:40px;flex:none;font-family:{SANS};font-size:17px;line-height:28px;font-weight:{wt};'
             f'align-self:flex-start;padding-top:{(h - 28*len(lines))//2}px">{n}</span>'
             f'<span style="display:block;flex:1;min-width:0">{first}{last}</span>')
    return control(inner, f'position:relative;width:{CW}px;height:{h}px;flex:none;display:flex;align-items:center;color:{INK};',
                   'Reader.dc.html', None, 'aria-current="location"' if current else '')

def contents():
    b = screen_head('Contents')
    b += box(M, 84, CW, 624, column([chapter_row(n, t, p, n == 58) for n, t, p in CHAPTERS]))
    b += rule(M, 720, CW) + box(M, 732, CW, 48, pager(6, 14))
    return shell('KandleOS Contents', b)

# ---------------------------------------------------------------- Search
HITS = (   # "brit", whole word, any case: 9 in Gutenberg 2701. Results 5 to 8, copied exactly. Pages are samples.
    ('Chapter 58, Brit', 246, '&#8230;caused by the vast drifts of ', ' continually floating in those latitudes, where the Right Whale&#8230;'),
    ('Chapter 58, Brit', 246, '&#8230;the sound they made as they parted the ', ' which at all reminded one of mowers.'),
    ('Chapter 59, Squid', 251, 'Slowly wading through the meadows of ', ', the Pequod still held on her way north-eastward&#8230;'),
    ('Chapter 73, Stubb and Flask kill a Right Whale', 309, '&#8230;by its occasional patches of yellow ', ', gave unusual tokens of the vicinity of Right Whales&#8230;'))

def search():
    b = screen_head('Search')
    field = text_field('brit', 'Search in this book', 440, lead='search')
    b += box(M, 88, CW, 56, row([field, key('', 48, 56, lead='close', aria='Clear search')], 16))
    b += box(M, 160, CW, 22, text('9 results in Moby-Dick', 17, SANS, 600, lh=22))
    b += box(M, 193, CW, 528, column([hit(*h) for h in HITS]))
    b += box(M, 732, CW, 48, pager(2, 3))
    return shell('KandleOS Search', b)

# ---------------------------------------------------------------- Define
def define():
    edge = line_y(11)                                # 396
    senses = ('Of or pertaining to an island; of the nature, or possessing the characteristics, of an island; as, an insular climate, fauna, etc.',
              'Of or pertaining to the people of an island; narrow; circumscribed; illiberal; contracted; as, insular habits, opinions, or prejudices.')
    body = column([f'<div style="display:flex;gap:12px;font-family:{SERIF};font-size:19px;line-height:28px">'
                   f'<span style="width:16px;flex:none;font-variant-numeric:lining-nums">{i}</span><span>{s}</span></div>'
                   for i, s in enumerate(senses, 1)], 10)
    head = row([text('insular', 30, SERIF, 500, italic=True, lh=48), text('adjective', 19, SERIF, italic=True, color=SOFT, lh=48)],
               16, 'align-items:baseline')
    inner = (box(M, 16, CW, 48, head) + box(M, 80, CW, 218, body)
             + box(M, edge - 72 - 40, CW, 20, text('Webster&#8217;s Dictionary, 1913', 15, SANS, color=SOFT, lh=20))
             + sheet_ends(edge, key('Explain', 244, 56, 'Explain.dc.html', lead='explain', size=19),
                          key('Close', 244, 56, 'Reader.dc.html', True, size=19)))
    return shell('KandleOS Define', sample_page('insular') + top_sheet(inner, edge))

# ---------------------------------------------------------------- Ask
QUESTION = 'Is Tahiti a real place here?'

def ask():
    asks = column([followup(q) for q in build.ASKS], 0, f'border-top:1px solid {INK}')
    inner = (box(M, 218, CW, 48, row([text('Ask', 30, SERIF, 500, italic=True, lh=48), key('Cancel', 108, href='Select.dc.html')],
                                     16, 'justify-content:space-between'))
             + quoted(274, PICKED)
             + box(M, 336, CW, 20, text('Claude. Uses nothing past this page.', 15, SANS, color=SOFT, lh=20))
             + box(M, 364, CW, 103, asks)
             + box(M, 480, CW, 56, text_field(QUESTION, 'Your question', caret=245)))
    return shell('KandleOS Ask', sample_page(PICKED) + keyboard_sheet(5, inner, 'Ask', 'Waiting.dc.html'))

# ---------------------------------------------------------------- AI states (Waiting keeps the Explain frame)
def waiting():
    edge = SHEET_EDGE
    status = column([text('Asking Claude', 19, SERIF, italic=True, lh=28),
                     text('Claude. Uses nothing past this page.', 15, SANS, color=SOFT, lh=20)], 12)
    inner = (sheet_head('Ask')
             + box(M, 76, CW, 28, text(QUESTION, 19, SERIF, italic=True, lh=28))
             + rule(M, 116, CW)
             + box(M, 130, CW, 60, status)
             + sheet_ends(edge, key('Save as note', 244, 56, lead='note', size=19, disabled=True),
                          key('Cancel', 244, 56, 'Select.dc.html', True, size=19)))
    return shell('KandleOS Waiting', sample_page(PICKED) + top_sheet(inner, edge))

def no_wifi():
    edge = line_y(6)                                 # 236: only as tall as one sentence and the keys
    inner = (sheet_head('Explain')
             + box(M, 76, CW, 28, text('Wi-Fi is off, so Claude cannot be asked.', 19, SERIF, lh=28))
             + sheet_ends(edge, key('Turn on Wi-Fi', 244, 56, 'Explain.dc.html', lead='wifi', size=19),
                          key('Close', 244, 56, 'Reader.dc.html', True, size=19)))
    return shell('KandleOS No Wi-Fi', sample_page(PICKED) + top_sheet(inner, edge))

SCREENS = {'Quick': quick, 'Type': type_panel, 'Contents': contents, 'Search': search, 'Define': define,
           'Ask': ask, 'Waiting': waiting, 'NoWifi': no_wifi}

if __name__ == '__main__':
    for name in (sys.argv[1:] or SCREENS):
        if name in CANVAS_WINS:
            continue
        with open(os.path.join(ROOT, 'project', name + '.dc.html'), 'w') as f:
            f.write(SCREENS[name]())
