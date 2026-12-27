"""The word and AI flow (canvas page "Words and AI"). Run: python3 design/ai.py OUT_DIR"""
import os, re, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), 'lib'))
from kandle import *
import set2

KEY_GAP = 28                       # white below the last key row of every sheet
NOTE = 'Claude. Uses nothing past this page.'

def edge_for(body_h):
    """The first page line that leaves room for heading, body, keys and the gap under them."""
    need = 76 + body_h + 24 + 56 + KEY_GAP
    n = 0
    while line_y(n) < need:
        n += 1
    return line_y(n)

def ends(edge, keys):
    """One row of 56 high keys, equal widths; the last one is black."""
    w = (CW - 16 * (len(keys) - 1)) / len(keys)
    size = 19 if len(keys) < 3 else 17
    out = [key(label, f'{w:.2f}'.rstrip('0').rstrip('.'), 56, href, i == len(keys) - 1, lead=ic, size=size)
           for i, (label, ic, href) in enumerate(keys)]
    return box(M, edge - KEY_GAP - 56, CW, 56, row(out, 16))

def sheet(heading, body, body_h, keys, right=''):
    edge = edge_for(body_h)
    return top_sheet(box(M, 16, CW, 48, row([heading, right], 16, 'justify-content:space-between;align-items:center'))
                     + box(M, 76, CW, body_h, body) + ends(edge, keys), edge)

def h1(s):
    return text(s, 30, SERIF, 500, italic=True, lh=48, style=ELLIPSIS)

def prose(paras):
    return f'<div style="font-family:{SERIF};font-size:19px;line-height:28px">{paragraphs(paras)}</div>'

def box_gap(h):
    return f'<div style="height:{h}px"></div>'

def small(s):
    return text(s, 15, SANS, color=SOFT, lh=20)

def over(title, inner, sel=PICKED):
    return shell(f'KandleOS {title}', sample_page(sel) + inner)

# ---------------------------------------------------------------- a word
def word_explain():
    a = ['Here it means &#8220;like an island&#8221;. The calm place in a person is cut off on every side, as Tahiti '
         'is by the sea. It does not carry today&#8217;s sense of narrow-minded.']
    return over('Word, explained', sheet(h1('insular'), column([prose(a), small(NOTE)], 12), 84 + 32, ANSWER_KEYS), 'insular')

def word_translate():
    a = ['<b>арлын, арал мэт</b><br>Энэ өгүүлбэрт: далайгаар хүрээлэгдсэн арал шиг тусгаар.']
    return over('Word, translated', sheet(h1('insular'), column([prose(a), small(NOTE)], 12), 84 + 32, ANSWER_KEYS, language_key()),
                'insular')

# ---------------------------------------------------------------- a passage
ANSWER_KEYS = [('Ask', 'ask', 'AiAsk.dc.html'), ('Save note', 'note', 'Highlighted.dc.html'), ('Close', None, 'Reader.dc.html')]

def pill(y):
    acts = (('explain', 'Explain', 'AiAsking'), ('translate', 'Translate', 'AiTranslate'), ('ask', 'Ask', 'AiAsk'),
            ('highlight', 'Highlight', 'HighlightedB'), ('note', 'Note', 'Note'))
    cells = ''.join(control(icon(ic, 20) + f'<span style="white-space:nowrap">{w}</span>',
                            f'padding:0 4px;height:45px;flex:1 1 auto;display:flex;align-items:center;justify-content:center;gap:6px;'
                            f'color:{INK};font-family:{SANS};font-size:17px;font-weight:600;line-height:21px;'
                            + (f'border-left:1px solid {INK}' if i else ''), f'{h}.dc.html')
                    for i, (ic, w, h) in enumerate(acts))
    return (box(M, y, CW, 64, style=f'background:{PAPER}')
            + box(M, y + 8, CW, 48, cells, f'display:flex;border:1.5px solid {INK};border-radius:6px;background:{PAPER}'))

def select():
    return over('Text selected', pill(line_y(SEL_LINE - 2)))

