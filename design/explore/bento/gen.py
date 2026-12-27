#!/usr/bin/env python3
"""KandleOS "Bento": a box of compartments.

Usage: python3 -B gen.py [SHOT_TOOL [Name ...]]
       python3 -B gen.py --stress SHOT_TOOL OUT_DIR     (long title, author and chapter)
One rule: a black frame is a control, a cover is its book, solid black is the next step.
Everything else (grey or bare) is only read.
"""
import os, re, subprocess, sys
from html.parser import HTMLParser

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, '..', '..', 'lib'))
import kandle as k

# ------------------------------------------------------------- the current book (the stress test swaps these)
NOW = dict(k.SAMPLE)

def long_title(s):
    return len(s) > 14 or max(map(len, s.split())) > 10

# ------------------------------------------------------------- tokens
K, G, P = k.INK, '#ddd', k.PAPER          # ink, read ground, paper
M, GAP, FR, PAD = 16, 8, 2, 16            # margin, gap, frame, inner padding
TAB_Y, TAB_H = 720, 64
UI = "'Onest', sans-serif"
BOOK = k.SERIF                             # Piazzolla
k.FONTS = ('https://fonts.googleapis.com/css2?family=Onest:wght@400;500;600;700'
           '&amp;family=Piazzolla:ital,wght@0,400;0,500;0,600;0,700;1,400;1,500&amp;display=block')

def href(n):
    return f'Bento{n}.dc.html'

def t(s, size=17, weight=400, face=UI, color=None, italic=False, lh=None, style=''):
    it = 'font-style:italic;' if italic else ''
    col = f'color:{color};' if color else ''
    return (f'<span style="display:block;font-family:{face};font-size:{size}px;line-height:{lh or round(size*1.3)}px;'
            f'font-weight:{weight};font-variant-numeric:lining-nums;{col}{it}{style}">{s}</span>')

def tile(x, y, w, h, inner='', kind='tap', to=None, label=None, style='', attrs=''):
    """kind: tap (framed), go (black), book (a cover, no frame): controls. read (grey), bare: never."""
    base = (f'position:absolute;left:{x}px;top:{y}px;width:{w}px;height:{h}px;box-sizing:border-box;'
            f'overflow:hidden;display:flex;flex-direction:column;')
    if kind in ('read', 'bare'):
        fill = f'background:{G};' if kind == 'read' else ''
        return f'<div style="{base}{fill}{style}"{" " + attrs if attrs else ""}>{inner}</div>'
    face = {'go': f'background:{K};color:{P};border:{FR}px solid {K};',
            'tap': f'background:{P};color:{K};border:{FR}px solid {K};',
            'book': f'color:{K};border:0;'}[kind]
    html = k.control(f'{inner}', '', to, label, attrs)
    # position and face go last so they win over the control's own reset
    mark = 'border-radius:0;">' if to else 'text-align:left;">'
    assert mark in html
    return html.replace(mark, mark[:-2] + base + face + style + '">', 1)

CENTER = 'align-items:center;justify-content:center;'
def pad(x=PAD, y=12):
    return f'padding:{y}px {x}px;'

def plain(x, y, w, h, inner, style=''):
    return k.box(x, y, w, h, inner, style)

# ------------------------------------------------------------- icons (miter joints, no round ends)
def _s(d, c, w=2.4):
    return f'<path d="{d}" fill="none" stroke="{c}" stroke-width="{w}" stroke-linecap="square" stroke-linejoin="miter"/>'
k.register_icon('b-wifi', lambda c: _s('M3 11Q14 1 25 11M7.5 16Q14 10 20.5 16', c) + f'<path d="M11.5 20h5v5h-5Z" fill="{c}"/>')
k.register_icon('b-plane', lambda c: f'<path d="M12.5 2h3v9l10 6v3l-10-3v6l3.5 3v2l-5-1.500-5 1.500v-2l3.500-3v-6l-10 3v-3l10-6Z" fill="{c}"/>')
k.register_icon('b-sleep', lambda c: _s('M17 4C9 4 4 9 4 15s5 10 11 10c5 0 8-3 9-7-7 3-13-3-7-14Z', c, 2.2))
k.register_icon('b-restart', lambda c: _s('M22 9A10 10 0 1024 14', c) + _s('M23 3v7h-7', c))

