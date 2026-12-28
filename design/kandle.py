"""The design system in code: tokens, components, covers, the reading page and the artboard's shell.
SYSTEM.md holds the rules, this file the numbers. Everything returns HTML or SVG as a string."""
import math, random
from html import escape
import art, pictures

# ---------------------------------------------------------------- tokens
W, H = 600, 800
M = 48                      # side margin on every screen
CW = W - 2 * M              # 504 content width
HEAD = 72                   # height of a screen's head, with its hairline
HEAD_KEY = 132              # every Back key in a running head
AIR = 4                     # an overlay's rule stands this far inside its white ground, away from the text

INK, SOFT, MID, FAINT, SEL, TINT, PAPER = '#000', '#333', '#555', '#999', '#ccc', '#eee', '#fff'

SERIF = "'Piazzolla', serif"
SANS = "'Commissioner', sans-serif"
FONTS = ('https://fonts.googleapis.com/css2?family=Commissioner:wght@400;500;600;700'
         '&amp;family=Piazzolla:ital,wght@0,400;0,500;0,600;0,700;1,400;1,500&amp;display=block')

# reading page (theme Paper): identical in Reader, Select and Explain so it never moves
PAGE_TOP, PAGE_LH, PAGE_SIZE = 44, 32, 21

def line_y(n):
    """y of the top of page line n. Overlay edges must sit on one of these."""
    return PAGE_TOP + n * PAGE_LH

THEMES = {   # key: name, page face, weight, size, line height, tile 'Aa' size, ink, ground
    'paper':  dict(name='Paper',  face=SERIF, weight=400, size=21, lh=32, aa=34, fg=INK,   bg=PAPER),
    'large':  dict(name='Large',  face=SERIF, weight=500, size=26, lh=40, aa=48, fg=INK,   bg=PAPER),
    'modern': dict(name='Modern', face=SANS,  weight=400, size=20, lh=32, aa=34, fg=INK,   bg=PAPER),
    'night':  dict(name='Night',  face=SERIF, weight=500, size=21, lh=32, aa=34, fg=PAPER, bg=INK),
}

SAMPLE = dict(title='Dune', author='Frank Herbert', chapter='Chapter 58, Shade',
              page=250, pages=625, left=0.60, left_text='60% left', hours='about 7 hours',
              chapter_time='2 min left in chapter', found='If found, please write to reader@example.com')

# The sample page. Only titles and authors are real: every word on the pages is written for KandleOS, none is from the books.
RIDGES = ('No map of it stays true for long. The wind walks the ridges at night and sets them down somewhere else, and by '
          'morning even the tall ones have moved. Only the rocks stay.')
QUIET = ('Consider how patient the sand is; how it keeps its true shape out of sight, and shows the eye only a soft and golden '
         'country where nothing seems to wait. Consider also how still it lies at noon, when the heat stands over the rocks '
         'like a held breath, and the smallest of its creatures rests in the shadow of a stone. Consider, once more, that '
         'nothing here is wasted; every drop is counted, carried a long way, and given back before the day is done.')
ALL_A = ('Consider all this; and then think of the cool rooms cut deep into the cliff; consider them both, the heat and the '
         'shade; and do you not find something there that you know already? ')
PICKED = ('For as this restless desert surrounds the sheltered cliff, so in every traveler there lies one hidden sietch, '
          'full of water and quiet voices, but encircled by all the weather of a life half understood.')
ALL_B = ' Keep the way to it! The wind will not leave you a second set of footprints.'
PAGE = [RIDGES, QUIET, ALL_A + PICKED + ALL_B]
SEL_LINE = 16   # page line on which PICKED starts; check against a render after any type change

# ---------------------------------------------------------------- primitives

def box(x, y, w, h, inner='', style='', tag='div', attrs=''):
    """Absolutely placed element. Every screen is composed of these."""
    base = f'position:absolute;left:{x}px;top:{y}px;width:{w}px;height:{h}px;box-sizing:border-box'
    return f'<{tag} style="{base};{style}"{" " + attrs if attrs else ""}>{inner}</{tag}>'

def row(items, gap=16, style=''):
    """Flex row. Group things with row/column/grid; use box() only for section anchors and overlays."""
    return f'<div style="display:flex;gap:{gap}px;{style}">{"".join(items)}</div>'

def column(items, gap=0, style=''):
    return f'<div style="display:flex;flex-direction:column;gap:{gap}px;{style}">{"".join(items)}</div>'