def select_off():
    """The pill as wide as its two words."""
    cells = ''.join(control(icon(ic, 22) + f'<span>{w}</span>', f'padding:0 18px;height:45px;display:flex;align-items:center;gap:8px;'
                            f'color:{INK};font-family:{SANS};font-size:17px;font-weight:600;line-height:21px;'
                            + (f'border-left:1px solid {INK}' if i else ''), f'{h}.dc.html')
                    for i, (ic, w, h) in enumerate((('highlight', 'Highlight', 'HighlightedB'), ('note', 'Note', 'Note'))))
    bar = (f'<div style="display:flex;justify-content:center"><div style="padding:8px;background:{PAPER}"><div style="display:flex;'
           f'border:1.5px solid {INK};border-radius:6px;background:{PAPER}">{cells}</div></div></div>')
    return over('Text selected, AI off', box(M, line_y(SEL_LINE - 2), CW, 64, bar))

def word():
    return over('Word held', pill(line_y(SEL_LINE)), 'insular')

def waiting(title, heading, words):
    """The sheet while nothing has arrived: heading, one line, one key."""
    edge = line_y(3)
    return over(title, top_sheet(box(M, 16, CW, 48, row([h1(heading), key('Cancel', 108, href='AiSelect.dc.html')], 16,
                'justify-content:space-between')) + box(M, 76, CW, 28, text(words, 19, SERIF, lh=28)), edge))

def asking():
    return waiting('Asking', 'Explain', 'Asking Claude')

LONG = ['Ishmael turns the map of the world inward. Tahiti, a lush island in the Pacific, stands for a small calm place '
        'inside a person. Around it lies everything frightening that we only half understand, as the ocean lies around the land.',
        'His warning is simple: once you leave that calm place, you cannot go back to it.']

def explain():
    return over('Explain', sheet(h1('Explain'), column([prose(LONG), small(NOTE)], 12), 6 * 28 + 32, ANSWER_KEYS))

def explain_long():
    """The tallest sheet: at most 80% of the screen, 12 lines here, then a pager."""
    a = ['Ishmael has just shown that the sea is cruel under a lovely surface. Now he asks you to see the same shape in '
         'yourself: a small island of peace, with deep and unknown water on every side.',
         'Tahiti stood for paradise to sailors of his time. Calling it &#8220;insular&#8221; says two things at once: it is an '
         'island, and it is cut off. The peace is real, but it is small, and it depends on staying where you are.',
         'The horrors of the half known life are not named. They are whatever you sense in yourself and do not look at '
         'for long, as a sailor knows that something moves under the boat. He does not tell you to be brave and dive.']
    foot = row([small(NOTE), pager(1, 2, 200)], 16, 'justify-content:space-between;align-items:center;height:48px')
    return over('Explain, long answer', sheet(h1('Explain'), column([prose(a), foot], 8), 12 * 28 + 56, ANSWER_KEYS))

def language_key():
    return key('Монгол', 140, 48, 'AiTranslateInto.dc.html', trail='choose', aria='Translate into: Монгол')

def translate():
    a = ['Энэ аймшигт далай ногоон газрыг хүрээлдэг шиг хүний сэтгэлд амар амгалан, баяр баясгалангаар дүүрэн ганцхан Таити '
         'арал оршдог боловч түүнийг хагас дутуу танигдсан амьдралын бүх аймшиг хүрээлж байдаг.']
    return over('Translate', sheet(h1('Translate'), column([prose(a), small(NOTE)], 12), 4 * 28 + 32, ANSWER_KEYS, language_key()))

QUESTION = 'Is Tahiti a real place here?'

def question_field():
    """Three lines; Enter asks."""
    return (f'<div style="width:{CW}px;height:112px;box-sizing:border-box;border:1.5px solid {INK};border-radius:6px;padding:12px 12.5px;'
            f'font-family:{SERIF};font-size:21px;line-height:28px">{QUESTION}<span style="display:inline-block;width:2px;height:24px;'
            f'margin-left:2px;vertical-align:-4px;background:{INK}"></span></div>')

def ask():
    line = 7
    top = line_y(line) + 3
    inner = (box(M, top + 16, CW, 48, row([h1('Ask'), key('Cancel', 108, href='AiSelect.dc.html')], 16, 'justify-content:space-between'))
             + quoted(top + 76, PICKED)
             + box(M, top + 144, CW, 112, question_field()))
    return over('Ask', keyboard_sheet(line, inner, 'Ask', 'AiAnswer.dc.html'))