k.register_icon('b-minus', lambda c: _s('M6 14h16', c, 2.6))

def ic(name, size=24, color=K):
    return k.icon(name, size, color)

def icon_label(name, label, color=K, size=17, gap=4, isize=24):
    return ic(name, isize, color) + t(label, size, 600, lh=size + 5, style=f'margin-top:{gap}px;white-space:nowrap')

# ------------------------------------------------------------- shared parts
def tabs(on):
    out = ''
    for i, (name, to) in enumerate((('Home', 'Main'), ('Library', 'Library'), ('Settings', 'Settings'))):
        here = name == on
        bar = f'<span aria-hidden="true" style="position:absolute;left:0;top:0;width:100%;height:8px;background:{K}"></span>' if here else ''
        out += tile(M + i * 192, TAB_Y, 184, TAB_H, bar + t(name, 19, 700 if here else 500), to=href(to),
                    style=CENTER, attrs='aria-current="page"' if here else '')
    return out

def resume(kind='go'):
    return tile(448, 16, 136, 56, t('Resume', 19, 700), kind, href('Reader'), style=CENTER)

def cover(kind, w, titled=False):
    return k.cover(kind, w, titled)

def cover_fill(kind, w, h):
    """A cover that fills a compartment exactly: the art is cropped evenly top and bottom."""
    vh = 150 * h / w
    top = (225 - vh) / 2
    art = k.COVERS[kind][2](False) + (f'<rect x="0.5" y="{top+0.5:.2f}" width="149" height="{vh-1:.2f}" '
                                      f'fill="none" stroke="{K}" stroke-width="1"/>')
    return k.svg(w, h, art, f'0 {top:.2f} 150 {vh:.2f}', 'overflow:hidden')

def plain_art(titled):
    """The no-cover fallback: type on a ruled card. It always prints the title, or it would be blank."""
    return (f'<rect width="150" height="225" fill="{P}"/><rect width="150" height="20" fill="{K}"/>'
            + k._t(14, 60, 'Walden', 28, anchor='start')
            + f'<rect x="14" y="174" width="122" height="2" fill="{K}"/>'
            + k._t(14, 196, 'Henry D.', 17, weight=400, anchor='start')
            + k._t(14, 214, 'Thoreau', 17, weight=400, anchor='start'))
k.register_cover('plain', 'Walden', 'Henry D. Thoreau', plain_art)

# ------------------------------------------------------------- Home
def home_tiles():
    long = long_title(NOW['title'])
    out = tile(16, 16, 280, 384, cover_fill('moby', 280, 384), 'book', href('Reader'), label=f'{NOW["title"]}, continue reading')
    out += tile(304, 16, 280, 184,
                t(NOW['title'], 30 if long else 40, 500, BOOK, italic=True, lh=34 if long else 46,
                  style=k.clamp(2) + ';overflow-wrap:anywhere;padding-bottom:2px;flex:none')
                + t(NOW['author'], 19, 400, BOOK, lh=26, style=k.ELLIPSIS + ';margin-top:4px;flex:none')
                + t(NOW['chapter'], 17, lh=22, style=k.clamp(2) + ';margin-top:12px;flex:none'),
                'read', style=pad(16, 10) + 'justify-content:center;')
    out += tile(304, 208, 280, 96,
                f'<span style="display:flex;align-items:baseline;gap:8px">{t("60%", 56, 600, lh=56, style="letter-spacing:-1px")}{t("left", 24, 600)}</span>'
                + t(NOW['hours'], 17, lh=22), 'read', style=pad(16, 8) + 'justify-content:center;')
    out += tile(304, 312, 280, 88, t('Continue reading', 24, 700), 'go', href('Reader'), style=CENTER)
    out += tile(16, 408, 568, 144,
                t('Where you stopped', 17, 600, lh=22)
                + t(f'&#8220;{k.PICKED}&#8221;', 19, 400, BOOK, italic=True, lh=28, style='margin-top:6px;' + k.clamp(3)),
                'read', style=pad(16, 16))
    out += plain(16, 564, 568, 24, t('Next', 19, 700, lh=24))
    for x, kind, status in ((16, 'secret', '25% left'), (304, 'pride', 'New')):
        name = k.COVERS[kind][0]
        words = (t(name, 19, 500, BOOK, lh=24, style=k.clamp(3)) + t(status, 17, 600, lh=22, style='margin-top:auto'))
        out += tile(x, 592, 280, 120,
                    f'<span style="display:flex;gap:16px;height:120px">{cover(kind, 80)}'
                    f'<span style="display:flex;flex-direction:column;flex:1;min-width:0;padding:2px 0">{words}</span></span>',
                    'book', href('Reader'), label=f'{name}, {status}')
    return out