def grid(items, cols, col_w, gap_x, gap_y, style=''):
    return (f'<div style="display:grid;grid-template-columns:repeat({cols},{col_w}px);column-gap:{gap_x}px;'
            f'row-gap:{gap_y}px;{style}">{"".join(items)}</div>')

def text(s, size=17, face=SANS, weight=400, color=INK, italic=False, lh=None, style=''):
    it = 'font-style:italic;' if italic else ''
    return (f'<div style="font-family:{face};font-size:{size}px;line-height:{lh or round(size*1.3)}px;'
            f'font-weight:{weight};font-variant-numeric:lining-nums;color:{color};{it}{style}">{s}</div>')

ELLIPSIS = 'white-space:nowrap;overflow:hidden;text-overflow:ellipsis;min-width:0'

def clamp(lines):
    return f'display:-webkit-box;-webkit-box-orient:vertical;-webkit-line-clamp:{lines};overflow:hidden'

def rule(x, y, w, t=1, color=INK):
    return box(x, y, w, t, style=f'background:{color}')

def svg(w, h, inner, vb=None, style=''):
    return (f'<svg width="{w}" height="{h}" viewBox="{vb or f"0 0 {w} {h}"}" aria-hidden="true" '
            f'style="display:block;flex:none;{style}">{inner}</svg>')

def path(d, fill=INK, extra=''):
    return f'<path d="{d}" fill="{fill}" {extra}/>'

def stroke(d, w=2, color=INK, extra=''):
    return (f'<path d="{d}" fill="none" stroke="{color}" stroke-width="{w}" '
            f'stroke-linecap="round" stroke-linejoin="round" {extra}/>')

# ---------------------------------------------------------------- icons (28 grid, drawn in art.py)
ICONS = {name: (lambda c, body=body: body.replace('#000', c)) for name, body in art.ICONS.items()}
# The battery's shell is empty: the level is drawn into it.
ICONS['battery_76'] = lambda c: (art.ICONS['battery'] + '<rect x="4.7" y="10.7" width="12.6" height="6.6" fill="#000"/>').replace('#000', c)

def icon(name, size=24, color=INK):
    return svg(size, size, ICONS[name](color), '0 0 28 28')

# ---------------------------------------------------------------- controls
_RESET = 'margin:0;padding:0;box-sizing:border-box;text-decoration:none;cursor:pointer;border-radius:0;'

def control(inner, style='', href=None, label=None, attrs=''):
    """The only way to make something tappable: <a> if it leads to a drawn board (its name), else <button>."""
    aria = (f' aria-label="{escape(label)}"' if label else '') + (f' {attrs}' if attrs else '')
    if href:
        return f'<a href="{href}.dc.html"{aria} style="{_RESET}{style}">{inner}</a>'
    return (f'<button type="button"{aria} style="{_RESET}background:transparent;border:0;font:inherit;'
            f'color:inherit;text-align:left;{style}">{inner}</button>')

def key(label, w, h=48, href=None, primary=False, lead=None, trail=None, size=17, disabled=False, aria=None):
    """Bordered key: the cue for an action. primary = solid black, at most one per screen."""
    fg = PAPER if primary else (FAINT if disabled else INK)
    bg = INK if primary else PAPER
    edge = FAINT if disabled else INK
    inner = ((icon(lead, 22, fg) if lead else '') +
             (f'<span style="white-space:nowrap">{label}</span>' if label else '') +
             (icon(trail, 18, fg) if trail else ''))
    st = (f'width:{w}px;height:{h}px;display:flex;align-items:center;justify-content:center;gap:8px;'
          f'flex:none;background:{bg};color:{fg};border:1.5px solid {edge};border-radius:6px;'
          f'font-family:{SANS};font-size:{size}px;font-weight:600;line-height:{size+4}px')
    return control(inner, st, href, aria, 'disabled="disabled"' if disabled and not href else '')

