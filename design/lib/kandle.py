"""KandleOS design module: tokens, components, covers, the candle, the page shell.

Pure functions that return HTML/SVG strings. Nothing runs on import.
Extend without editing: add to ICONS / COVERS / THEMES, or call register_icon /
register_cover. SYSTEM.md holds the rules; this file holds the numbers.
"""
import math, os, random, sys
from html import escape
sys.path.append(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'v1'))
import art as drawn, pictures

# ---------------------------------------------------------------- tokens
W, H = 600, 800
M = 48                      # side margin on every screen
CW = W - 2 * M              # 504 content width
TAB_H = 72                  # running head with tabs
TOUCH = 48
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
def css(**kw):
    return ';'.join(f"{k.replace('_', '-')}:{v}" for k, v in kw.items())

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

# ---------------------------------------------------------------- icons (28 grid, drawn in design/v1/art.py)
ICONS = {name: (lambda c, body=body: body.replace('#000', c)) for name, body in drawn.ICONS.items()}

# Drawn newer on the design canvas than by these scripts: the scripts leave them alone.
CANVAS_WINS = {'Highlighted', 'Library', 'LockPicker', 'Main', 'NoWifi', 'Settings'}

def register_icon(name, draw):
    """draw(colour) -> svg markup on a 28x28 grid. An icon of the final set keeps its final drawing."""
    if name not in drawn.ICONS:
        ICONS[name] = draw

def icon(name, size=24, color=INK):
    return svg(size, size, ICONS[name](color), '0 0 28 28')

# ---------------------------------------------------------------- controls
_RESET = 'margin:0;padding:0;box-sizing:border-box;text-decoration:none;cursor:pointer;border-radius:0;'

def control(inner, style='', href=None, label=None, attrs=''):
    """The only way to make something tappable: <a> if it leads to a drawn screen, else <button>."""
    aria = (f' aria-label="{escape(label)}"' if label else '') + (f' {attrs}' if attrs else '')
    if href:
        return f'<a href="{href}"{aria} style="{_RESET}{style}">{inner}</a>'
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

def tabs(active):
    """Running head: Home, Library, Settings. The only places that are tabs."""
    out = ''
    for name, href, w in (('Home', 'Main.dc.html', 64), ('Library', 'Library.dc.html', 80), ('Settings', 'Settings.dc.html', 92)):
        on = name == active
        out += (f'<a href="{href}"{" aria-current=" + chr(34) + "page" + chr(34) if on else ""} '
                f'style="display:flex;align-items:center;width:{w}px;height:60px;box-sizing:border-box;'
                f'text-decoration:none;color:{INK if on else SOFT};font-family:{SERIF};font-size:22px;'
                f'font-weight:{500 if on else 400};font-style:{"italic" if on else "normal"};'
                f'border-bottom:3px solid {INK if on else PAPER}">{name}</a>')
    return (box(M, 11, 316, 60, out, 'display:flex;gap:28px', 'nav') + rule(M, TAB_H - 1, CW))

def screen_head(title, back='Back', href='Reader.dc.html'):
    """The one head below the tabs: Back key named for where it goes, centred title, hairline at y 71."""
    side = f'display:flex;justify-content:flex-end;width:{HEAD_KEY}px;flex:none'
    bar = row([key(back, HEAD_KEY, href=href, lead='back'),
               f'<div style="flex:1;min-width:0;font-family:{SERIF};font-style:italic;font-weight:500;font-size:22px;'
               f'line-height:48px;text-align:center;{ELLIPSIS}">{title}</div>',
               f'<div style="{side}"></div>'],
              12, f'width:{CW}px')
    return box(M, 11, CW, 48, bar) + rule(M, TAB_H - 1, CW)

def chevron(size=20, color=INK):
    return icon('open', size, color)

