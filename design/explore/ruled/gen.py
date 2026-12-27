#!/usr/bin/env python3
"""Ruled grid, second state: the ruling is still there, it is just not printed.

Every cell still sits on the skeleton (multiples of 72 down, 50 across), but no cell draws an edge. Words and
pictures start on shared columns instead. The only line left is the edge of a panel that lies over something.
Usage: python3 -B gen.py [SHOT_TOOL [Name ...]]
"""
import os, re, subprocess, sys
from html.parser import HTMLParser
sys.dont_write_bytecode = True
ROOT = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(ROOT, '..', '..', 'lib'))
import kandle as K
K.SOFT = K.INK                               # e-ink: words are black, grey is for pictures
K.PAGE_TOP = 32                              # 21 lines, 32 to 704: clear of the bottom row
from kandle import INK, SOFT, FAINT, PAPER, SERIF

SANS = "'Sofia Sans Semi Condensed', sans-serif"
FONTS = ('https://fonts.googleapis.com/css2?family=Piazzolla:ital,wght@0,400;0,500;0,600;0,700;1,400;1,500'
         '&amp;family=Sofia+Sans+Semi+Condensed:wght@400;500;600;700&amp;display=block')
W, H = 600, 800
ICON, COVER = 'viewBox="0 0 28 28"', 'viewBox="0 0 150 225"'
EDGE = 3                                     # the one line: the edge of a panel that lies over something
ROW = 72                                     # the skeleton: every cell starts and ends on a multiple of this
FOOT = 10*ROW                                # 720: the bottom row, always the place for what you can do next
C3 = (24, 236, 448)                          # the columns: thirds, each 128 wide, the last one ends at 576
C2 = (24, 300)                               # halves
C4 = (24, 174, 324, 474)                     # quarters, each 102 wide
BAR = 128
S = K.SAMPLE

K.register_icon('arrow', lambda c: K.stroke('M4 14h20M16 6l8 8-8 8', 2.6, c))
K.register_icon('minus', lambda c: K.stroke('M6 14h16', 2.8, c))
K.register_icon('sleep', lambda c: K.stroke('M20 18.500A10 10 0 019.500 4.500a10.500 10.500 0 1014 14 9 9 0 01-3.500 0Z', 2.2, c))
K.register_icon('restart', lambda c: K.stroke('M22.500 10A10 10 0 1024 15M23 4v6.500h-6.500', 2.4, c))
K.register_icon('wifi', lambda c: K.stroke('M3 11a16 16 0 0122 0M7 16a10 10 0 0114 0M11 20.500a4.500 4.500 0 016 0M14 24.500h.1', 2.4, c))
K.register_icon('plane', lambda c: K.path('M12.500 4q1.500-3 3 0v7l10 6v3l-10-3v5l3 2.500v2L14 25.500 9.500 26.500v-2l3-2.500v-5l-10 3v-3l10-6Z', c))

def t(s, size=18, weight=400, color=INK, face=SANS, lh=None, italic=False, style=''):
    return (f'<span style="display:block;font-family:{face};font-size:{size}px;line-height:{lh or round(size*1.25)}px;'
            f'font-weight:{weight};color:{color};{"font-style:italic;" if italic else ""}{style}">{s}</span>')

def serif(s, size, weight=400, **kw):
    return t(s, size, weight, face=SERIF, **kw)

def field(s):
    """The small name of a block of reading."""
    return t(s, 17, 500, lh=21)

BOLD = 'font-weight:700'                     # bold sans is the sign that a word can be touched