def segmented(cells, w, h=64, size=15):
    """One bordered bar cut into equal cells. cells = [(icon, label, href)]."""
    cw = (w - 3) / len(cells)
    out = ''
    for i, (ic, label, href) in enumerate(cells):
        inner = icon(ic, 24) + f'<span style="white-space:nowrap">{label}</span>'
        st = (f'flex:1;min-width:0;height:{h-3}px;display:flex;flex-direction:column;align-items:center;'
              f'justify-content:center;gap:4px;color:{INK};font-family:{SANS};font-size:{size}px;'
              f'font-weight:600;line-height:18px;' + ('' if i == 0 else f'border-left:1px solid {INK};'))
        out += control(inner, st, href)
    return (f'<div style="display:flex;width:{w}px;height:{h}px;box-sizing:border-box;'
            f'border:1.5px solid {INK};border-radius:6px;background:{PAPER}">{out}</div>')

def choice_bar(cells, on, w, h, label=''):
    """Bordered bar of few choices. cells = [(inner, aria, style)]. One cue: a 3 box inset in the cell, bold."""
    out = ''
    for i, (inner, aria, st) in enumerate(cells):
        sel = i == on
        mark = f'border:3px solid {INK};border-radius:4px;' if sel else ''
        face = (f'<span style="display:flex;align-items:center;justify-content:center;flex:1;height:100%;margin:0 4px;'
                f'box-sizing:border-box;{mark}"><span style="white-space:nowrap;{st};font-weight:{700 if sel else 400}">{inner}</span></span>')
        edge = '' if i == 0 else f'border-left:1px solid {INK};'
        out += control(face, f'display:flex;flex:1;min-width:0;height:{h-3}px;padding:4px 0;color:{INK};{edge}', None, aria,
                       f'aria-pressed="{"true" if sel else "false"}"')
    return (f'<div role="group"{f" aria-label={chr(34)}{label}{chr(34)}" if label else ""} style="display:flex;flex:none;'
            f'width:{w}px;height:{h}px;box-sizing:border-box;border:1.5px solid {INK};border-radius:6px">{out}</div>')


def screen_head(title, back='Back', href='Reader'):
    """The head of every screen that is no tab: Back key named for where it goes, centred title, hairline at y 71."""
    bar = row([key(back, HEAD_KEY, href=href, lead='back'),
               f'<div style="flex:1;min-width:0;font-family:{SERIF};font-style:italic;font-weight:500;font-size:22px;'
               f'line-height:48px;text-align:center;{ELLIPSIS}">{title}</div>',
               f'<div style="width:{HEAD_KEY}px;flex:none"></div>'],
              12, f'width:{CW}px')
    return box(M, 11, CW, 48, bar) + rule(M, HEAD - 1, CW)

def chevron(size=20, color=INK):
    return icon('open', size, color)

def leader_row(title, value, href=None, h=50, opens=True):
    """List row: title, dotted leader, value, and a chevron when it opens something."""
    inner = (f'<span style="font-family:{SERIF};font-size:21px;line-height:28px;{ELLIPSIS};flex:0 1 auto">{title}</span>'
             f'<span style="flex:1;min-width:24px;margin:0 10px;border-bottom:2px dotted {MID};height:0;position:relative;top:5px"></span>'
             f'<span style="font-family:{SANS};font-size:17px;white-space:nowrap">{value}</span>'
             + (f'<span style="display:flex;margin-left:8px;margin-right:-5px">{chevron(20)}</span>' if opens else ''))
    place = f'width:{CW}px;height:{h}px;flex:none;display:flex;align-items:center;color:{INK};'
    return control(inner, place, href) if opens else f'<div style="{place}">{inner}</div>'

def section(label, x, y, w=CW):
    return box(x, y, w, 22, text(label, 17, SANS, 600, lh=22))

def footnote(x, y, w, s, lines=2):
    return box(x, y, w, 20 * lines, text(s, 15, SERIF, 400, SOFT, True, 20))

# ---------------------------------------------------------------- reading page
def paragraphs(paras, indent_first=False):
    out = ''
    for i, p in enumerate(paras):
        ind = '1.4em' if (i or indent_first) else '0'
        out += f'<p style="margin:0;text-indent:{ind}">{p}</p>'
    return out

HYPHENS = ('some-where', 'morn-ing', 'pa-tient', 'coun-try', 'noth-ing', 'smal-lest', 'crea-tures', 'shad-ow', 'count-ed',
           'car-ried', 'some-thing', 'al-ready', 'rest-less', 'des-ert', 'sur-rounds', 'shel-tered', 'trav-eler', 'hid-den',
           'voic-es', 'en-circled', 'weath-er', 'under-stood', 'foot-prints', 'con-sider', 'Con-sider')

