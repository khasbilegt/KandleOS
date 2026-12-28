"""The lockscreen in its styles, the start-up pictures, KandleOS in Amazon's library, and sheets of every picture and icon."""
from kandle import *

# ---------------------------------------------------------------- lockscreen
def locked(left):
    return box(24, 24, 552, 576, svg(552, 576, art.candle_disc(left))) + lock_words(left)

def candle():
    return shell('Lockscreen', locked(SAMPLE['left']))

def candle_low():
    return shell('Lockscreen, near the end', locked(.12))

def candle_burning():
    """The candle is as tall as what is left of the book; its light goes down with it."""
    b = box(M, 20, CW, 44, text('From new to the last page', 30, SERIF, 500, italic=True, lh=44)) + rule(M, 76, CW)
    for i, left in enumerate((1, .7, .4, .15, .03, 0)):
        x, y = M + (i % 3) * 176, 100 + (i // 3) * 344
        b += box(x, y, 152, 260, svg(152, 260, art.candle_disc(left), '100 0 352 602'))
        b += box(x, y + 272, 152, 24, text('New' if left == 1 else f'{round(left * 100)}% left' if left else 'Last page', 17, SANS, color=SOFT, lh=24,
                                           style='text-align:center'))
    return shell('The candle burns down', b)

def cover_style():
    title, author, _ = COVERS['guide']
    return shell('Lockscreen, cover', box(108, 24, 384, 576, cover('guide', 384)) + lock_words(1.0, title, author))

def quote_style():
    quote = text('&#8220;' + PICKED + '&#8221;', 34, SERIF, italic=True, lh=50, style='text-align:center;text-wrap:balance;' + clamp(7))
    group = column([f'<div style="display:flex;justify-content:center">{picture("quote_mark", 100)}</div>', quote,
                    text(SAMPLE['chapter'], 17, color=SOFT, lh=22, style='text-align:center')], 20)
    return shell('Lockscreen, quote', box(M, 24, CW, 560, group, 'display:flex;flex-direction:column;justify-content:center')
                 + rule(276, 596, 48) + lock_words())

def plain_style():
    words = (text(SAMPLE['title'], 40, SERIF, 500, italic=True, lh=46) + text(SAMPLE['author'], 20, SERIF, lh=26)
             + f'<div style="width:40px;height:1px;background:{INK};margin:20px auto"></div>' + text(SAMPLE['left_text'], 20, SANS, 600, lh=28))
    return shell('Lockscreen, plain', box(M, 200, CW, 320, words, 'display:flex;flex-direction:column;justify-content:center;text-align:center') + found())

def styles():
    def tile(name, on):
        frame = (f'<span style="display:block;position:relative;width:138px;height:184px">{picture("lock_" + name.lower(), 138)}'
                 f'<span style="position:absolute;left:0;top:0;width:138px;height:184px;box-sizing:border-box;'
                 f'border:{4 if on else 1.5}px solid {INK};border-radius:6px"></span></span>')
        label = (f'<span style="font-family:{SANS};font-size:17px;line-height:22px;font-weight:{700 if on else 400};'
                 f'text-decoration:{"underline" if on else "none"};text-underline-offset:4px;text-decoration-thickness:2px">{name}</span>')
        return control(frame + label, f'display:flex;flex-direction:column;align-items:center;gap:6px;width:138px;height:212px;color:{INK};',
                       label=f'{name} lockscreen' + (', selected' if on else ''), attrs=f'aria-pressed="{"true" if on else "false"}"')
    def switch(name):
        words = f'font-family:{SANS};font-size:17px'
        return (f'<div style="display:flex;align-items:center;justify-content:space-between;width:{CW}px;height:60px;border-bottom:1px solid {INK};'
                f'box-sizing:border-box"><span style="font-family:{SERIF};font-size:21px;white-space:nowrap">{name}</span>'
                + choice_bar([('On', f'{name}: on', words), ('Off', f'{name}: off', words)], 0, 132, 48, name) + '</div>')
    about = column([text('The candle is as tall as what is left of your book.', 17, SERIF, italic=True, lh=24, color=SOFT),
                    key('Send a photo', 138, 48, 'SendPhoto')], 16, 'width:138px;height:184px;justify-content:center')
    b = screen_head('Lockscreen', 'Settings', 'Settings') + box(M + CW - 96, 11, 96, 48, key('Show it', 96, 48, 'Lockscreen'))
    b += box(M, 88, CW, 440, grid([tile(n, n == 'Candle') for n in ('Candle', 'Cover', 'Quote', 'Photo', 'Plain')] + [about], 3, 138, 45, 16))
    b += rule(M, 544, CW) + box(M, 545, CW, 180, column([switch(n) for n in ('Title and author', 'Progress', 'If found line')]))
    return shell('Lockscreen styles', b + footnote(M, 740, CW, 'Change the &#8220;if found&#8221; words on your phone, from the same page as photos.'))

# ---------------------------------------------------------------- starting
def starting(name, title, line, weight=400):
    words = column([text(title, 40, SERIF, 500, italic=True, lh=46), text(line, 20, SANS, weight, lh=28, style='margin-top:6px')])
    return shell(line, box(24, 24, 552, 576, picture(name, 552))
                 + box(M, 608, CW, 154, words, 'display:flex;flex-direction:column;justify-content:center;text-align:center'))

def start_tap(): return starting('candle_unlit', 'KandleOS', 'Tap anywhere for Amazon&#8217;s system', 600)
def start_opening(): return starting('candle_lit', 'KandleOS', 'Opening your library')
def start_amazon(): return starting('candle_out', 'Amazon&#8217;s system', 'Starting. This takes about two minutes.')

def library_cover(w):
    name = ('<text x="300" y="806" text-anchor="middle" font-family="Piazzolla, serif" font-style="italic" font-weight="500" '
            'font-size="112">KandleOS</text>')
    return svg(w, round(w * 1.5), pictures.library_cover() + name + '<path d="M3 3H597V897H3Z" fill="none" stroke="#000" stroke-width="6"/>', '0 0 600 900')

def amazon_library():
    """A sketch of Amazon's library, only to show the KandleOS cover among other books. Not Amazon's own drawing."""
    grey = f'<div style="width:152px;height:228px;box-sizing:border-box;border:1.5px solid {FAINT};background:{TINT}"></div>'
    b = box(M, 24, CW, 32, row([text('Library', 22, SANS, 600, lh=32), text('A sketch, not Amazon&#8217;s own screen', 15, SANS, color=SOFT, lh=32)],
                               12, 'justify-content:space-between'))
    b += rule(M, 68, CW) + box(M, 92, CW, 496, grid([library_cover(152)] + [grey] * 5, 3, 152, 24, 40))
    b += rule(M, 620, CW) + box(M, 636, CW, 80, row([library_cover(52), column([text('KandleOS', 21, SANS, 600, lh=28),
                                                                               text('KandleOS', 17, SANS, color=SOFT, lh=24)], 0)], 20))
    return shell('KandleOS in Amazon&#8217;s library', b + footnote(M, 740, CW, 'As a cover above, and as a row in the list below.', 1))

# ---------------------------------------------------------------- everything drawn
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
    return shell('Pictures', b)

def every_icon():
    b = box(M, 20, CW, 44, text('Icons', 30, SERIF, 500, italic=True, lh=44)) + rule(M, 76, CW)
    for i, n in enumerate(art.ICONS):
        x, y = M + (i % 5) * 101, 96 + (i // 5) * 98
        b += box(x, y, 100, 52, icon(n, 48), 'display:flex;justify-content:center')
        b += box(x, y + 56, 100, 20, text(n.replace('_', ' '), 15, SANS, color=SOFT, lh=20, style='text-align:center'))
    return shell('Icons', b)