def cell(x, y, w, h, inner='', href=None, tap=False, label=None, on=False, at=24, right=24, bar=BAR, bar_y=18, justify='center',
         align='stretch', gap=0, top=0, attrs='', arrow=False, ground=PAPER, figure=False):
    """One rectangle of the sheet, without an edge. `at` is the page column its contents start on."""
    tap = tap or bool(href)
    assert x % 50 == 0 and (x + w) % 50 == 0, ('off the module', x, w)
    assert y % ROW == 0 and ((y + h) % ROW == 0 or y + h == H), ('off the skeleton', y, h)
    if arrow:
        inner = (f'<span style="display:flex;align-items:center;gap:12px;width:100%">'
                 f'<span style="display:flex;flex-direction:column;gap:{gap}px;flex:1;min-width:0">{inner}</span>'
                 f'{K.icon("arrow", 24)}</span>')
    if tap:
        assert w >= 72 and h >= 56, ('small target', x, y, w, h)
        assert figure or BOLD in inner or ICON in inner or COVER in inner, ('does not look touchable', x, y)
    else:
        assert ICON not in inner and (figure or BOLD not in inner), ('looks touchable but is not', x, y)
    left = at - x if align != 'center' else 0
    pad = f'{top}px {right if align != "center" else 0}px 0 {left}px'
    mark_ = f'<span aria-hidden="true" style="position:absolute;left:{left}px;width:{bar}px;top:{bar_y}px;height:5px;background:{INK}"></span>' if on else ''
    body = (f'<span style="display:flex;flex-direction:column;width:100%;height:100%;box-sizing:border-box;padding:{pad};'
            f'gap:{0 if arrow else gap}px;align-items:{align};justify-content:{justify};overflow:hidden">{inner}</span>') + mark_
    st = (f'position:absolute;left:{x}px;top:{y}px;width:{w}px;height:{h}px;box-sizing:border-box;display:block;'
          f'background:{ground};color:{INK};')
    if tap:
        extra = (f' aria-label="{label}"' if label else '') + (f' {attrs}' if attrs else '')
        head = f'<a href="{href}"' if href else '<button type="button"'
        reset = 'margin:0;padding:0;border-radius:0;border:0;font:inherit;text-align:left;text-decoration:none;cursor:pointer;'
        return f'{head}{extra} style="{reset}{st}">{body}</{"a" if href else "button"}>'
    return f'<div style="{st}"{" " + attrs if attrs else ""}>{body}</div>'

def width(s, size):
    """Rough width of a serif line. On the device the text is measured; here this stands in for it."""
    return size * sum(.28 if c in " -.,:;'’!iIlj" else .8 if c in 'mwMWмшщжюыфДМШЩЖЮЫФ' else .66 if c.isupper() else .55 for c in s)

def go(last):
    """The arrow follows its own words, so it can never look like the start of the next column."""
    return (f'<span style="white-space:nowrap">{last}<span style="display:inline-block;vertical-align:-4px;margin-left:8px">'
            f'{K.icon("arrow", 20)}</span></span>')

def heading(s):
    return serif(s, 32, 600, style='margin-top:-6px')

def edge(y):
    """The lower or upper edge of a panel lying over something. Its last row of pixels is the skeleton line y."""
    assert y % ROW == 0, ('off the skeleton', y)
    return K.box(0, y - EDGE, W, EDGE, style=f'background:{INK}')

def word(s, size=20):
    return t(s, size, 700, style='white-space:nowrap')

def stacked(icon, label, size=18):
    return K.icon(icon, 28) + t(label, size, 700, lh=22, style='white-space:nowrap')

def inline(icon, label, size=20, after=False, end=False):
    parts = [K.icon(icon, 24), word(label, size)]
    return (f'<span style="display:flex;align-items:center;gap:10px;{"justify-content:flex-end" if end else ""}">'
            f'{"".join(parts[::-1] if after else parts)}</span>')

def primary(y, label, href=None):
    """The one primary action: the only black shape a screen may have besides pictures."""
    inner = (f'<span style="display:flex;align-items:center;justify-content:space-between">{t(label, 26, 700, lh=34)}'
             f'<span style="display:flex;align-items:center;justify-content:center;width:102px;height:56px;background:{INK}">'
             f'{K.icon("arrow", 32, PAPER)}</span></span>')
    return cell(0, y, 600, 72, inner, href, tap=True)