def hyphenate(s):
    """Soft hyphens for the renderer."""
    for w in HYPHENS:
        s = s.replace(w.replace('-', ''), w.replace('-', '\u00ad'))
    return s

def page_text(paras, lines=22):
    st = (f'font-family:{SERIF};font-size:{PAGE_SIZE}px;line-height:{PAGE_LH}px;text-align:justify;'
          f'hyphens:auto;-webkit-hyphens:auto;hyphenate-limit-chars:7 3 3;-webkit-hyphenate-limit-before:3;'
          f'-webkit-hyphenate-limit-after:3;font-variant-numeric:lining-nums;overflow:hidden;box-sizing:border-box;padding:0 12px')    # 12: room for a selection's handles
    return box(M - 12, PAGE_TOP, CW + 24, lines * PAGE_LH, hyphenate(paragraphs(paras)), st)

def page_foot(title=SAMPLE['title'], page=SAMPLE['page']):
    return box(M, 764, CW, 20,
               f'<span style="font-style:italic">{title}</span><span style="font-family:{SANS}">{page}</span>',
               f'display:flex;justify-content:space-between;font-family:{SERIF};font-size:15px;line-height:20px;color:{SOFT}')

def selection(s):
    """Selected run of page text: a grey ground."""
    return (f'<span style="background:{SEL};padding:3px 0;-webkit-box-decoration-break:clone;'
            f'box-decoration-break:clone">{s}</span>')

def scrubber(x, y, w, fraction, ticks=(), h=48, label='Page'):
    """Fills in the direction read, with a knob and chapter ticks. Never captioned with a percent."""
    mid = h / 2
    px = 12 + (w - 24) * fraction
    s = f'<rect x="12" y="{mid-0.5}" width="{w-24}" height="1" fill="{INK}"/>'
    for t in ticks:
        if abs(12+(w-24)*t - px) < 11 + 6:          # a tick must not touch the knob
            continue
        s += f'<rect x="{12+(w-24)*t-0.75:.1f}" y="{mid-7}" width="1.5" height="14" fill="{INK}"/>'
    s += f'<rect x="12" y="{mid-3}" width="{px-12:.1f}" height="6" fill="{INK}"/>'
    s += f'<circle cx="{px:.1f}" cy="{mid}" r="11" fill="{PAPER}" stroke="{INK}" stroke-width="3"/>'
    inp = (f'<input type="range" min="1" max="{SAMPLE["pages"]}" value="{SAMPLE["page"]}" aria-label="{label}" '
           f'style="position:absolute;left:0;top:0;width:{w}px;height:{h}px;margin:0;padding:0;-webkit-appearance:none;'
           f'appearance:none;background:transparent;border:0;outline:0;color:transparent;clip-path:inset(50%)">')
    return box(x, y, w, h, svg(w, h, s) + inp)


# ---------------------------------------------------------------- composites

def pager(page, pages, w=CW):
    """Previous key, "n of N", next key. An end that cannot turn is disabled, never hidden."""
    def turn(name, label, off):
        k = key('', 56, 48, lead=name, aria=label, disabled=off)
        return k.replace(icon(name, 22, FAINT if off else INK), icon(name, 24, FAINT if off else INK))
    count = (f'<span style="font-family:{SERIF};font-style:italic;font-size:19px;line-height:48px;'
             f'font-variant-numeric:lining-nums;white-space:nowrap">{page} of {pages}</span>')
    return row([turn('back', 'Previous page', page <= 1), count, turn('open', 'Next page', page >= pages)],
               16, f'width:{w}px;justify-content:space-between')


def reader_top(marked=False):
    """Top bar of the reader controls: back, the title, bookmark this page. Two square keys, the rule right under them."""
    mark = key('', 48, lead='marked' if marked else 'mark', href='Reader' if marked else 'ReaderMarked',
               aria='Remove bookmark' if marked else 'Bookmark this page')
    title = text(SAMPLE['title'], 21, SERIF, 500, italic=True, lh=48, style='flex:1;text-align:center;' + ELLIPSIS)
    return (box(0, 0, W, line_y(1), style=f'background:{PAPER}') + rule(0, 64, W, 2)
            + box(M, 8, CW, 48, row([key('', 48, lead='back', href='Home', aria='Home'), title, mark], 12)))

# Every 20th chapter and the last (sample pages of 625). Books with 30 chapters or fewer tick every chapter.
TICKS = tuple(p / SAMPLE['pages'] for p in (75, 130, 256, 330, 420, 540, 618))