def leader_row(title, value, sub='', href=None, w=CW, h=52, size=21):
    """List row that opens: title, 2-unit dotted #555 leader, value, chevron. Drop sub when the title is long."""
    subh = (f'<span style="font-family:{SERIF};font-style:italic;font-size:17px;color:{SOFT};'
            f'white-space:nowrap;margin-left:10px">{sub}</span>') if sub else ''
    inner = (f'<span style="font-family:{SERIF};font-size:{size}px;line-height:28px;{ELLIPSIS};flex:0 1 auto">{title}</span>{subh}'
             f'<span style="flex:1;min-width:24px;margin:0 10px;border-bottom:2px dotted {MID};height:0;position:relative;top:5px"></span>'
             f'<span style="font-family:{SANS};font-size:17px;white-space:nowrap">{value}</span>'
             f'<span style="display:flex;margin-left:8px;margin-right:-5px">{chevron(20)}</span>')
    return control(inner, f'width:{w}px;height:{h}px;flex:none;display:flex;align-items:center;color:{INK};', href)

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
          f'-webkit-hyphenate-limit-after:3;font-variant-numeric:lining-nums;overflow:hidden')
    return box(M, PAGE_TOP, CW, lines * PAGE_LH, hyphenate(paragraphs(paras)), st)

def page_foot(title=SAMPLE['title'], page=SAMPLE['page']):
    return box(M, 764, CW, 20,
               f'<span style="font-style:italic">{title}</span><span style="font-family:{SANS}">{page}</span>',
               f'display:flex;justify-content:space-between;font-family:{SERIF};font-size:15px;line-height:20px;color:{SOFT}')

def selection(s):
    """Selected run of page text: grey ground only. KOReader has no draggable handles."""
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

def theme_tile(theme, w=117, h=96, on=False):
    t = THEMES[theme]
    edge = f'{4 if on else 1.5}px solid {INK}'
    aa = (f'<span style="display:flex;align-items:center;justify-content:center;width:{w}px;height:{h}px;'
          f'box-sizing:border-box;border:{edge};border-radius:6px;background:{t["bg"]};color:{t["fg"]};'
          f'font-family:{t["face"]};font-size:{t["aa"]}px;font-weight:{t["weight"]}">Aa</span>')
    name = (f'<span style="font-family:{SANS};font-size:17px;line-height:22px;font-weight:{700 if on else 400};'
            f'text-decoration:{"underline" if on else "none"};text-underline-offset:4px;text-decoration-thickness:2px">{t["name"]}</span>')
    return control(aa + name, f'display:flex;flex-direction:column;align-items:center;gap:6px;width:{w}px;height:{h+28}px;color:{INK};',
                   None, f'{t["name"]} theme' + (', selected' if on else ''), f'aria-pressed="{"true" if on else "false"}"')

# ---------------------------------------------------------------- composites
def book_cell(kind, status, href=None, w=132):
    """Library cell: cover, two-line title slot, status."""
    title = COVERS[kind][0]
    h = round(w*1.5) + 74
    inner = (cover(kind, w)
             + f'<span style="display:block;height:44px;margin-top:6px;font-family:{SERIF};font-size:17px;line-height:22px;{clamp(2)}">{title}</span>'
             + f'<span style="display:block;font-family:{SANS};font-size:17px;line-height:20px;margin-top:4px;color:{SOFT}">{status}</span>')
    return control(inner, f'display:flex;flex-direction:column;width:{w}px;height:{h}px;color:{INK};', href, f'{title}, {status}')

def pager(page, pages, w=CW):
    """Previous key, "n of N", next key. An end that cannot turn is disabled, never hidden."""
    def turn(name, label, off):
        k = key('', 56, 48, lead=name, aria=label, disabled=off)
        return k.replace(icon(name, 22, FAINT if off else INK), icon(name, 24, FAINT if off else INK))
    count = (f'<span style="font-family:{SERIF};font-style:italic;font-size:19px;line-height:48px;'
             f'font-variant-numeric:lining-nums;white-space:nowrap">{page} of {pages}</span>')
    return row([turn('back', 'Previous page', page <= 1), count, turn('open', 'Next page', page >= pages)],
               16, f'width:{w}px;justify-content:space-between')