def cover(kind, w):
    """The picture alone. No keyline: the picture is its own edge."""
    return K.svg(w, round(w*1.5), K.COVERS[kind][2](False), '0 0 150 225', 'overflow:hidden;display:block;flex:none')

def rail(on):
    out = ''
    for i, (name, href) in enumerate((('Home', 'RuledMain'), ('Library', 'RuledLibrary'), ('Settings', 'RuledSettings'))):
        out += cell(i*200, FOOT, 200, H-FOOT, word(name, 21), href + '.dc.html', on=name == on, at=C3[i], top=10,
                    attrs='aria-current="page"' if name == on else '')
    return out

def shell(title, body):
    return K.shell('KandleOS Ruled ' + title, body).replace(K.FONTS, FONTS).replace(K.SANS, SANS)

# ------------------------------------------------------------------ screens
def status_head(open_=False):
    """Clock and battery. The same row on Home and on the quick panel, so opening the panel leaves it alone."""
    inner = ('<span style="display:flex;align-items:baseline;gap:16px;width:100%;margin-top:-6px">'
             + serif('21:47', 32, 600, lh=40) + t('Wednesday 23 December', 19, 500, style='flex:1') + t('76%', 20, 500)
             + f'<span style="align-self:center;display:flex;margin-top:9px">{K.icon("close" if open_ else "choose", 24)}</span></span>')
    return cell(0, 0, 600, ROW, inner, 'RuledMain.dc.html' if open_ else 'RuledQuick.dc.html',
                label=('Close' if open_ else 'Open') + ' quick panel. 21:47, battery 76%')

def home_body(title=S['title'], author=S['author'], chapter=S['chapter']):
    big = width(title, 54) <= 276              # only if the whole title fits one line
    size, lh = (54, 62) if big else (34, 40)
    b = status_head()
    b += cell(0, 72, 300, 360, cover('moby', 232), 'RuledReader.dc.html', label=f'Read {title}', right=0, justify='flex-start')
    b += cell(300, 72, 300, 360, '<span style="display:block">'
              + serif(title, size, 600, lh=lh, style=K.clamp(3) + ';overflow-wrap:anywhere')
              + serif(author, 22, lh=30, style=K.ELLIPSIS + ';margin-top:4px') + '</span><span style="display:block;margin:28px 0 5px">'
              + serif(chapter, 24, 500, lh=30, style=K.clamp(2)) + t('60% left, about 7 hours', 20, 500, lh=26) + '</span>',
              at=300, justify='flex-end')
    b += primary(432, 'Continue reading', 'RuledReader.dc.html')
    q = f'&#8220;{K.PICKED}&#8221;'
    b += cell(0, 504, 600, 144, field('Where you stopped') + serif(q, 19, italic=True, lh=28, style=K.clamp(3) + ';margin-top:4px'))
    return b + next_books() + rail('Home')

def next_books():
    b = ''
    for i, (name, status, lang) in enumerate((('Монголын нууц товчоо', '25% left', 'mn'), ('Pride and Prejudice', 'New', 'en'))):
        b += cell(i*300, 648, 300, 72, serif(f'<span lang="{lang}">{name}</span>', 20, 500, lh=26, style=K.ELLIPSIS)
                  + t(go(status), 17, 500, lh=21), tap=True, at=C2[i], right=48 if i == 0 else 24)
    return b

def typo_cover(title, author):
    """The cover of a book that has none: its own words, in the place of the picture."""
    size = 26 if all(width(w, 26) <= 134 for w in title.split()) else 19      # the longest word must fit the picture
    return (f'<span style="display:flex;flex-direction:column;justify-content:flex-end;gap:6px;width:{BAR}px;height:192px;flex:none">'
            + serif(title, size, 600, lh=size+6, style=K.clamp(4) + ';overflow-wrap:anywhere') + t(author, 17, 500, lh=20, style=K.clamp(2)) + '</span>')

