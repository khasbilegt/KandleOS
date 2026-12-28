"""A book: the page, its controls and lists, selecting text, highlights and notes."""
from kandle import *

def reader():
    return shell('Reading, with the controls', page_text(PAGE) + page_foot() + reader_top() + reader_panel())

def reader_marked():
    return shell('Reading, page bookmarked', page_text(PAGE) + page_foot() + reader_top(True) + reader_panel())

def type_panel():
    y = line_y(12) + 3
    def chooser(label, cells, on):
        return row([text(label, 17, SANS, 600, lh=56, style='width:112px;white-space:nowrap'), choice_bar(cells, on, 392, 56, label)], 0)
    sizes = [('A', f'Text size {i + 1} of 5', f'font-family:{SERIF};font-size:{s}px;line-height:32px') for i, s in enumerate((15, 19, 23, 27, 32))]
    words = lambda *ws: [(w, None, f'font-family:{SANS};font-size:17px') for w in ws]
    fonts = [('Piazzolla', None, f'font-family:{SERIF};font-size:18px')] + words('Commissioner', 'Book&#8217;s own')
    rows = column([chooser('Size', sizes, 2), chooser('Font', fonts, 0), chooser('Line spacing', words('Tight', 'Normal', 'Open'), 1),
                   chooser('Margins', words('Narrow', 'Normal', 'Wide'), 1)], 12)
    return shell('Type', sample_page() + box(0, y - 3, W, H - y + 3, style=f'background:{PAPER}') + rule(0, y, W, 2)
                 + box(M, y + 15, CW, 260, rows) + box(M, 724, CW, 56, key('Done', CW, 56, 'Reader', True, size=19)))

CHAPTERS = (   # made up, one to three lines long; page numbers are samples
    (51, 'The Night Wind', 161), (52, 'The Hawk', 169), (53, 'A Meeting', 173),
    (54, 'The Smuggler&#8217;s Story', 181), (55, 'Of the Unreliable Maps of the Desert', 223),
    (56, ('Of the Less Unreliable Maps of the Desert,', 'and the True Accounts of Its Crossings'), 233),
    (57, ('Of Sand in Boots; in Bread; in Engines;', 'in Clocks; in Letters; in Mountains;', 'in Stars'), 240),
    (58, 'Shade', 245), (59, 'Footprints', 251), (60, 'The Rope', 256))

def chapter_row(n, title, pg, current=False):
    """One line 56 high. A long title takes more lines (+24 each): leader and page sit on the last."""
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
                   'Reader', None, 'aria-current="location"' if current else '')

def contents():
    return shell('Contents', screen_head('Contents') + box(M, 84, CW, 624, column([chapter_row(n, t, p, n == 58) for n, t, p in CHAPTERS]))
                 + rule(M, 720, CW) + box(M, 732, CW, 48, pager(6, 14)))

HITS = (   # written for KandleOS, as every sample page
    ('Chapter 58, Shade', 246, '&#8230;where the cliff leaned out far enough to keep a strip of ', ' over the path until the middle of the day&#8230;'),
    ('Chapter 58, Shade', 246, '&#8230;and they rested in the ', ' without speaking, because speaking costs water.'),
    ('Chapter 59, Footprints', 251, 'They went from ', ' to shade, and where there was none they went quickly&#8230;'),
    ('Chapter 73, The Last Rock before the Open Sand', 309, '&#8230;the only ', ' for a day&#8217;s walk in any direction, and somebody was sitting in it&#8230;'))

def book_search():
    b = screen_head('Search') + box(M, 88, CW, 56, row([text_field('shade', 'Search in this book', 440, lead='search'),
                                                        key('', 48, 56, lead='close', aria='Clear search')], 16))
    b += box(M, 160, CW, 22, text('9 results in Dune', 17, SANS, 600, lh=22)) + box(M, 193, CW, 528, column([hit(*h) for h in HITS]))
    return shell('Search in the book', b + box(M, 732, CW, 48, pager(1, 3)))

MARKS = (
    ('Chapter 1, First Light', 3, 'The desert was awake before anybody else. It had moved the path in the night, not far, only far enough to be noticed&#8230;'),
    ('Chapter 58, Shade', 245, 'By the third hour they had learned to walk without a rhythm, and to say nothing that could wait for the evening&#8230;'),
    ('Chapter 58, Shade', 250, 'Consider how patient the sand is; how it keeps its true shape out of sight&#8230;'),
    ('Chapter 59, Footprints', 251, 'They went from shade to shade, and where there was none they went quickly and did not look back&#8230;'))

def bookmarks():
    b = screen_head('Bookmarks') + box(M, 84, CW, 528, column([hit(c, p, t, '', word='') for c, p, t in MARKS]))
    b += box(M, 690, CW, 20, text('Hold an entry to remove it.', 15, SERIF, color=SOFT, italic=True, lh=20, style='text-align:center'))
    return shell('Bookmarks', b + rule(M, 720, CW) + box(M, 732, CW, 48, pager(1, 1)))

# ---------------------------------------------------------------- selecting
PASSAGE = ALL_A + PICKED + ALL_B
FIRST = 'restless desert surrounds the sheltered cliff, so in every traveler there lies one hidden sietch, full'   # what the first drag caught
LONGER = PICKED[PICKED.index('restless'):PICKED.index('ther of a life')]

def at(inner):
    """Hangs inner on this very place in the text, without moving a letter."""
    return f'<span style="position:relative;z-index:2">{inner}</span>'