def reader_top(title=SAMPLE['title'], home='Main.dc.html', marked=False):
    """Top bar of the reader controls. Ends just short of line 1. The right key bookmarks this page."""
    mark = key('', 48, lead='marked' if marked else 'mark', href='Reader.dc.html' if marked else 'Marked.dc.html',
               aria='Remove bookmark' if marked else 'Bookmark this page')
    bar = row([key('Home', HEAD_KEY, href=home, lead='back'),
               f'<div style="flex:1;min-width:0;font-family:{SERIF};font-style:italic;font-weight:500;font-size:21px;'
               f'line-height:48px;text-align:center;{ELLIPSIS}">{title}</div>',
               f'<div style="display:flex;justify-content:flex-end;width:{HEAD_KEY}px">{mark}</div>'],
              12, f'width:{CW}px')
    return (box(0, 0, W, line_y(1), style=f'background:{PAPER}') + rule(0, line_y(1) - AIR - 2, W, 2)
            + box(M, 11, CW, 48, bar))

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
    actions = segmented((('contents', 'Contents', 'Contents.dc.html'), ('search', 'Search', 'Search.dc.html'),
                         ('marks', 'Bookmarks', 'Bookmarks.dc.html'), ('type', 'Type', 'Type.dc.html')), CW, 68, 17)
    return (box(0, y - 3, W, H-y+3, style=f'background:{PAPER}') + rule(0, y, W, 2)
            + box(M, y+12, CW, 24, where)
            + scrubber(36, y+39, 528, SAMPLE['page']/SAMPLE['pages'], ticks=ticks)
            + box(M, y+89, CW, 22, times)
            + box(M, y+124, CW, 68, actions))

SELECTION_ACTIONS = (('explain', 'Explain', 'Explain.dc.html'), ('translate', 'Translate', 'Translate.dc.html'),
                     ('ask', 'Ask', 'Ask.dc.html'), ('highlight', 'Highlight', 'Highlighted.dc.html'),
                     ('note', 'Note', 'Note.dc.html'))

def selection_bar(first_line, last_line=None, actions=SELECTION_ACTIONS):
    """56 high, centred in the two lines above the selection; below it if there is no room above."""
    y = line_y(first_line - 2) if first_line >= 2 else line_y((last_line or first_line) + 1)
    return box(0, y, W, 2 * PAGE_LH, style=f'background:{PAPER}') + box(M, y + 4, CW, 56, segmented(actions, CW, 56, 17))

def followup(question, w=CW, h=51, href='Waiting.dc.html'):
    """Suggested question row in the AI sheet."""
    return control(f'<span style="font-family:{SERIF};font-style:italic;font-size:19px;{ELLIPSIS}">{question}</span>{chevron(20)}',
                   f'display:flex;align-items:center;justify-content:space-between;gap:12px;width:{w}px;height:{h}px;'
                   f'flex:none;border-bottom:1px solid {INK};color:{INK};', href)

def top_sheet(inner, edge):
    """Sheet docked at the top. edge is a page line: white down to it, the 3 rule AIR inside."""
    return box(0, 0, W, edge, style=f'background:{PAPER}') + rule(0, edge - AIR - 3, W, 3) + inner

def sheet_head(heading, right='', face_italic=True):
    """Heading 30/48 at y 16, one optional key at the right."""
    return box(M, 16, CW, 48, row([text(heading, 30, SERIF, 500, italic=face_italic, lh=48), right],
                                  16, 'justify-content:space-between;align-items:center'))

def sheet_ends(edge, left, right):
    """Two 244x56 keys at edge-84."""
    return box(M, edge - 84, CW, 56, row([left, right], 16))

SHEET_EDGE = line_y(SEL_LINE - 1)          # 492 visible: the sheet over the sample selection