def library_top():
    b = cell(0, 0, 200, 72, inline('choose', 'All books', after=True), tap=True, at=C3[0], right=0, top=7)
    b += cell(200, 0, 200, 72, inline('choose', 'Recent first', after=True), tap=True, at=C3[1], right=0, top=7)
    b += cell(400, 0, 100, 72, K.icon('search', 28), tap=True, label='Search books', at=C3[2], align='flex-start', top=7)
    return b + cell(500, 0, 100, 72, word('Resume'), 'RuledReader.dc.html', at=500, align='flex-end', top=7)

def library():
    b = library_top()
    books = (('moby', '60% left'), ('secret', '25% left'), ('pride', 'New'), ('crime', 'New'), ('walden', '88% left'), ('anna', '97% left'))
    for i, (kind, status) in enumerate(books):
        name = K.COVERS[kind][0]
        if kind == 'pride':                    # stands for a file with no cover; its title is on the cover only
            art, caption = typo_cover(name, 'Jane Austen'), ''
        else:
            art, caption = cover(kind, BAR), t(name, 18, 500, face=SERIF, lh=20, style=K.clamp(2) + ';overflow-wrap:anywhere;margin-top:2px')
        # what is left comes first, so it stands at one height whatever the title needs
        words = f'<span style="display:block;width:{BAR}px;margin-top:8px">{t(status, 17, 500, lh=20)}{caption}</span>'
        # a book is touchable by its form; the one with a type cover is a cover too
        inner = art + words + (f'<!-- {COVER} -->' if kind == 'pride' else '')
        b += cell(i % 3 * 200, 72 + i//3*288, 200, 288, inner, 'RuledReader.dc.html' if kind == 'moby' else None, tap=True,
                  label=f'{name}, {status}', at=C3[i % 3], right=0, justify='flex-start', top=16)
    b += (f'<button type="button" disabled="disabled" aria-label="Previous page" style="position:absolute;left:0;top:648px;width:100px;'
          f'height:72px;box-sizing:border-box;margin:0;padding:0 0 0 20px;border:0;border-radius:0;background:{PAPER};display:flex;'
          f'align-items:center">{K.icon("back", 24, FAINT)}</button>')
    b += cell(100, 648, 100, 72, t('1 of 3', 20, 500), at=100, right=0, align='center')
    b += cell(200, 648, 200, 72, K.icon('open', 24), tap=True, label='Next page', at=C3[1], align='flex-start')
    b += cell(400, 648, 200, 72, inline('add', 'Add books'), tap=True, at=C3[2], right=0)
    return b + rail('Library')

def library_empty():
    b = cell(0, 0, 600, 72, heading('Library')) + cell(0, 72, 600, 576, serif('No books yet', 46, 600, lh=54)
                             + t('Send books from your phone, or copy them over USB.', 20, 500, lh=28), gap=8)
    return b + primary(648, 'Add books') + rail('Library')

def mark(s):
    """Selected text: a black rule under the words, no grey ground to clear later."""
    return ('<span style="text-decoration:underline;text-decoration-thickness:2.5px;text-underline-offset:5px;'
            f'text-decoration-skip-ink:none">{s}</span>')

def page(sel=None, foot=True):
    """21 lines from 32 to 704: the text ends above the bottom row, so that row never covers a word."""
    paras = [K.TIGRESS.split('Panting ', 1)[1], K.SUBTLE, K.ALL_A + K.PICKED + K.ALL_B]
    if sel:
        paras[2] = paras[2].replace(sel, mark(sel))
    return K.page_text(paras, 21) + (K.page_foot() if foot else '')

def cover_page(y0, y1):
    """Ground for a panel over the page. It hides whole lines of text, never part of one."""
    top, end = y0, y1
    for n in range(21):
        a, b = K.line_y(n), K.line_y(n+1)
        if a < y1 < b: end = b
        if a < y0 < b + 10: top = min(top, a)      # nor leave one leaning on the panel's edge
    return K.box(0, top, W, end-top, style=f'background:{PAPER}')

