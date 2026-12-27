"""Correcting a selection in a book, options (canvas page "Text selection"). Run: python3 -B design/select_text.py OUT_DIR"""
import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), 'lib'))
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kandle import *
import ai

PAGE_ALL = ALL_A + PICKED + ALL_B
ROUGH = 'appalling ocean surrounds the verdant land, so in the soul of man there lies one insular Tahiti, full'   # what the first drag caught
HALF = 'appalling ocean surrounds the verdant land, so in the soul of man there lies one insular Tahiti, full of peace and joy, but encompassed by all the horrors'
TO_END = PICKED[PICKED.index('appalling'):]

def at(inner):
    """Hangs inner on this very place in the text, without moving a letter."""
    return f'<span style="position:relative;z-index:2">{inner}</span>'

def bar_mark(side, dot):
    """The end of a selection: a 3 wide bar as high as the ground; with a dot it can be dragged."""
    x = -3 if side == 'start' else 0
    out = f'<span style="position:absolute;left:{x}px;top:-3px;width:3px;height:30px;background:{INK}"></span>'
    if dot:
        y = -11 if side == 'start' else 23
        out += (f'<span style="position:absolute;left:{x - 6.5}px;top:{y}px;width:16px;height:16px;box-sizing:border-box;border-radius:8px;'
                f'background:{INK};border:2px solid {PAPER}"></span>')
    return at(out)

def finger(dx=0, dy=0):
    """Where the finger is, for these drawings only: not part of the screen."""
    return at(f'<span style="position:absolute;left:{dx - 24}px;top:{dy - 12}px;width:48px;height:48px;box-sizing:border-box;'
              f'border-radius:24px;border:2px dashed {MID}"></span>')

def page(sel, ends=None, touch=None, touch_at=(0, 0)):
    """The sample page with sel on grey. ends: None, 'bar' or 'dot'. touch: the word under the finger."""
    a, b = PAGE_ALL.split(sel, 1)
    s = selection(sel)
    if ends:
        s = bar_mark('start', ends == 'dot') + s + bar_mark('end', ends == 'dot')
    para = a + s + b
    if touch == 'end':
        para = a + s + finger(*touch_at) + b
    elif touch:
        # between the letters of the word, so that the ring stands over it
        i = para.index(touch) + len(touch) // 2
        para = para[:i] + finger(*touch_at) + para[i:]
    return page_text([TIGRESS, SUBTLE, para]) + page_foot()

def below(line, inner, h=64):
    """A second bar under the selection, on white that ends between two lines."""
    return box(M, line_y(line), CW, h, style=f'background:{PAPER}') + box(M, line_y(line) + 8, CW, 48, inner)

ABOVE = line_y(SEL_LINE - 2)
UNDER = SEL_LINE + 4

def frame(title, body):
    return shell(f'KandleOS {title}', body)

def loupe(before, after, y=ABOVE):
    """In the pill's place while an end is dragged: the words round it, large, the end in the middle."""
    st = f'position:absolute;top:0;height:49px;width:250px;overflow:hidden;white-space:nowrap;font-family:{SERIF};font-size:30px;line-height:49px;'
    left = (f'<div style="{st}left:0;display:flex;justify-content:flex-end"><span style="background:{SEL};height:37px;line-height:37px;margin-top:6px;'
            f'white-space:pre">{before}</span></div>')
    right = f'<div style="{st}left:251px;white-space:pre">{after}</div>'
    mark = f'<div style="position:absolute;left:249px;top:4px;width:3px;height:41px;background:{INK}"></div>'
    return (box(M, y, CW, 64, style=f'background:{PAPER}')
            + box(M, y + 2, CW, 52, left + right + mark, f'border:1.5px solid {INK};border-radius:6px;background:{PAPER};overflow:hidden'))

# ---------------------------------------------------------------- A. drag the ends: chosen 2026-12-25, built in kandle/ui/select_handles.lua
def drag1():
    return frame('Selected', page(ROUGH, 'dot') + ai.pill(ABOVE))
def drag2():
    return frame('Dragging the end', page(HALF[:-4], 'dot', 'end', (0, 30)) + loupe('ssed by all the hor', 'rors of the half kn'))
def drag3():
    return frame('Both ends moved', page(PICKED, 'dot') + ai.pill(ABOVE))

# ---------------------------------------------------------------- B. tap a word
def tap_bar():
    words = text('Tap a word to move the nearer end', 17, SANS, lh=48)
    return below(UNDER, row([words, key('', 48, 48, 'Reader.dc.html', lead='close', aria='Stop selecting')], 16,
                            'justify-content:space-between;align-items:center'))
def tap1():
    return frame('Tap where it ends', page(ROUGH, 'bar', 'life.') + ai.pill(ABOVE) + tap_bar())
def tap2():
    return frame('Tap where it starts', page(TO_END, 'bar', 'For as', (-14, 0)) + ai.pill(ABOVE) + tap_bar())
def tap3():
    return frame('Both ends moved', page(PICKED, 'bar') + ai.pill(ABOVE) + tap_bar())