def answer():
    a = ['Yes and no. Tahiti is a real island, and Melville had been there. But here it is a picture for the one peaceful '
         'part of a person, not a place Ishmael plans to visit.']
    q = text(QUESTION, 23, SERIF, 500, italic=True, lh=48, style=ELLIPSIS)
    keys = [('Ask more', 'ask', 'AiAsk.dc.html')] + ANSWER_KEYS[1:]
    return over('Answer', sheet(q, column([prose(a), small(NOTE)], 12), 3 * 28 + 32, keys))

# ---------------------------------------------------------------- looking things up
def foot(words, label, href):
    """Under an answer that looked something up: who answers, and the key to what it used."""
    return row([small(words), key(label, 140, 48, href + '.dc.html', trail='open')], 16,
               'justify-content:space-between;align-items:center;height:48px')

def asked(question):
    return text(question, 23, SERIF, 500, italic=True, lh=48, style=ELLIPSIS)

MORE_KEYS = [('Ask more', 'ask', 'AiAsk.dc.html')] + ANSWER_KEYS[1:]

def searching_book():
    return waiting('Searching this book', 'Ask', 'Searching the pages you have read')

def searching_web():
    return waiting('Searching the web', 'Ask', 'Searching the web')

def from_book():
    a = ['Queequeg is the harpooner Ishmael meets at the Spouter-Inn, where they have to share a bed. Ishmael fears him at '
         'first, then calls him his bosom friend. He comes from Rokovoko, an island on no map, where his father is king.']
    return over('Answer from the book', sheet(asked('Who is Queequeg?'), column([prose(a), foot(NOTE, '3 pages', 'AiPlaces')], 8),
                                              4 * 28 + 56, MORE_KEYS))

PLACES = (   # Gutenberg 2701, copied exactly. Pages are samples.
    ('Chapter 4, The Counterpane', 28, 'Upon waking next morning about daylight, I found Queequeg&#8217;s arm thrown over me in the '
     'most loving and affectionate manner.'),
    ('Chapter 10, A Bosom Friend', 53, 'Through all his unearthly tattooings, I thought I saw the traces of a simple honest heart&#8230;'),
    ('Chapter 12, Biographical', 59, 'Queequeg was a native of Rokovoko, an island far away to the West and South. It is not down in '
     'any map; true places never are.'))

def places():
    rows_ = column([hit(c, p, t, '', word='') for c, p, t in PLACES])
    return over('Pages used', sheet(h1('In this book'), rows_, 3 * 132, [('Answer', 'back', 'AiFromBook.dc.html'), ANSWER_KEYS[2]]))

def from_web():
    a = ['Brit is the tiny floating life that right whales feed on, mostly copepods about as big as a grain of rice. They gather '
         'in swarms thick enough to color the sea. Melville&#8217;s yellow meadows were most likely one of these.']
    return over('Answer from the web', sheet(asked('What is brit?'), column([prose(a), foot('Claude. Searched the web.', '3 sources', 'AiSources')], 8),
                                             4 * 28 + 56, MORE_KEYS))

def source(title, address):
    words = column([text(title, 21, SERIF, lh=28, style=ELLIPSIS), text(address, 15, SANS, color=SOFT, lh=20, style=ELLIPSIS)], 4,
                   'flex:1;min-width:0')
    return control(words + f'<span style="display:flex;margin-right:-5px">{chevron(20)}</span>',
                   f'width:{CW}px;height:76px;flex:none;box-sizing:border-box;display:flex;align-items:center;gap:16px;color:{INK};'
                   f'border-bottom:1px solid {INK};', 'AiSource.dc.html')

def sources():
    rows_ = column([source('Right whale', 'en.wikipedia.org'), source('Copepod', 'en.wikipedia.org'),
                    source('Calanus finmarchicus', 'en.wikipedia.org')])
    return over('Sources', sheet(h1('Sources'), rows_, 3 * 76, [('Answer', 'back', 'AiFromWeb.dc.html'), ANSWER_KEYS[2]]))

def source_open():
    """There is no browser here: the page opens on the phone."""
    code = f'<div style="display:flex;justify-content:center">{set2.qr(7)}</div>'
    where = text('en.wikipedia.org/wiki/Right_whale', 17, SANS, 600, lh=22, style='text-align:center;' + ELLIPSIS)
    body = column([prose(['To read this page, point your phone&#8217;s camera at the code.']), code, where], 16)
    return over('A source', sheet(h1('Right whale'), body, 56 + 16 + 203 + 16 + 22, [('Sources', 'back', 'AiSources.dc.html'), ANSWER_KEYS[2]]))