def home():
    return home_tiles() + tabs('Home')

# ------------------------------------------------------------- Library
def library_head():
    out = ''
    for x, w, label in ((16, 136, 'All books'), (160, 184, 'Recent first')):
        out += tile(x, 16, w, 56,
                    f'<span style="display:flex;align-items:center;justify-content:space-between;gap:8px">{t(label, 17, 600, style="white-space:nowrap")}{ic("choose", 18)}</span>',
                    style=pad(10, 0) + 'justify-content:center;')
    return out + tile(352, 16, 88, 56, ic('search', 28), label='Search', style=CENTER) + resume()

def cell(x, y, kind, status):
    name = k.COVERS[kind][0]
    mid = 'width:136px;'
    return tile(x, y, 136, 276,
                cover(kind, 136) + t(name, 17, 500, BOOK, lh=22, style=mid + 'height:44px;margin-top:6px;' + k.clamp(2))
                + t(status, 17, 600, lh=22, style=mid),
                'book', href('Reader'), label=f'{name}, {status}')

def library():
    out = library_head()
    long = long_title(NOW['title'])
    words = (t(NOW['title'], 24 if long else 30, 500, BOOK, italic=True, lh=30 if long else 36,
               style=k.clamp(3) + ';overflow-wrap:anywhere;padding-bottom:2px;flex:none')
             + t(NOW['author'], 19, 400, BOOK, lh=25, style=k.clamp(2) + ';margin-top:4px;flex:none')
             + t(NOW['chapter'], 17, lh=22, style=k.clamp(2) + ';margin-top:12px;flex:none')
             + t('60% left', 24, 700, lh=30, style='margin-top:auto'))
    out += tile(16, 80, 424, 276,
                f'<span style="display:flex;gap:16px;height:276px">{cover("moby", 184)}'
                f'<span style="display:flex;flex-direction:column;flex:1;min-width:0;padding:0 0 2px">{words}</span></span>',
                'book', href('Reader'), label=f'{NOW["title"]}, 60% left')
    out += cell(448, 80, 'secret', '25% left')
    for i, (kind, status) in enumerate((('pride', 'New'), ('crime', 'New'), ('plain', '88% left'), ('anna', '97% left'))):
        out += cell(16 + i * 144, 364, kind, status)
    out += tile(16, 648, 280, 64, f'<span style="display:flex;align-items:center;gap:8px">{ic("add", 24)}{t("Add books", 19, 600)}</span>', style=CENTER)
    out += tile(304, 648, 88, 64, ic('back', 24, k.FAINT), label='Previous page', style=CENTER + f'border-color:{k.FAINT};', attrs='disabled="disabled"')
    out += tile(400, 648, 88, 64, t('1 of 3', 17, 600, style='white-space:nowrap'), 'bare', style=CENTER)
    out += tile(496, 648, 88, 64, ic('open', 24), label='Next page', style=CENTER)
    return out + tabs('Library')

def library_empty():
    out = tile(16, 16, 568, 56, t('Library', 30, 500, BOOK, italic=True, lh=40), 'bare', style='justify-content:center;')
    out += tile(16, 80, 568, 632,
                ic('add', 72) + t('Add books', 30, 500, BOOK, italic=True, lh=40, style='margin-top:24px')
                + t('Send them from your phone', 19, lh=26, style='margin-top:8px'),
                label='Add books from your phone', style=CENTER)
    return out + tabs('Library')

# ------------------------------------------------------------- Reader, Select, Explain
def overlay_ground(y, h):
    return k.box(0, y, k.W, h, style=f'background:{P}')