def scrubber(at):
    """The level bar again: black for what is read, a block where you are, a dot for each chapter still to come."""
    x = round(541*at)
    dots = ''.join(f'<rect x="{round(541*k)+3}" y="12" width="4" height="4" fill="{INK}"/>' for k in K.TICKS + (1,) if 541*k > x + 14)
    inp = (f'<input type="range" min="1" max="{S["pages"]}" value="{S["page"]}" aria-label="Page" style="position:absolute;left:0;top:-10px;'
           'width:100%;height:48px;margin:0;padding:0;-webkit-appearance:none;appearance:none;background:transparent;border:0;outline:0;'
           'color:transparent;clip-path:inset(50%)">')
    return K.svg(552, 28, f'<rect y="11" width="{x}" height="6" fill="{INK}"/><rect x="{x}" width="11" height="28" fill="{INK}"/>{dots}') + inp

def reader(chapter=S['chapter']):
    b = page(foot=False) + cover_page(0, 72)
    b += cell(0, 0, 150, 72, inline('back', 'Home'), 'RuledMain.dc.html', at=20, right=0, top=7)
    b += cell(150, 0, 300, 72, serif(S['title'], 22, 600, style=K.ELLIPSIS), at=C4[1], top=4)
    b += cell(450, 0, 150, 72, K.icon('mark', 28), tap=True, label='Bookmark this page', at=450, align='flex-end', top=7)
    b += cover_page(576, H)
    where = (f'<span style="display:flex;justify-content:space-between;align-items:baseline;gap:16px">'
             f'{serif(chapter, 22, 500, italic=True, style=K.ELLIPSIS + ";flex:1")}'
             f'{t("Page 250 of 625", 20, 500, style="flex:none;white-space:nowrap")}</span>')
    times = (f'<span style="display:flex;justify-content:space-between">{t(S["chapter_time"], 18, 500)}'
             f'{t("About 7 hours left in book", 18, 500)}</span>')
    b += cell(0, 576, 600, 144, where + f'<span style="height:44px"></span>' + times, top=4)
    b += K.box(24, 634, 552, 28, scrubber(S['page']/S['pages']))
    for i, (ic, name) in enumerate((('contents', 'Contents'), ('search', 'Search'), ('marks', 'Bookmarks'), ('type', 'Type'))):
        b += cell(i*150, FOOT, 150, H-FOOT, stacked(ic, name), tap=True, at=C4[i], right=0, align='flex-start', gap=4)
    return b

def select():
    b, x = page(K.PICKED, foot=False), 0
    # the first word starts at 24, the last ends at 576, the gaps between are equal
    for name, w, at, href in (('Explain', 100, 24, 'RuledExplain.dc.html'), ('Translate', 150, 149, None), ('Ask', 100, 291, None),
                              ('Highlight', 150, 386, None), ('Note', 100, None, None)):
        b += cell(x, FOOT, w, H-FOOT, word(name), href, tap=True, at=at or x, right=0 if at else 24, align='flex-start' if at else 'flex-end')
        x += w
    return b

def explain():
    b = page(K.PICKED, foot=False) + cover_page(0, 432)
    b += cell(0, 0, 400, 72, heading('Explain'))
    b += cell(400, 0, 200, 72, inline('ask', 'Ask your own', end=True), tap=True, at=400, top=7)
    ans = K.paragraphs([
        'Ishmael turns the map of the world inward. Tahiti, a lush island in the Pacific, stands for a small calm place '
        'inside a person. Around it lies everything frightening that we only half understand, as the ocean lies around the land.',
        'His warning is to stay close to that calm. Leave it, and you may not find the way back.'])
    b += cell(0, 72, 600, 288, serif(ans, 20, lh=30) + t('Claude. Uses nothing past this page.', 17, 500, style='margin-top:14px'),
              justify='flex-start', top=8)
    for i, q in enumerate(('What does &#8220;insular&#8221; mean here?', 'Why does he choose Tahiti?')):
        head, last = q.rsplit(' ', 1)
        b += cell(i*300, 360, 300, 72, serif(head + ' ' + go(last), 19, italic=True, lh=25), tap=True, at=C2[i],
                  right=48 if i == 0 else 24, justify='flex-start', top=10)
    b += edge(432)
    b += cell(0, FOOT, 400, H-FOOT, inline('note', 'Save as note'), tap=True)
    return b + cell(400, FOOT, 200, H-FOOT, inline('close', 'Close'), 'RuledReader.dc.html', at=C3[2], right=0)