def reader_panel(ticks=TICKS, line=17):
    """Bottom panel: chapter and page, scrubber, time left, four actions. White from a page line, rule 3 below."""
    y = line_y(line) + 3
    where = row([f'<span style="font-family:{SERIF};font-style:italic;font-size:19px;{ELLIPSIS}">{SAMPLE["chapter"]}</span>',
                 f'<span style="font-family:{SANS};font-size:17px;white-space:nowrap">Page {SAMPLE["page"]} of {SAMPLE["pages"]}</span>'],
                16, 'justify-content:space-between;align-items:baseline;line-height:24px')
    times = row([f'<span>{SAMPLE["chapter_time"]}</span>', '<span>About 7 hours left in book</span>'],
                16, f'justify-content:space-between;font-family:{SANS};font-size:17px;line-height:22px')
    actions = segmented((('contents', 'Contents', 'Contents'), ('search', 'Search', 'BookSearch'),
                         ('marks', 'Bookmarks', 'Bookmarks'), ('type', 'Type', 'Type')), CW, 68, 17)
    return (box(0, y - 3, W, H-y+3, style=f'background:{PAPER}') + rule(0, y, W, 2)
            + box(M, y+12, CW, 24, where)
            + scrubber(36, y+39, 528, SAMPLE['page']/SAMPLE['pages'], ticks=ticks)
            + box(M, y+89, CW, 22, times)
            + box(M, y+124, CW, 68, actions))


def top_sheet(inner, edge):
    """Sheet docked at the top. edge is a page line: white down to it, the 3 rule AIR inside."""
    return box(0, 0, W, edge, style=f'background:{PAPER}') + rule(0, edge - AIR - 3, W, 3) + inner


def lock_words(fraction=SAMPLE['left'], title=SAMPLE['title'], author=SAMPLE['author']):
    """Lockscreen title, author, progress and "if found" line. An unread book says New, as everywhere."""
    size = 40 if len(title) <= 24 else 32
    left = 'New' if fraction >= 1 else f'{round(fraction*100)}% left'
    words = (text(title, size, SERIF, 500, italic=True, lh=size + 6, style=clamp(2) + ';text-wrap:balance')
             + text(author, 20, SERIF, lh=26, style=ELLIPSIS)
             + text(left, 20, SANS, 600, lh=28, style='margin-top:6px'))
    return box(M, 608, CW, 154, words, 'display:flex;flex-direction:column;justify-content:center;text-align:center') + found()

def found():
    return box(M, 768, CW, 20, text(SAMPLE['found'], 14, SANS, color=SOFT, lh=20), 'text-align:center')

# ---------------------------------------------------------------- fields, results, keyboard
def text_field(value, label, w=CW, lead=None, caret=None):
    """The one text field: h56, 1.5 border, radius 6, 14 padding, Piazzolla 21. caret = input width before it."""
    size = f'width:{caret}px;flex:none' if caret else 'flex:1;min-width:0'
    bar = f'<span aria-hidden="true" style="width:2px;height:30px;background:{INK}"></span>' if caret else ''
    return (f'<div style="display:flex;align-items:center;gap:{0 if caret else 12}px;width:{w}px;height:56px;'
            f'box-sizing:border-box;padding:0 14px;border:1.5px solid {INK};border-radius:6px">'
            f'{icon(lead, 24) if lead else ""}<input type="text" value="{value}" aria-label="{label}" '
            f'style="{size};height:52px;margin:0;padding:0;border:0;outline:0;background:transparent;color:{INK};'
            f'font-family:{SERIF};font-size:21px">{bar}</div>')

def sample_page(sel=None):
    """The shared sample page, optionally with one run selected."""
    paras = [RIDGES, QUIET, ALL_A + PICKED + ALL_B]
    if sel:
        assert paras[2].count(sel) == 1
        paras[2] = paras[2].replace(sel, selection(sel))
    return page_text(paras) + page_foot()