def reader():
    out = k.sample_page()
    out += overlay_ground(0, k.line_y(1)) + k.rule(0, k.line_y(1) - 6, k.W, 2)
    out += tile(16, 8, 136, 56, f'<span style="display:flex;align-items:center;gap:8px">{ic("back", 22)}{t("Home", 17, 600)}</span>', to=href('Main'), style=CENTER)
    out += tile(160, 8, 328, 56, t(NOW['title'], 19, 500, BOOK, italic=True, style=k.ELLIPSIS + ';max-width:100%'), 'read', style=CENTER + 'padding:0 12px;')
    out += tile(496, 8, 88, 56, ic('mark', 28), label='Bookmark this page', style=CENTER)
    top = k.line_y(17)
    out += overlay_ground(top, k.H - top) + k.rule(0, top + 3, k.W, 2)
    words = (t('Contents', 17, 600, lh=22)
             + t(NOW['chapter'], 19, 500, BOOK, italic=True, lh=22, style=k.clamp(2)))
    out += tile(16, 596, 328, 72,
                f'<span style="display:flex;align-items:center;gap:16px">{ic("contents", 30)}<span style="min-width:0">{words}</span></span>',
                label=f'Contents. {NOW["chapter"]}', style=pad(16, 0) + 'justify-content:center;')
    out += tile(352, 596, 232, 72, t('Page 250 of 625', 19, 700, lh=24) + t('2 min left in chapter', 17, lh=22)
                + t('About 7 hours left in book', 17, lh=22), 'read', style=pad(14, 0) + 'justify-content:center;')
    # scrubber: one framed compartment, a square handle
    frac, w = 250 / 625, 544
    px = 10 + (w - 20) * frac
    s = f'<rect x="10" y="21.500" width="{w-20}" height="1" fill="{K}"/>'
    for tk in k.TICKS:
        x = 10 + (w - 20) * tk
        if abs(x - px) > 18:
            s += f'<rect x="{x-1:.1f}" y="14" width="2" height="16" fill="{K}"/>'
    s += f'<rect x="10" y="18" width="{px-10:.1f}" height="8" fill="{K}"/>'
    s += f'<rect x="{px-9:.1f}" y="6" width="18" height="32" fill="{P}" stroke="{K}" stroke-width="4"/>'
    out += tile(16, 676, 568, 48, k.svg(w, 44, s), label='Page 250 of 625, drag to move', style=CENTER)
    for i, (icon, label) in enumerate((('search', 'Search'), ('marks', 'Bookmarks'), ('type', 'Type'))):
        out += tile(16 + i * 192, 732, 184, 52, f'<span style="display:flex;align-items:center;gap:10px">{ic(icon, 24)}{t(label, 19, 600)}</span>', style=CENTER)
    return out

def select():
    out = k.sample_page(k.PICKED)
    y = k.line_y(k.SEL_LINE - 2)
    out += overlay_ground(y, 64)
    out += tile(16, y + 3, 184, 58, f'<span style="display:flex;align-items:center;gap:8px">{ic("explain", 26, P)}{t("Explain", 19, 700)}</span>', 'go', href('Explain'), style=CENTER)
    for i, (icon, label) in enumerate((('translate', 'Translate'), ('ask', 'Ask'), ('highlight', 'Highlight'), ('note', 'Note'))):
        out += tile(208 + i * 96, y + 3, 88, 58, icon_label(icon, label, size=17, gap=0, isize=22), style=CENTER)
    return out

def explain():
    edge = k.SHEET_EDGE
    out = k.sample_page(k.PICKED)
    out += overlay_ground(0, edge) + k.rule(0, edge - k.AIR - 3, k.W, 3)
    out += tile(16, 16, 376, 56, t('Explain', 30, 500, BOOK, italic=True, lh=40), 'bare', style=pad(0, 0) + 'justify-content:center;')
    out += tile(400, 16, 184, 56, f'<span style="display:flex;align-items:center;gap:8px">{ic("ask", 24)}{t("Ask your own", 17, 600)}</span>', style=CENTER)
    body = ('Ishmael turns the map of the world inward. Tahiti, a lush island in the Pacific, stands for a small calm '
            'place inside a person. Around it lies everything frightening that we only half understand, as the ocean lies around the land.',
            'His warning is to stay close to that calm. Leave it, and you may not find the way back.')
    paras = ''.join(t(p, 19, 400, BOOK, lh=28, style='margin-top:8px' if i else '') for i, p in enumerate(body))
    out += tile(16, 80, 568, 252, paras + t('Claude. Uses nothing past this page.', 17, lh=20, style='margin-top:auto'), 'read', style=pad(20, 16))
    for x, q in ((16, 'What does &#8220;insular&#8221; mean here?'), (304, 'Why does he choose Tahiti?')):
        out += tile(x, 340, 280, 88, t(q, 19, 500, BOOK, italic=True, lh=26, style='text-wrap:balance'), to=None, style=pad(16, 8) + 'justify-content:center;')
    out += tile(16, 436, 280, 72, f'<span style="display:flex;align-items:center;gap:10px">{ic("note", 24)}{t("Save as note", 19, 600)}</span>', style=CENTER)
    out += tile(304, 436, 280, 72, t('Close', 24, 700), 'go', href('Reader'), style=CENTER)
    return out