def ai_sheet(heading, answer, followups, edge, service='Claude', pages=None, close='Reader.dc.html', head_key=None):
    """Answer sheet docked at the top. edge = line_y(n) just above the selection.

    answer = list of paragraphs. pages = (page, total) adds the pager, for answers that overflow.
    Used by Explain and Translate. The footer flows 12 under the answer; spare space falls below it.
    """
    if head_key is None:
        head_key = key('Ask your own', 154, lead='ask', href='Ask.dc.html')
    asks_h = 51 * len(followups) + (1 if followups else 0)
    body_h = edge - 76 - 84 - asks_h - 12
    body = f'<div style="font-family:{SERIF};font-size:19px;line-height:28px;font-variant-numeric:lining-nums">{paragraphs(answer)}</div>'
    note = text(f'{service}. Uses nothing past this page.', 15, SANS, color=SOFT, lh=20)
    foot = row([note] + ([pager(*pages, w=220)] if pages else []), 16,
               f'justify-content:space-between;align-items:center;height:{48 if pages else 20}px')
    asks = column([followup(q) for q in followups], 0, f'border-top:1px solid {INK}') if followups else ''
    ends = sheet_ends(edge, key('Save as note', 244, 56, lead='note', size=19),
                      key('Close', 244, 56, close, True, size=19))
    return top_sheet(sheet_head(heading, head_key)
                     + box(M, 76, CW, body_h, column([body, foot], 12), 'overflow:hidden')
                     + (box(M, edge - 84 - 12 - asks_h, CW, asks_h, asks) if followups else '')
                     + ends, edge)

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

def hit(chapter, pg, before, after, h=132, word='shade', href='Reader.dc.html'):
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

def keyboard(ok='Ask', ok_href='Waiting.dc.html'):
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

def flame(cx, base, h, color=PAPER, core=INK):
    w = h * .46; t = base - h
    s = path(f'M{cx+h*.04:.1f} {t:.1f}C{cx+w*.12:.1f} {t+h*.3:.1f} {cx+w*.62:.1f} {t+h*.44:.1f} {cx+w*.5:.1f} {t+h*.72:.1f}'
             f'C{cx+w*.42:.1f} {t+h*.92:.1f} {cx+w*.2:.1f} {base:.1f} {cx:.1f} {base:.1f}'
             f'C{cx-w*.3:.1f} {base:.1f} {cx-w*.52:.1f} {t+h*.9:.1f} {cx-w*.5:.1f} {t+h*.68:.1f}'
             f'C{cx-w*.46:.1f} {t+h*.42:.1f} {cx+w*.02:.1f} {t+h*.32:.1f} {cx+h*.04:.1f} {t:.1f}Z', color)
    if core:
        s += path(f'M{cx+h*.01:.1f} {t+h*.36:.1f}C{cx+w*.02:.1f} {t+h*.56:.1f} {cx+w*.27:.1f} {t+h*.66:.1f} {cx+w*.22:.1f} {t+h*.8:.1f}'
                  f'C{cx+w*.18:.1f} {t+h*.93:.1f} {cx-w*.22:.1f} {t+h*.93:.1f} {cx-w*.23:.1f} {t+h*.78:.1f}'
                  f'C{cx-w*.22:.1f} {t+h*.62:.1f} {cx:.1f} {t+h*.55:.1f} {cx+h*.01:.1f} {t+h*.36:.1f}Z', core)
    return s

# ---------------------------------------------------------------- the candle (drawn in design/v1/art.py)
def candle(fraction, w=552, h=576):
    """THE lockscreen's candle, as tall as what is left. fraction = share of the book left, 0..1."""
    return svg(w, h, drawn.candle_disc(fraction), '0 0 552 576')

def picture(name, w):
    """One of design/v1/pictures.py, w wide."""
    vw, vh, body = pictures.PICTURES[name]
    return svg(w, round(w * vh / vw), body(), f'0 0 {vw} {vh}')

# ---------------------------------------------------------------- covers (150x225 grid, 2:3)
def _t(x, y, s, size, color=INK, weight=600, italic=False, anchor='middle'):
    return (f'<text x="{x}" y="{y}" text-anchor="{anchor}" font-family="Piazzolla, serif" font-weight="{weight}" '
            f'font-style="{"italic" if italic else "normal"}" font-size="{size}" fill="{color}">{s}</text>')

def _plate(y, h, lines):
    s = f'<rect x="0" y="{y}" width="150" height="{h}" fill="{PAPER}"/>'
    s += f'<rect x="0" y="{y+h if y < 100 else y-2}" width="150" height="2" fill="{INK}"/>'
    return s + lines