def hit(chapter, pg, before, after, h=132, word='shade', href='Reader'):
    head = row([f'<span style="font-style:italic;{ELLIPSIS}">{chapter}</span>', f'<span style="font-family:{SANS};white-space:nowrap">Page {pg}</span>'],
               16, f'justify-content:space-between;font-family:{SERIF};font-size:17px;line-height:22px')
    snip = (f'<span style="display:block;font-family:{SERIF};font-size:19px;line-height:28px;{clamp(2)}">{before}'
            + (f'<span style="font-weight:700;background:{SEL}">{word}</span>' if word else '') + f'{after}</span>')
    inner = (column([head, snip], 8, 'flex:1;min-width:0') +
             f'<span style="display:flex;margin-right:-5px">{chevron(20)}</span>')
    return control(inner, f'width:{CW}px;height:{h}px;flex:none;box-sizing:border-box;display:flex;align-items:center;'
                          f'gap:16px;color:{INK};border-bottom:1px solid {INK};', href)

def cap(label, w=48, h=54, aria=None, ic=None, size=21):
    """Keyboard key: bordered key, Commissioner 600."""
    inner = icon(ic, 24) if ic else label
    return control(inner, f'width:{w}px;height:{h}px;flex:none;display:flex;align-items:center;justify-content:center;'
                          f'border:1.5px solid {INK};border-radius:6px;color:{INK};font-family:{SANS};font-size:{size}px;'
                          f'font-weight:600;line-height:24px;', None, aria)

def keyboard(ok, ok_href):
    """525 wide: 48 caps, 5 gaps."""
    line = lambda items: row(items, 5, 'justify-content:center')
    return column([
        line([cap(c) for c in 'qwertyuiop']),
        line([cap(c) for c in 'asdfghjkl']),
        line([cap('', 74, aria='Shift', ic='shift')] + [cap(c) for c in 'zxcvbnm'] + [cap('', 75, aria='Delete', ic='delete')]),
        line([cap('123', 72, size=17), cap('', 72, aria='Switch keyboard language', ic='globe'),
              cap('Space', 197, size=17), cap('?'),
              key(ok, 116, 54, ok_href, True, size=19)]),
    ], 6)

def keyboard_sheet(line, inner, ok, ok_href):
    """Sheet docked at the bottom, as KOReader's keyboard is. Keyboard at y 552, inner sits above it."""
    top = line_y(line) + 3
    return (box(0, top - 3, W, H - top + 3, style=f'background:{PAPER}') + rule(0, top, W, 3) + inner
            + box(37, 552, 526, 234, keyboard(ok, ok_href)))

def quoted(y, s):
    """The selection, repeated in the sheet because the sheet covers it."""
    return box(M, y, CW, 56, text(f'&#8220;{s}&#8221;', 19, SERIF, italic=True, lh=28, style=clamp(2)))

# ---------------------------------------------------------------- the one gouge-cut hand
def gouge(x1, y1, x2, y2, w, color=PAPER, bend=0.0):
    """A cut: broad where the blade enters, a point where it leaves."""
    dx, dy = x2 - x1, y2 - y1
    L = math.hypot(dx, dy) or 1
    nx, ny = -dy / L, dx / L
    a = (x1 + nx*w/2, y1 + ny*w/2); b = (x1 - nx*w/2, y1 - ny*w/2)
    mx, my = (x1+x2)/2 + nx*bend, (y1+y2)/2 + ny*bend
    return path(f'M{a[0]:.1f} {a[1]:.1f}Q{mx+nx*w*.3:.1f} {my+ny*w*.3:.1f} {x2:.1f} {y2:.1f}'
                f'Q{mx-nx*w*.3:.1f} {my-ny*w*.3:.1f} {b[0]:.1f} {b[1]:.1f}'
                f'Q{x1-dx/L*w*.6:.1f} {y1-dy/L*w*.6:.1f} {a[0]:.1f} {a[1]:.1f}Z', color)


# ---------------------------------------------------------------- the candle (drawn in art.py)
def candle(fraction, w=552, h=576):
    """THE lockscreen's candle, as tall as what is left. fraction = share of the book left, 0..1."""
    return svg(w, h, art.candle_disc(fraction), '0 0 552 576')

def picture(name, w):
    """One of pictures.py, w wide."""
    vw, vh, body = pictures.PICTURES[name]
    return svg(w, round(w * vh / vw), body(), f'0 0 {vw} {vh}')

# ---------------------------------------------------------------- covers (150x225 grid, 2:3)
def _t(x, y, s, size, color=INK, weight=600, italic=False, anchor='middle'):
    return (f'<text x="{x}" y="{y}" text-anchor="{anchor}" font-family="Piazzolla, serif" font-weight="{weight}" '
            f'font-style="{"italic" if italic else "normal"}" font-size="{size}" fill="{color}">{s}</text>')