def handle(side):
    """The end of a selection: a bar as high as the line, and a dot to drag, on top at the start and below at the end."""
    x, y = (-3, -11) if side == 'start' else (0, 23)
    return at(f'<span style="position:absolute;left:{x}px;top:-3px;width:3px;height:30px;background:{INK}"></span>'
              f'<span style="position:absolute;left:{x - 6.5}px;top:{y}px;width:16px;height:16px;box-sizing:border-box;border-radius:8px;'
              f'background:{INK};border:2px solid {PAPER}"></span>')

def selecting(run, finger=False):
    """The sample page with run selected, between its two handles. finger: where it is, for the drawing only."""
    a, b = PASSAGE.split(run, 1)
    ring = at(f'<span style="position:absolute;left:-24px;top:18px;width:48px;height:48px;box-sizing:border-box;border-radius:24px;'
              f'border:2px dashed {MID}"></span>') if finger else ''
    return page_text([RIDGES, QUIET, a + handle('start') + selection(run) + handle('end') + ring + b]) + page_foot()

ACTIONS = (('explain', 'Explain', 'Asking'), ('translate', 'Translate', 'Translate'), ('ask', 'Ask', 'Ask'),
           ('highlight', 'Highlight', 'Highlighted'), ('note', 'Note', 'NoteWrite'))

def pill(actions, line, size=22, pad=18, wide=False):
    """One bar, the icon beside the word: as wide as its words, or the whole width once it needs that."""
    cells = ''.join(control(icon(ic, size) + f'<span style="white-space:nowrap">{w}</span>',
                            f'padding:0 {pad}px;height:45px;display:flex;align-items:center;justify-content:center;gap:{6 if wide else 8}px;color:{INK};'
                            f'font-family:{SANS};font-size:17px;font-weight:600;line-height:21px;' + ('flex:1 1 auto;' if wide else '')
                            + (f'border-left:1px solid {INK}' if i else ''), to) for i, (ic, w, to) in enumerate(actions))
    bar = f'<div style="display:flex;{"width:100%;" if wide else ""}border:1.5px solid {INK};border-radius:6px;background:{PAPER};box-sizing:border-box">{cells}</div>'
    return box(M, line_y(line), CW, 64, f'<div style="padding:8px {0 if wide else 8}px;background:{PAPER};{"width:100%" if wide else ""}">{bar}</div>',
               'display:flex;justify-content:center')

def full_pill(line=SEL_LINE - 2):
    return pill(ACTIONS, line, 20, 4, True)

def loupe(before, after, y):
    """In the pill's place while an end is dragged: the words round it, large, the end in the middle."""
    st = f'position:absolute;top:0;height:49px;width:250px;overflow:hidden;white-space:nowrap;font-family:{SERIF};font-size:30px;line-height:49px;'
    left = (f'<div style="{st}left:0;display:flex;justify-content:flex-end"><span style="background:{SEL};height:37px;line-height:37px;margin-top:6px;'
            f'white-space:pre">{before}</span></div>')
    right = f'<div style="{st}left:251px;white-space:pre">{after}</div>'
    mark = f'<div style="position:absolute;left:249px;top:4px;width:3px;height:41px;background:{INK}"></div>'
    return (box(M, y, CW, 64, style=f'background:{PAPER}')
            + box(M, y + 2, CW, 52, left + right + mark, f'border:1.5px solid {INK};border-radius:6px;background:{PAPER};overflow:hidden'))

def select_first():
    return shell('Selecting, the first drag', selecting(FIRST) + full_pill())

def select_end():
    return shell('Selecting, dragging an end', selecting(LONGER, True) + loupe('led by all the wea', 'ther of a life half', line_y(SEL_LINE - 2)))

def select_done():
    return shell('Selecting, both ends moved', selecting(PICKED) + full_pill())

def select_word():
    return shell('Holding a word', selecting('sietch') + full_pill(SEL_LINE))

def select_without_ai():
    return shell('Selecting, AI off', selecting(PICKED) + pill(ACTIONS[3:], SEL_LINE - 2))

# ---------------------------------------------------------------- highlights and notes
def highlighted_page():
    line = (f'<span style="text-decoration:underline;text-decoration-thickness:2px;text-underline-offset:5px;'
            f'text-decoration-skip-ink:none">{PICKED}</span>')
    return page_text([RIDGES, QUIET, ALL_A + line + ALL_B]) + page_foot()

def highlighted():
    return shell('Tapping a highlight', highlighted_page()
                 + pill((('note', 'Add note', 'NoteWrite'), ('close', 'Remove highlight', 'Reader')), SEL_LINE - 2))

def writing(heading, words, ok, ok_href, cancel):
    """The sheet with the keyboard: the selection again, over a field of three lines."""
    top = line_y(7) + 3
    field = (f'<div style="width:{CW}px;height:112px;box-sizing:border-box;border:1.5px solid {INK};border-radius:6px;padding:12px 12.5px;'
             f'font-family:{SERIF};font-size:21px;line-height:28px">{words}<span style="display:inline-block;width:2px;height:24px;'
             f'margin-left:2px;vertical-align:-4px;background:{INK}"></span></div>')
    head = row([text(heading, 30, SERIF, 500, italic=True, lh=48), key('Cancel', 108, href=cancel)], 16, 'justify-content:space-between')
    return keyboard_sheet(7, box(M, top + 16, CW, 48, head) + quoted(top + 76, PICKED) + box(M, top + 144, CW, 112, field), ok, ok_href)

def note_write():
    return shell('Writing a note', sample_page(PICKED) + writing('Note', 'The calm inside', 'Save', 'Highlighted', 'SelectDone'))