# ---------------------------------------------------------------- a note, to read
NOTE_KEYS = [('Edit', None, 'Note.dc.html'), ('Remove', None, 'Reader.dc.html'), ('Close', None, 'Reader.dc.html')]

def over_note(title, inner):
    """The highlight stays underlined, as on the page."""
    line = (f'<span style="text-decoration:underline;text-decoration-thickness:2px;text-underline-offset:5px;'
            f'text-decoration-skip-ink:none">{PICKED}</span>')
    return shell(f'KandleOS {title}', page_text([TIGRESS, SUBTLE, ALL_A + line + ALL_B]) + page_foot() + inner)

def note_words():
    return f'<div style="height:28px">{text("&#8220;" + PICKED + "&#8221;", 19, SERIF, italic=True, lh=28, style=ELLIPSIS)}</div>'

def read_note():
    a = ['The calm inside. Compare what Father Mapple says about Jonah.']
    return over_note('A note', sheet(h1('Note'), column([note_words(), prose(a)], 12), 28 + 12 + 2 * 28, NOTE_KEYS))

def read_note_long():
    """A saved answer, say: the same sheet, up to 80% of the screen, then a pager."""
    a = ['Ishmael has just shown that the sea is cruel under a lovely surface. Now he asks you to see the same shape in '
         'yourself: a small island of peace, with deep and unknown water on every side.',
         'Tahiti stood for paradise to sailors of his time. Calling it &#8220;insular&#8221; says two things at once: it is an '
         'island, and it is cut off. The peace is real, but it is small, and it depends on staying where you are.',
         'The horrors of the half known life are not named. They are whatever you sense in yourself and do not look at for long.']
    turn = row([pager(1, 2, 200)], 16, 'justify-content:flex-end;height:48px')
    return over_note('A long note', sheet(h1('Note'), column([note_words(), column([prose(a), turn], 8)], 12), 28 + 12 + 11 * 28 + 56, NOTE_KEYS))

# ---------------------------------------------------------------- when it cannot
def cannot(title, words, lines, action):
    return over(title, sheet(h1('Explain'), prose([words]), 28 * lines, [action, ('Close', None, 'Reader.dc.html')]))

def no_wifi():
    return cannot('Wi-Fi is off', 'Wi-Fi is off. Explain needs it.', 1, ('Turn on Wi-Fi', None, 'AiAsking.dc.html'))

def no_key():
    return cannot('No key yet', 'Explain, Translate and Ask need a key from an AI service. You add it once, from your phone.', 2,
                  ('Add a key', 'add', 'AiKey.dc.html'))

def bad_key():
    return cannot('Key refused', 'Claude did not accept your key. It may be mistyped, removed or out of credit.', 2,
                  ('Change key', None, 'AiKey.dc.html'))

def failed():
    return cannot('No answer', 'Claude did not answer.', 1, ('Try again', None, 'AiAsking.dc.html'))

# ---------------------------------------------------------------- settings
def rows(y, items, h=50):
    return box(M, y, CW, h * len(items), column([leader_row(t, v, href=l and l + '.dc.html', h=h) for t, v, l in items]))

def settings():
    b = tabs('Settings', False)
    b += rows(84, [('Theme', 'Paper', 'AiTheme'), ('Wi-Fi', 'Harbour', 'Settings'), ('Add books', 'From your phone', 'AddBooks'), ('Lockscreen', 'Candle', 'LockPicker'),
                    ('AI', 'Claude', 'AiSettings'),
                    ('Sleep after', '15 minutes', 'SleepAfter'), ('Time zone', 'Ulaanbaatar', 'AiMain'),
                    ('Software update', 'Version 0.4.0', 'Update')])
    b += rule(M, 492, CW) + rows(500, [('Restart or turn off', '', 'AiPower')])
    return shell('KandleOS Settings', b)