# ------------------------------------------------------------- Lock, Passcode
def lock():
    long = long_title(NOW['title'])
    gap = 8 if long else 16
    # the print bleeds off the top and both sides of the glass, and is trimmed straight below
    out = plain(0, 0, 600, 624, f'<div style="margin:-6px 0 0 -6px;width:612px">{k.candle(0.60, 612, 639)}</div>', 'overflow:hidden')
    mid = 'text-align:center;max-width:100%;flex:none;'
    out += tile(32, 624, 536, 140,
                t(NOW['title'], 30 if long else 40, 500, BOOK, italic=True, lh=34 if long else 46,
                  style=mid + k.clamp(2) + ';text-wrap:balance')
                + t(NOW['author'], 19, 400, BOOK, lh=26, style=mid + k.ELLIPSIS + f';margin-top:{gap}px')
                + t('60% left', 24, 700, lh=30, style=mid + f'margin-top:{gap}px'),
                'bare', style=CENTER)
    out += tile(16, 768, 568, 20, t(NOW['found'], 14, lh=20, style=k.ELLIPSIS), 'bare', style=CENTER)
    return out

def passcode():
    out = tile(16, 16, 184, 184, k.candle(0.60, 184, 192), 'bare', style=CENTER, attrs='role="img" aria-label="Candle, 60% left"')
    out += tile(208, 16, 376, 184, t('Enter passcode', 40, 500, BOOK, italic=True, lh=48) + t('4 digits', 19, lh=26, style='margin-top:6px'), 'read', style=pad(24, 16) + 'justify-content:center;')
    for i in range(4):
        dot = f'<span style="display:block;width:28px;height:28px;box-sizing:border-box;{"background:" + K if i < 2 else "border:2px solid " + K}"></span>'
        out += tile(16 + i * 144, 208, 136, 96, dot, 'read', style=CENTER)
    keys = ['1', '2', '3', '4', '5', '6', '7', '8', '9']
    for i, d in enumerate(keys):
        out += tile(16 + (i % 3) * 192, 312 + (i // 3) * 120, 184, 112, t(d, 40, 500, lh=48), label=d, style=CENTER)
    out += tile(16, 672, 184, 112, icon_label('b-sleep', 'Sleep', gap=6, isize=28), to=href('Lock'), style=CENTER)
    out += tile(208, 672, 184, 112, t('0', 40, 500, lh=48), label='0', style=CENTER)
    out += tile(400, 672, 184, 112, icon_label('delete', 'Delete', gap=6, isize=28), style=CENTER)
    return out

# ------------------------------------------------------------- Settings
def settings():
    out = tile(16, 16, 424, 56, t('Settings', 30, 500, BOOK, italic=True, lh=40), 'bare', style='justify-content:center;')
    out += resume('tap')
    out += plain(16, 80, 568, 24, t('Theme', 17, 600, lh=24))
    for i, key in enumerate(('paper', 'large', 'modern', 'night')):
        th = k.THEMES[key]
        on = key == 'paper'
        face = UI if key == 'modern' else BOOK
        swatch = f'width:80px;height:52px;background:{K};color:{P};' if key == 'night' else 'height:52px;'
        aa = (f'<span style="display:flex;align-items:center;justify-content:center;height:60px">'
              f'<span style="display:flex;align-items:center;justify-content:center;{swatch}">{t("Aa", th["aa"], th["weight"], face, lh=52)}</span></span>')
        name = (f'<span style="display:flex;align-items:center;justify-content:center;gap:8px;flex:1">{marker(on)}'
                f'{t(th["name"], 17, 700 if on else 500)}</span>')
        out += tile(16 + i * 144, 108, 136, 108, aa + name, label=th['name'] + (' theme, selected' if on else ' theme'),
                    style='padding:4px;', attrs=f'aria-pressed="{"true" if on else "false"}"')
    def item(x, y, w, h, label, value, size=24):
        return tile(x, y, w, h, t(label, 17, lh=22) + t(value, size, 600, lh=size + 6, style='margin-top:auto;white-space:nowrap'),
                    style=pad(14, 10))
    out += tile(16, 224, 184, 216,
                t('Lockscreen', 17, lh=22) + f'<span style="display:flex;justify-content:center;flex:1;align-items:center">{k.candle(0.60, 124, 129)}</span>'
                + t('Candle', 24, 600, lh=30), style=pad(14, 10))
    out += item(208, 224, 184, 104, 'AI service', 'Claude') + item(400, 224, 184, 104, 'AI key', 'Added')
    out += item(208, 336, 184, 104, 'Translate into', 'Монгол') + item(400, 336, 184, 104, 'Sleep after', '10 min')
    out += item(16, 448, 280, 100, 'Add books', 'From your phone') + item(304, 448, 280, 100, 'Language', 'English')
    out += item(16, 556, 376, 100, 'Software update', 'Version 1.0')
    out += tile(400, 556, 184, 100, t('Remove<br>KandleOS', 19, 600, lh=26), style=pad(14, 10) + 'justify-content:center;')
    out += tile(16, 664, 568, 48, t('Each AI question sends the selected text, a few sentences around it, and the book&#8217;s title and author. Nothing else.', 17, lh=22),
                'bare', style='justify-content:center;')
    return out + tabs('Settings')

def marker(on):
    """State, not a control: a filled square is on, a hollow one is off."""
    return (f'<span aria-hidden="true" style="display:block;flex:none;width:14px;height:14px;box-sizing:border-box;'
            f'{"background:" + K if on else "border:2px solid " + K}"></span>')

# ------------------------------------------------------------- Quick
def quick():
    out = home() + overlay_ground(0, 592) + k.rule(0, 576, k.W, 8)
    out += tile(16, 16, 184, 88, t('21:47', 56, 600, lh=64), 'read', style=CENTER)
    out += tile(208, 16, 232, 88, t('Wednesday', 19, 600, lh=26) + t('23 December', 19, lh=26), 'read', style=pad(16, 8) + 'justify-content:center;')
    out += tile(448, 16, 136, 88, t('76%', 30, 600, lh=36) + t('Battery', 17, lh=22), 'read', style=CENTER)
    for y, name, val in ((112, 'Light', 14), (216, 'Warmth', 8)):
        cells = ''.join((f'<rect x="{i*14+1}" y="0" width="11" height="32" fill="{K}"/>' if i < val else
                         f'<rect x="{i*14+1.75}" y="0.75" width="9.5" height="30.5" fill="none" stroke="{K}" stroke-width="1.5"/>') for i in range(24))
        head = (f'<span style="display:flex;justify-content:space-between">{t(name, 19, 700, lh=24)}'
                f'{t(f"{val} of 24", 17, lh=24)}</span>')
        out += tile(16, y, 88, 96, ic('b-minus', 28), label=f'Less {name.lower()}', style=CENTER)
        out += tile(112, y, 376, 96, head + f'<span style="display:flex;justify-content:center;margin-top:14px">{k.svg(334, 32, cells)}</span>',
                    label=f'{name} {val} of 24, tap to set', style=pad(16, 10))
        out += tile(496, y, 88, 96, ic('add', 28), label=f'More {name.lower()}', style=CENTER)
    for x, icon, name, state in ((16, 'b-wifi', 'Wi-Fi', True), (208, 'b-plane', 'Airplane', False), (400, 'b-sleep', 'Sleep', None)):
        head = f'<span style="display:flex;justify-content:space-between;align-items:flex-start">{ic(icon, 36)}{marker(state) if state is not None else ""}</span>'
        foot = t(name, 24, 600, lh=28, style='margin-top:auto') + t({True: 'On', False: 'Off', None: 'Lock now'}[state], 17, lh=22)
        out += tile(x, 320, 184, 144, head + foot, to=href('Lock') if state is None else None,
                    style=pad(14, 14), attrs='' if state is None else f'aria-pressed="{"true" if state else "false"}"')
    out += tile(16, 472, 280, 88, f'<span style="display:flex;align-items:center;gap:10px">{ic("b-restart", 26)}{t("Restart", 24, 600)}</span>', style=CENTER)
    out += tile(304, 472, 280, 88, t('Close', 24, 700), 'go', href('Main'), style=CENTER)
    return out

SCREENS = dict(Main=home, Library=library, Reader=reader, Select=select, Explain=explain, Lock=lock,
               Settings=settings, Quick=quick, Passcode=passcode, LibraryEmpty=library_empty)

# ------------------------------------------------------------- write and check
VOID = {'meta', 'link', 'br', 'input', 'img', 'hr'}
class Tags(HTMLParser):
    def __init__(self):
        super().__init__(); self.stack = []; self.bad = []
    def handle_starttag(self, tag, a):
        if tag not in VOID: self.stack.append(tag)
    def handle_startendtag(self, tag, a): pass
    def handle_endtag(self, tag):
        if not self.stack or self.stack.pop() != tag: self.bad.append(tag)

def build():
    problems = []
    ramp = {'#%x%x%x' % (i, i, i) for i in range(16)}
    for name, fn in SCREENS.items():
        title = 'KandleOS Bento ' + {'Main': 'Home', 'LibraryEmpty': 'Library, empty'}.get(name, name)
        h = k.shell(title, fn()).replace("'Commissioner', sans-serif", UI).replace('Piazzolla, serif', 'Piazzolla, serif')
        h = h.replace('<a ', '<a ').replace('border-radius:6px', 'border-radius:0')
        open(os.path.join(HERE, 'project', f'Bento{name}.dc.html'), 'w').write(h)
        body = h.split('</helmet>')[1].split('<script type="text/x-dc"')[0].replace('</x-dc>', '')
        p = Tags(); p.feed(body)
        if p.bad or p.stack: problems.append(f'{name}: tags {p.bad} {p.stack}')
        for to in re.findall(r'href="([^"]+)"', body):
            if to[5:-8] not in SCREENS or not to.startswith('Bento'): problems.append(f'{name}: link {to}')
        for bad in ('{{', 'opacity', 'shadow', 'gradient', 'blur', '\u2014', 'Commissioner'):
            if bad in h.split('</helmet>')[1]: problems.append(f'{name}: {bad!r}')
        problems += [f'{name}: grey {c}' for c in set(re.findall(r'#[0-9a-f]{3}\b', body)) if c not in ramp]
        problems += [f'{name}: radius {r}' for r in set(re.findall(r'border-radius:\s*([^;"]+)', body)) if r != '0']
        problems += [f'{name}: small text {s}' for s in re.findall(r'font-size:([0-9.]+)px', body) if float(s) < 14]
    return problems

STRESS = dict(title='Преступление и наказание', author='Фёдор Михайлович Достоевский',
              chapter='Chapter 135, The Chase. Third Day')

def stress(shot, out_dir):
    """Long title, author and chapter on every screen that prints them. Nothing is written into project/."""
    os.makedirs(out_dir, exist_ok=True)
    NOW.update(STRESS)
    for name in ('Main', 'Library', 'Reader', 'Lock'):
        page = os.path.join(out_dir, f'{name}.dc.html')
        open(page, 'w').write(k.shell('stress', SCREENS[name]()).replace("'Commissioner', sans-serif", UI))
        subprocess.run([shot, page, os.path.join(out_dir, f'{name}.png')], check=True, capture_output=True, timeout=60)

if __name__ == '__main__':
    if sys.argv[1:2] == ['--stress']:
        stress(sys.argv[2], sys.argv[3])
        sys.exit()
    problems = build()
    if len(sys.argv) > 1:
        for name in sys.argv[2:] or SCREENS:
            out = subprocess.run([sys.argv[1], os.path.join(HERE, 'project', f'Bento{name}.dc.html'),
                                  os.path.join(HERE, 'png', f'{name}.png')], capture_output=True, text=True, check=True).stdout
            if '"sw":600,"sh":800' not in out: problems.append(f'{name}: size {out.strip()}')
    print('\n'.join(problems) or 'static checks pass')