# ---------------------------------------------------------------- C. keys that step a word at a time
def step_group(label, less, more, touch=False):
    side = lambda ic, aria, edge: control(icon(ic, 22), f'width:68px;height:45px;flex:none;display:flex;align-items:center;justify-content:center;color:{INK};{edge}', None, aria)
    ring = (f'<span style="position:absolute;right:10px;top:-2px;width:48px;height:48px;box-sizing:border-box;border-radius:24px;border:2px dashed {MID}"></span>' if touch else '')
    return (f'<div role="group" aria-label="{label}" style="position:relative;display:flex;width:244px;height:48px;box-sizing:border-box;flex:none;border:1.5px solid {INK};border-radius:6px;background:{PAPER}">'
            + side('back', less, f'border-right:1px solid {INK}')
            + f'<span style="flex:1;text-align:center;font-family:{SANS};font-size:17px;font-weight:600;line-height:45px">{label}</span>'
            + side('open', more, f'border-left:1px solid {INK}') + ring + '</div>')
def steps(touch=False):
    return below(UNDER, row([step_group('Start', 'Start one word earlier', 'Start one word later'),
                             step_group('End', 'End one word earlier', 'End one word later', touch)], 16))
def step1():
    return frame('Step the ends', page(ROUGH, 'bar') + ai.pill(ABOVE) + steps(True))
def step2():
    return frame('Both ends moved', page(PICKED, 'bar') + ai.pill(ABOVE) + steps())

# ---------------------------------------------------------------- D. grow to a sentence or a paragraph
def sizes(on, w=CW, first='Words'):
    return choice_bar([(first, first, 'font-size:17px'), ('Sentence', 'Whole sentence', 'font-size:17px'),
                       ('Paragraph', 'Whole paragraph', 'font-size:17px')], on, w, 48, 'How much is selected').replace(
                       'box-sizing:border-box;border:1.5px', f'background:{PAPER};box-sizing:border-box;border:1.5px', 1)
def size1():
    return frame('Hold a word', page('insular') + ai.pill(line_y(SEL_LINE)) + below(SEL_LINE + 3, sizes(0, first='Word')))
def size2():
    return frame('Sentence', page(PICKED) + ai.pill(ABOVE) + below(UNDER, sizes(1)))
def size3():
    return frame('Paragraph', page(PAGE_ALL) + ai.pill(line_y(SEL_LINE - 7)) + below(SEL_LINE - 5, sizes(2)))

# ---------------------------------------------------------------- E. drag, tap and sizes together
def all_bar(line, on, first='Words'):
    return below(line, row([sizes(on, 440, first), key('', 48, 48, 'Reader.dc.html', lead='close', aria='Stop selecting')], 16))
def all1():
    return frame('Selected', page(ROUGH, 'dot') + ai.pill(ABOVE) + all_bar(UNDER, 0))
def all2():
    return frame('Sentence', page(PICKED, 'dot') + ai.pill(ABOVE) + all_bar(UNDER, 1))

NEXT_A = 'soul of man there lies one insular Tahiti, full of peace and joy, but encompassed by all the horrors of the half known life.'
SQUID = [
    'Slowly wading through the meadows of brit, the Pequod still held on her way north-eastward towards the island of Java; a gentle air '
    'impelling her keel, so that in the surrounding serenity her three tall tapering masts mildly waved to that languid breeze, as three '
    'mild palms on a plain. And still, at wide intervals in the silvery night, the lonely, alluring jet would be seen.',
    'But one transparent blue morning, when a stillness almost preternatural spread over the sea, however unattended with any stagnant calm; '
    'when the long burnished sun-glade on the waters seemed a golden finger laid across them, enjoining some secrecy; when the slippered '
    'waves whispered together as they softly ran on; in this profound hush of the visible sphere a strange spectre was seen by Daggoo '
    'from the main-mast-head.']
def all3():
    first = selection(NEXT_A) + bar_mark('end', True) + ALL_B
    body = page_text([first]) .replace('height:704px', 'height:160px', 1)
    head = box(M, line_y(7), CW, 64, text('Chapter 59, Squid', 26, SERIF, 500, italic=True, lh=64, style='text-align:center'))
    rest = page_text(SQUID, 13).replace(f'top:{PAGE_TOP}px', f'top:{line_y(9)}px', 1)
    return frame('Next page', body + head + rest + page_foot(page=251)
                 + box(M, 12, CW, 20, text('Starts on page 250', 15, SANS, 600, lh=20))
                 + ai.pill(line_y(3)) + all_bar(5, 1))

ROWS = [
    ('A. Drag the ends (chosen, built)', [('SelDrag1', 'A1. The first drag takes whole words', drag1), ('SelDrag2', 'A2. Then an end, letter by letter', drag2),
                          ('SelDrag3', 'A3. Both ends moved', drag3)]),
    ('B. Tap a word', [('SelTap1', 'B1. Tap the last word you want', tap1), ('SelTap2', 'B2. Tap the first word', tap2), ('SelTap3', 'B3. Both ends moved', tap3)]),
    ('C. Step word by word', [('SelStep1', 'C1. Arrows for each end', step1), ('SelStep2', 'C2. Both ends moved', step2)]),
    ('D. Pick a size', [('SelSize1', 'D1. Hold one word', size1), ('SelSize2', 'D2. Sentence', size2), ('SelSize3', 'D3. Paragraph', size3)]),
    ('E. Drag, tap and sizes together', [('SelAll1', 'E1. The first try, every way to correct it', all1), ('SelAll2', 'E2. One tap on Sentence', all2),
                                         ('SelAll3', 'E3. Page turned, still selecting', all3)]),
]

if __name__ == '__main__':
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    for _, frames in ROWS:
        for name, _, fn in frames:
            with open(os.path.join(out, name + '.dc.html'), 'w') as f:
                f.write(fn())