def lock(title=S['title'], author=S['author']):
    big = len(title) <= 14                     # fits one line of 376 at 44
    size, lh = (44, 52) if big else (32, 38)
    b = cell(0, 0, 600, 576, K.candle(S['left'], 552, 576), 'RuledPasscode.dc.html', label='Wake', ground=INK, align='center', figure=True)
    b += cell(0, 576, 400, 144, serif(title, size, 600, lh=lh, style=K.clamp(2)) + serif(author, 21, lh=28, style=K.ELLIPSIS), right=0)
    b += cell(400, 576, 200, 144, t('60%', 56, 700, lh=56) + t('left', 22, 500), at=C3[2], right=0, figure=True)
    return b + cell(0, FOOT, 600, H-FOOT, t(S['found'], 18, 500))

def settings():
    b = cell(0, 0, 500, 72, heading('Settings'))
    b += cell(500, 0, 100, 72, word('Resume'), 'RuledReader.dc.html', at=500, align='flex-end', top=7)
    for i, key in enumerate(('paper', 'large', 'modern', 'night')):
        th = K.THEMES[key]
        face = SERIF if th['face'] == K.SERIF else SANS
        on, night = key == 'paper', key == 'night'
        sample = (f'<span style="display:flex;align-items:center;justify-content:{"center" if night else "flex-start"};width:102px;height:64px;'
                  f'background:{th["bg"]};color:{th["fg"]};font-family:{face};font-size:{th["aa"]}px;line-height:{th["aa"]+4}px;'
                  f'font-weight:{th["weight"]}">Aa</span>')
        b += cell(i*150, 72, 150, 144, word(th['name'], 19) + sample, tap=True, on=on, bar=102, bar_y=24, at=C4[i], right=0, gap=8, top=36,
                  justify='flex-start',
                  align='flex-start', label=f'{th["name"]} theme' + (', selected' if on else ''),
                  attrs=f'aria-pressed="{"true" if on else "false"}"')
    rows = (('Lockscreen', 'Candle'), ('AI service', 'Claude'), ('Translate into', 'Монгол'), ('Add books', 'From your phone'),
            ('Sleep after', '10 minutes'), ('Language', 'English'), ('Software update', 'Version 1.0'))
    for i, (name, value) in enumerate(rows):
        line = (f'<span style="display:flex;align-items:baseline"><span style="width:{C3[1]-24}px;flex:none">{t(name, 21, 700, lh=32)}</span>'
                f'{serif(value, 24, lh=32)}</span>')
        b += cell(0, 216 + i*72, 600, 72, line, tap=True, arrow=True)
    return b + rail('Settings')

def level(name, val):
    """24 steps: black up to the level, a taller block where it ends, a dot for each step above it. Touch anywhere to set it."""
    bar = ''.join(f'<rect x="{i*15}" y="6" width="11" height="16" fill="{INK}"/>' if i < val else
                  f'<rect x="{i*15+4}" y="12" width="4" height="4" fill="{INK}"/>' for i in range(24) if i != val)
    bar += f'<rect x="{val*15}" y="0" width="11" height="28" fill="{INK}"/>'
    inp = (f'<input type="range" min="0" max="24" value="{val}" aria-label="{name}" style="position:absolute;left:0;top:0;width:100%;'
           f'height:100%;margin:0;padding:0;-webkit-appearance:none;appearance:none;background:transparent;border:0;outline:0;'
           f'color:transparent;clip-path:inset(50%)">')
    return (f'<span style="display:flex;justify-content:space-between;align-items:baseline;width:356px">{t(name, 20, 700, lh=24)}{t(f"{val} of 24", 18, 500, lh=24)}</span>'
            f'<span style="display:block;position:relative;width:356px;height:28px">{K.svg(356, 28, bar)}{inp}</span>')