def _drawn(name, title, author, size, y, ink):
    """A sample book's cover from design/v1/pictures.py, with its title and author set in type."""
    def art(titled):
        s = pictures.PICTURES[name][2]()
        if titled:
            s += ''.join(_t(75, y + i * (size + 2), l, size, ink, 700) for i, l in enumerate(title))
            s += _t(75, 215, author, 13, PAPER if name != 'three_body' else INK, 400, True)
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

def art_crime(titled):
    """A shuttered window with one lit pane. Untitled, the window takes the whole cover."""
    r = random.Random('crime')
    s = f'<rect width="150" height="225" fill="{PAPER}"/>'
    # window in its own 80x124 space
    w = path('M1 2Q40 -1 79 1L81 62Q79 100 80 123Q42 121 0 124L-1 60Z')
    def shutter(x, y, ww, hh):
        out, n = '', int(hh // 8)
        for k in range(n):
            yy = y + 3 + k*(hh-6)/n
            out += gouge(x+ww-3 - r.uniform(0, 3), yy + r.uniform(-1, 1), x+3 + r.uniform(0, 5), yy+5 + r.uniform(-1, 1), 2.6)
        return out
    for x, y, ww, hh in ((4, 5, 33, 33), (43, 5, 33, 33), (4, 44, 33, 33), (4, 83, 33, 35), (43, 83, 33, 35)):
        w += shutter(x, y, ww, hh)
    w += path('M43 44Q59 42 76 45L75 77Q60 76 43 78Z', PAPER)
    w += flame(59.5, 67, 22, INK, PAPER) + path('M55.5 67h8l1 10h-10Z')
    w += path('M-10 121Q40 119 90 122L88 132Q40 129 -8 133Z')
    # light spilling from the lit pane, over the wall
    if titled:
        s += f'<g transform="translate(35 62)">{w}</g>'
        for x, y, ln in ((24, 200, 46), (82, 201, 40)):
            s += gouge(x + ln, y, x, y+1, 2.4, INK)
        s += _t(75, 34, 'Преступление', 17, weight=700) + _t(75, 54, 'и наказание', 17, weight=700)
        s += _t(75, 219, 'Достоевский', 16, weight=500)
    else:
        s += f'<g transform="translate(27 14) scale(1.2)">{w}</g>'
        for a in (-96, -55, 55, 96):                     # light round the flame, inside the pane
            t = math.radians(a)
            px, py = 27 + 1.2*59.5, 14 + 1.2*56
            s += gouge(px + 11*math.sin(t), py - 13*math.cos(t), px + 18*math.sin(t), py - 19*math.cos(t), 2.6, INK)
        for x, y, ln in ((20, 188, 44), (78, 186, 52), (40, 198, 62), (112, 199, 22), (18, 209, 28), (64, 210, 50)):
            s += gouge(x + ln, y, x, y+1, 2.8, INK)
    return s

def art_walden(titled):
    r = random.Random('walden')
    s = f'<rect width="150" height="225" fill="{PAPER}"/>'
    def fir(x, foot, h):
        t = path(f'M{x-1.6} {foot}L{x} {foot-h}L{x+1.6} {foot}Z')
        n = int(h/6)
        for i in range(n):
            y = foot - h + 7 + i*(h-12)/n; sp = 4 + 17*(i+1)/n
            for side in (-1, 1):
                t += gouge(x, y-3, x+side*(sp+r.uniform(-2, 2)), y+6+r.uniform(-1, 2), 5.5, INK, -side*2)
        return t
    s += fir(30, 154, 82) + fir(62, 154, 52) + fir(124, 154, 70)
    s += path('M82 154v-20l13-12 13 12v20Z') + f'<rect x="91" y="140" width="8" height="10" fill="{PAPER}"/>'
    s += f'<rect x="0" y="154" width="150" height="71" fill="{INK}"/>'
    for row, y in enumerate((164, 175, 188, 203)):
        x = -6 + (row % 2)*17
        while x < 150:
            s += gouge(x, y, x+r.uniform(18, 30), y-1, 3.6-row*.4); x += 38
    if titled:
        s += _t(75, 34, 'Walden', 20, weight=700) + _t(75, 54, 'Thoreau', 16, weight=400, italic=True)
    return s

def art_pride(titled):
    s = f'<rect width="150" height="225" fill="{PAPER}"/>'
    s += f'<rect x="7" y="7" width="136" height="211" fill="none" stroke="{INK}" stroke-width="4"/>'
    s += f'<rect x="13" y="13" width="124" height="199" fill="none" stroke="{INK}" stroke-width="1"/>'
    s += _t(75, 128, '&amp;', 68, weight=400, italic=True)
    if titled:
        s += _t(75, 34, 'Pride', 20, weight=700) + _t(75, 164, 'Prejudice', 20, weight=700)
        s += _t(75, 198, 'Jane Austen', 16, weight=400, italic=True)
    return s

def art_anna(titled):
    s = f'<rect width="150" height="225" fill="{INK}"/>'
    s += f'<rect x="10" y="10" width="130" height="205" fill="none" stroke="{PAPER}" stroke-width="1.5"/>'
    if titled:
        s += _t(75, 34, 'Анна', 20, PAPER, 700) + _t(75, 56, 'Каренина', 20, PAPER, 700)
        s += _t(75, 205, 'Лев Толстой', 16, PAPER, 400, True)
    # a horizon, two rails running to it, sleepers that stick out past the rails
    hz = 86
    for x1, x2 in ((18, 66), (132, 84)):
        s += gouge(x1, hz, x2, hz+1, 3.6)
    s += gouge(43, 186, 72.5, hz+2, 6) + gouge(107, 186, 77.5, hz+2, 6)
    for y, rail, over, wd in ((174, 29, 15, 6), (153, 23, 12, 4.8), (135, 18, 9, 3.8), (120, 13, 7, 3), (108, 9.5, 5, 2.4), (98, 6.5, 4, 1.9)):
        s += gouge(75-rail-over, y+.5, 75+rail+over, y-.5, wd)
    return s

COVERS = {   # key: (title, author, art)
    'dune':   ('Dune', 'Frank Herbert', _drawn('dune', ('Dune',), 'Frank Herbert', 26, 104, INK)),
    'three':  ('The Three-Body Problem', 'Liu Cixin', _drawn('three_body', ('The Three-Body', 'Problem'), 'Liu Cixin', 16, 171, INK)),
    'guide':  ('The Hitchhiker&#8217;s Guide to the Galaxy', 'Douglas Adams',
               _drawn('guide', ('The Hitchhiker&#8217;s', 'Guide to the', 'Galaxy'), 'Douglas Adams', 14, 34, PAPER)),
    'secret': ('Монголын нууц товчоо', '', art_secret),
    'pride':  ('Pride and Prejudice', 'Jane Austen', art_pride),
    'crime':  ('Преступление и наказание', 'Достоевский', art_crime),
    'walden': ('Walden', 'Henry D. Thoreau', art_walden),
    'anna':   ('Анна Каренина', 'Лев Толстой', art_anna),
}

def register_cover(key_, title, author, art):
    """art(titled) -> svg markup on a 150x225 grid, pure black and white, cut with gouge()."""
    COVERS[key_] = (title, author, art)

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
    return (f'<!doctype html><html lang="en"><head><meta charset="utf-8"><title>{title}</title>'
            f'<script src="./support.js"></script></head><body><x-dc><helmet><link href="{FONTS}" rel="stylesheet">'
            '<style>body{margin:0}a{color:#000}a:hover{color:#000}</style></helmet>'
            f'<div style="width: 600px; height: 800px; box-sizing: border-box; position: relative; overflow: hidden; '
            f'background: {ground}; color: {ink}; font-variant-numeric: lining-nums; font-family: {SERIF}">\n{body}\n</div></x-dc>'
            '<script type="text/x-dc" data-dc-script data-props=\'{"$preview":{"width":600,"height":800}}\'>'
            'class Component extends DCLogic { renderVals() { return {}; } }</script></body></html>\n')