def theme():
    """Four big samples: each is the page as that theme sets it."""
    b = screen_head('Theme', 'Settings', 'AiMain.dc.html')
    cells = []
    for name, t in THEMES.items():
        on = name == 'paper'
        edge = 4 if on else 1.5
        words = (f'<div style="font-family:{t["face"]};font-weight:{t["weight"]};font-size:{t["size"]}px;line-height:{t["lh"]}px;color:{t["fg"]};'
                 f'height:{(224 // t["lh"]) * t["lh"]}px;overflow:hidden">{SUBTLE}</div>')
        tile = (f'<div style="width:244px;height:256px;box-sizing:border-box;padding:{16 - edge}px;border:{edge}px solid {INK};border-radius:6px;'
                f'background:{t["bg"]};overflow:hidden">{words}</div>')
        label = (f'<div style="display:flex;align-items:center;gap:8px;height:32px;font-family:{SANS};font-size:17px;font-weight:{700 if on else 400}">'
                 f'{t["name"]}{icon("check", 20) if on else ""}</div>')
        cells.append(control(tile + label, f'display:block;width:244px;height:292px;color:{INK};', 'AiMain.dc.html', t['name']))
    return shell('KandleOS Theme', b + box(M, 96, CW, 608, grid(cells, 2, 244, 16, 24)))

def power():
    top = 84 + 6 * 50 + 1                # between two rows of Settings
    ks = column([key('Restart', CW, 56, size=19), key('Turn off', CW, 56, size=19),
                 key('Restart into Amazon&#8217;s system', CW, 56, size=19)], 16)
    sheet_ = (box(0, top - 3, W, H - top + 3, style=f'background:{PAPER}') + rule(0, top, W, 3)
              + box(M, top + 24, CW, 48, h1('Restart or turn off')) + box(M, top + 92, CW, 200, ks)
              + box(M, 800 - KEY_GAP - 56, CW, 56, key('Cancel', CW, 56, 'AiMain.dc.html', True, size=19)))
    base = re.search(r'font-family: \'Piazzolla\', serif">\n(.*)\n</div></x-dc>', settings(), re.S).group(1)
    return shell('KandleOS Restart or turn off', base + sheet_)

def power_bar(on, targets=('AiSettings', 'AiOff')):
    """On | Off, as on the Wi-Fi page."""
    def cell(label, here, href, first):
        mark = f'<span style="position:absolute;inset:4px;border:3px solid {INK};border-radius:4px"></span>' if here else ''
        return control(mark + label, f'position:relative;flex:1 1 0;height:53px;display:flex;align-items:center;justify-content:center;'
                       f'color:{INK};font-family:{SANS};font-size:17px;font-weight:{700 if here else 400};line-height:22px;'
                       + ('' if first else f'border-left:1px solid {INK}'), href + '.dc.html')
    return box(M, 88, CW, 56, cell('On', on, targets[0], True) + cell('Off', not on, targets[1], False),
               f'display:flex;border:1.5px solid {INK};border-radius:6px')

def ai_off():
    b = screen_head('AI', 'Settings', 'AiMain.dc.html') + power_bar(False)
    b += rows(156, [('Key', 'Saved', 'AiKey')]) + rule(M, 216, CW)
    b += box(M, 234, CW, 56, prose(['AI is off. Selected text shows only Highlight and Note, and nothing is sent.']))
    return shell('KandleOS AI off', b)

def ai_settings():
    b = screen_head('AI', 'Settings', 'AiMain.dc.html') + power_bar(True)
    b += rows(156, [('Service', 'Claude', 'AiService'), ('Key', 'Saved', 'AiKey'), ('Translate into', 'Монгол', 'AiTranslateInto'),
                   ('Answer in', 'English', 'AiTranslateInto'), ('Web search', 'On', 'AiWebSearch')])
    b += rule(M, 416, CW) + section('What is sent', M, 434)
    b += box(M, 464, CW, 168, prose(['The text you selected, a few sentences around it, the book&#8217;s title and author, and '
                                     'what you ask. To answer from the book, also short passages from pages you have read. '
                                     'Nothing is sent before you tap Explain, Translate or Ask.']))
    return shell('KandleOS AI', b)

def web_search():
    b = screen_head('Web search', 'AI', 'AiSettings.dc.html') + power_bar(True, ('AiWebSearch', 'AiWebSearch'))
    b += box(M, 164, CW, 224, prose(['Explain and Ask may look something up when Claude needs it. Translate never does.',
                                     'Claude writes the search words from what you selected and asked. A search takes a few seconds '
                                     'longer and adds a few cents to the cost of the answer.']))
    return shell('KandleOS Web search', b)