def quick():
    b = home_body()                                      # Home stays put; the panel covers it from 72 to 504
    b += K.box(0, 72, W, 432, style=f'background:{PAPER}') + status_head(True)
    for k, (name, val) in enumerate((('Light', 14), ('Warmth', 8))):
        y = 72 + k*72
        b += cell(0, y, 100, 72, K.icon('minus', 32), tap=True, label=f'Less {name.lower()}', at=18, align='flex-start', top=28)
        b += cell(100, y, 400, 72, level(name, val), align='center', gap=4, figure=True)
        b += cell(500, y, 100, 72, K.icon('add', 32), tap=True, label=f'More {name.lower()}', at=500, right=18, align='flex-end', top=28)
    for i, (ic, name, state, on) in enumerate((('wifi', 'Wi-Fi', 'On', True), ('plane', 'Airplane mode', 'Off', False))):
        inner = inline(ic, name, 21) + t(state, 30, 700 if on else 500, lh=34)
        b += cell(i*300, 216, 300, 144, inner, tap=True, on=on, at=C2[i], bar_y=30, gap=8, top=42, justify='flex-start',
                  label=f'{name}: {state}', attrs=f'aria-pressed="{"true" if on else "false"}"')
    for i, (ic, name, href) in enumerate((('sleep', 'Sleep', 'RuledLock.dc.html'), ('restart', 'Restart', None))):
        b += cell(i*300, 360, 300, 144, inline(ic, name, 21), href, tap=True, at=C2[i])
    return b + edge(504)