def _drawn(name, title, author, size, y, ink):
    """A sample book's cover from pictures.py, with its title and author set in type."""
    def art(titled):
        s = pictures.PICTURES[name][2]()
        if titled:
            s += ''.join(_t(75, y + i * (size + 2), l, size, ink, 700) for i, l in enumerate(title))
            s += _t(75, 215, author, 13, INK if name in ('three_body', 'kubernetes') else PAPER, 400, True)
        return s
    return art

def art_secret(titled):
    r = random.Random('secret')
    s = f'<rect width="150" height="225" fill="{PAPER}"/>'
    cx, cy = 75, 128
    for i in range(21):
        a = math.pi*(-.5 + i/20); q = 60 if i % 2 == 0 else 50
        s += gouge(cx+34*math.sin(a), cy-34*math.cos(a), cx+q*math.sin(a), cy-q*math.cos(a), 5, INK)
    s += f'<circle cx="{cx}" cy="{cy}" r="27" fill="{INK}"/>'
    s += path('M0 156L34 122l20 24 24-20 28 30 18-16 26 24v61H0Z')
    for x, y in ((34, 124), (78, 128), (124, 142)):
        for k in range(4):
            s += gouge(x+1+k*3, y+3+k*5, x+12+k*6, y+20+k*9, 4-k*.5)
    for i in range(34):
        x = r.uniform(0, 138); y = r.uniform(188, 220)
        s += gouge(x, y, x+r.uniform(12, 22), y-1, 2.2)
    if titled:
        s += _t(75, 34, 'Монголын', 17, weight=700) + _t(75, 56, 'нууц товчоо', 17, weight=700)
    return s


COVERS = {   # key: (title, author, art); 150 x 225
    'dune':   ('Dune', 'Frank Herbert', _drawn('dune', ('Dune',), 'Frank Herbert', 26, 104, INK)),
    'three':  ('The Three-Body Problem', 'Liu Cixin', _drawn('three_body', ('The Three-Body', 'Problem'), 'Liu Cixin', 16, 171, INK)),
    'guide':  ('The Hitchhiker&#8217;s Guide to the Galaxy', 'Douglas Adams',
               _drawn('guide', ('The Hitchhiker&#8217;s', 'Guide to the', 'Galaxy'), 'Douglas Adams', 14, 34, PAPER)),
    'secret': ('Монголын нууц товчоо', '', art_secret),
    'kubernetes': ('The Kubernetes Book', 'Nigel Poulton', _drawn('kubernetes', ('The Kubernetes', 'Book'), 'Nigel Poulton', 17, 34, INK)),
    'hamming': ('The Art of Doing Science and Engineering', 'Richard W. Hamming',
                _drawn('hamming', ('The Art of Doing', 'Science and', 'Engineering'), 'Richard W. Hamming', 14, 34, PAPER)),
}


def cover(kind, w=150, titled=True):
    """titled=False gives the pictorial cover, for places that print the title beside it."""
    art = COVERS[kind][2](titled)
    bw = min(1.5, 225 / w)          # large renders keep a thin keyline
    s = art + (f'<rect x="{bw/2:.2f}" y="{bw/2:.2f}" width="{150-bw:.2f}" height="{225-bw:.2f}" fill="none" '
               f'stroke="{INK}" stroke-width="{bw:.2f}"/>')
    return svg(w, round(w*1.5), s, '0 0 150 225', 'overflow:hidden')

# ---------------------------------------------------------------- shell
def shell(title, body, ground=PAPER, ink=INK):
    """One static .dc.html artboard, exactly 600x800."""
    return (f'<!doctype html><html lang="en"><head><meta charset="utf-8"><title>KandleOS: {title}</title>'
            f'<script src="./support.js"></script></head><body><x-dc><helmet><link href="{FONTS}" rel="stylesheet">'
            '<style>body{margin:0}a{color:#000}a:hover{color:#000}</style></helmet>'
            f'<div style="width: 600px; height: 800px; box-sizing: border-box; position: relative; overflow: hidden; '
            f'background: {ground}; color: {ink}; font-variant-numeric: lining-nums; font-family: {SERIF}">\n{body}\n</div></x-dc>'
            '<script type="text/x-dc" data-dc-script data-props=\'{"$preview":{"width":600,"height":800}}\'>'
            'class Component extends DCLogic { renderVals() { return {}; } }</script></body></html>\n')