def option(label, sub, on, href):
    subh = f'<span style="font-family:{SANS};font-size:15px;color:{SOFT};margin-left:auto">{sub}</span>' if sub else ''
    inner = (f'<span style="font-family:{SERIF};font-size:21px;font-weight:{700 if on else 400};white-space:nowrap">{label}</span>'
             + subh + (icon('check', 24) if on else ''))
    pad = 13 if on else 16
    return control(inner, f'display:flex;align-items:center;justify-content:{"flex-start" if sub else "space-between"};gap:12px;width:{CW}px;'
                          f'height:60px;flex:none;padding:0 {pad}px;border:{4 if on else 1.5}px solid {INK};border-radius:6px;color:{INK};',
                   href + '.dc.html')

def pick(title, back, href, options, on=0):
    return shell(f'KandleOS {title}', screen_head(title, back, href + '.dc.html')
                 + box(M, 96, CW, 72 * len(options), column([option(a, s, i == on, href) for i, (a, s) in enumerate(options)], 12)))

def service():
    return pick('Service', 'AI', 'AiSettings', [('Claude', ''), ('ChatGPT', ''), ('Gemini', ''), ('Other', 'An address and a model name')])

def translate_into():
    return pick('Translate into', 'AI', 'AiSettings', [(x, '') for x in ('Монгол', 'English', 'Русский', '中文', '日本語', '한국어', 'Deutsch')])

def ai_key():
    b = screen_head('Claude key', 'AI', 'AiSettings.dc.html')
    b += set2.center('Point your phone&#8217;s camera at this code,', 88, 19, SERIF, lh=28)
    b += set2.center('then paste your key on the page that opens.', 116, 19, SERIF, lh=28)
    b += box(170, 164, 261, 261, set2.qr())
    b += rule(M, 456, CW)
    b += set2.center('Or type this address on your phone', 476, 17, weight=600, lh=22)
    b += set2.center('192.168.1.24:8765', 502, 36, SANS, 600, lh=44)
    b += set2.center('Then enter this code', 566, 17, weight=600, lh=22)
    b += set2.center('4827', 592, 56, SANS, 600, lh=68, style='letter-spacing:14px;padding-left:14px')
    b += box(M, 712, CW, 60, prose(['The key stays on this Kindle, in its own file. Send it over a Wi-Fi network you trust.']))
    return shell('KandleOS Claude key', b)

# name, title, function, by row
ROWS = [
    ('A word', [('AiWord', 'Hold a word', word), ('AiWordExplain', 'Explain the word here', word_explain),
                ('AiWordTranslate', 'Translate the word here', word_translate)]),
    ('A passage', [('AiSelect', 'Text selected', select), ('AiSelectOff', 'Text selected, AI off', select_off), ('AiAsking', 'Asking', asking), ('AiExplain', 'Explain', explain),
                   ('AiExplainLong', 'Explain, long answer', explain_long), ('AiTranslate', 'Translate', translate),
                   ('AiAsk', 'Ask', ask), ('AiAnswer', 'Your question answered', answer)]),
    ('When it cannot', [('AiNoWifi', 'Wi-Fi is off', no_wifi), ('AiNoKey', 'No key yet', no_key),
                        ('AiBadKey', 'Key refused', bad_key), ('AiFailed', 'No answer', failed)]),
    ('Settings', [('AiMain', 'Settings', settings), ('AiTheme', 'Theme', theme), ('AiPower', 'Restart or turn off', power), ('AiSettings', 'AI', ai_settings), ('AiOff', 'AI off', ai_off),
                  ('AiService', 'Service', service), ('AiKey', 'Add a key', ai_key), ('AiTranslateInto', 'Translate into', translate_into)]),
    ('Looking things up', [('AiSearchingBook', 'Searching this book', searching_book), ('AiFromBook', 'Answered from the book', from_book),
                           ('AiPlaces', 'The pages it used', places), ('AiSearchingWeb', 'Searching the web', searching_web),
                           ('AiFromWeb', 'Answered from the web', from_web), ('AiSources', 'Its sources', sources),
                           ('AiSource', 'Open a source on your phone', source_open), ('AiWebSearch', 'Web search, in Settings', web_search)]),
    ('Reading a note', [('AiNote', 'Tap a highlight with a note', read_note), ('AiNoteLong', 'A long note', read_note_long)]),
]

if __name__ == '__main__':
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    for _, frames in ROWS:
        for name, _, fn in frames:
            with open(os.path.join(out, name + '.dc.html'), 'w') as f:
                f.write(fn())