def passcode(title=S['title']):
    b = cell(0, 0, 200, 144, K.candle(S['left'], 138, 144), ground=INK, align='center')
    b += cell(200, 0, 400, 144, serif('Enter passcode', 32, 600) + serif(title, 20, italic=True, lh=28, style=K.ELLIPSIS)
              + t('60% left', 18, 500), at=C3[1], gap=2)
    # a digit given is a square, a digit still to come is a dot
    dots = ''.join(f'<rect x="{i*100}" y="0" width="24" height="24" fill="{INK}"/>' if i < 2 else
                   f'<rect x="{i*100+8}" y="8" width="8" height="8" fill="{INK}"/>' for i in range(4))
    b += cell(0, 144, 600, 72, K.svg(324, 24, dots), align='center', attrs='aria-label="2 of 4 digits entered"')
    digit = lambda n: t(str(n), 46, 700, lh=52)
    for n in range(1, 10):
        b += cell((n-1) % 3 * 200, 216 + (n-1)//3*144, 200, 144, digit(n), tap=True, label=str(n), align='center')
    b += cell(0, 648, 200, 152, stacked('sleep', 'Sleep'), 'RuledLock.dc.html', align='center', gap=6)
    b += cell(200, 648, 200, 152, digit(0), 'RuledMain.dc.html', label='0', align='center')
    return b + cell(400, 648, 200, 152, stacked('delete', 'Delete'), tap=True, align='center', gap=6)

def skeleton():
    """The ruling nobody sees: where things may start, and how a cell answers a touch. The only drawing with its lines on."""
    def note(x, y, w, s, weight=500, size=17, **kw):
        return K.box(x, y, w, 24, t(s, size, weight, lh=24, **kw))
    b = ''.join(K.box(0, k*ROW-1, W, 1, style=f'background:{FAINT}') + note(540, k*ROW-25, 52, str(k*ROW), size=15, style='text-align:right')
                for k in range(1, 11))
    b += ''.join(K.box(x, 0, 1, H, style=f'background:{FAINT}') for x in C3)
    b += K.box(36, 20, 480, 40, serif('The hidden skeleton', 32, 600, lh=40, style=f'background:{PAPER};width:max-content;padding-right:8px'))
    for y, s in ((96, 'These lines are never drawn. They only place things.'), (168, 'Words and pictures start on the same columns everywhere.'),
                 (240, 'One line is real: the edge of a panel over a page.'), (312, 'A bold word, an icon or an arrow can be touched.')):
        b += K.box(36, y, 480, 24, t(s, 19, 500, lh=24, style=f'background:{PAPER};width:max-content;padding-right:8px'))
    for i, (head, s) in enumerate((('Waiting', 'No mark'), ('Touched', 'Bar at once'), ('Arrived', 'Bar stays put'))):
        x = C3[i]
        if i: b += K.box(x, 520, BAR, 5, style=f'background:{INK}')
        b += K.box(x, 531, BAR, 30, t('Library', 21, 700, lh=30, style=f'background:{PAPER};width:max-content;padding-right:8px'))
        b += note(x, 580, BAR, head, style=f'background:{PAPER};width:max-content') + note(x, 604, BAR, s, style=f'background:{PAPER};width:max-content')
    return b

SCREENS = {'Main': home_body, 'Library': library, 'Reader': reader, 'Select': select, 'Explain': explain, 'Lock': lock,
           'Settings': settings, 'Quick': quick, 'Passcode': passcode, 'LibraryEmpty': library_empty,
           'Skeleton': skeleton}

# ------------------------------------------------------------------ build, check, render
class Tags(HTMLParser):
    stack, bad = None, None
    def handle_starttag(self, tag, a):
        if tag not in ('meta', 'link', 'br', 'input'): self.stack.append(tag)
    def handle_startendtag(self, tag, a): pass
    def handle_endtag(self, tag):
        if not self.stack or self.stack.pop() != tag: self.bad.append(tag)

def check(name, h, names):
    body = h.split('</helmet>')[1].split('<script type="text/x-dc"')[0].replace('</x-dc>', '')
    p = Tags(); p.stack, p.bad = [], []; p.feed(body)
    out = [f'tags {p.bad} {p.stack}'] if p.bad or p.stack else []
    out += [f'has {s}' for s in ('{{', 'opacity', 'shadow', 'gradient', 'blur', '\u2014') if s in body]
    out += [f'radius {r}' for r in re.findall(r'border-radius:\s*([^;"]+)', body) if r.strip() != '0']
    out += [f'grey {c}' for c in set(re.findall(r'#[0-9a-f]{3}\b', body)) if c[1] != c[2] or c[2] != c[3]]
    out += [f'small {s}' for s in re.findall(r'font-size:([0-9.]+)px', body) if float(s) < 14]
    out += [f'link {x}' for x in re.findall(r'href="([^"]+)"', body) if x not in names]
    out += [f'face {f}' for f in set(re.findall(r'font-family[:=]\s*"?([^;">]+)', body))
            if not f.strip().startswith(("'Piazzolla'", "'Sofia Sans Semi", 'Piazzolla', 'inherit'))]
    return [f'{name}: {e}' for e in out]

if __name__ == '__main__':
    os.makedirs(os.path.join(ROOT, 'project'), exist_ok=True)
    os.makedirs(os.path.join(ROOT, 'png'), exist_ok=True)
    names = {f'Ruled{n}.dc.html' for n in SCREENS}
    problems = []
    for n, fn in SCREENS.items():
        h = shell(n, fn())
        problems += check(n, h, names)
        open(os.path.join(ROOT, 'project', f'Ruled{n}.dc.html'), 'w').write(h)
    print('\n'.join(problems) or 'static checks pass')
    if len(sys.argv) > 1:
        for n in sys.argv[2:] or SCREENS:
            r = subprocess.run([sys.argv[1], f'{ROOT}/project/Ruled{n}.dc.html', f'{ROOT}/png/{n}.png'], capture_output=True, text=True)
            print(n, r.stdout.strip(), r.stderr.strip()[:300])
