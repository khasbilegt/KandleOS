"""Asking the page: Explain, Translate and Ask in a sheet over the book, and the note sheet, which is the same one."""
from kandle import *
from phone import qr
from reading import highlighted_page, writing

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

def small(s):
    return text(s, 15, SANS, color=SOFT, lh=20)

def over(title, inner, sel=PICKED):
    return shell(title, sample_page(sel) + inner)

ANSWER_KEYS = [('Ask', 'ask', 'Ask'), ('Save note', 'note', 'Highlighted'), ('Close', None, 'Reader')]
MORE_KEYS = [('Ask more', 'ask', 'Ask')] + ANSWER_KEYS[1:]

# ---------------------------------------------------------------- a word
def word_explain():
    a = ['A sietch is a Fremen settlement: a cave community cut into the rock, where people live out of the heat and keep '
         'their water. Here it is a picture for the calm place inside a person.']
    return over('Word, explained', sheet(h1('sietch'), column([prose(a), small(NOTE)], 12), 84 + 32, ANSWER_KEYS), 'sietch')

def word_translate():
    a = ['<b>сиетч, агуйн суурин</b><br>Цөлийн Фремен ард түмний хаданд ухсан, нуугдмал суурин.']
    return over('Word, translated', sheet(h1('sietch'), column([prose(a), small(NOTE)], 12), 84 + 32, ANSWER_KEYS, language_key()),
                'sietch')

# ---------------------------------------------------------------- a passage
def waiting(title, heading, words):
    """The sheet while nothing has arrived: heading, one line, one key."""
    edge = line_y(3)
    return over(title, top_sheet(box(M, 16, CW, 48, row([h1(heading), key('Cancel', 108, href='SelectDone')], 16,
                'justify-content:space-between')) + box(M, 76, CW, 28, text(words, 19, SERIF, lh=28)), edge))

def asking():
    return waiting('Asking', 'Explain', 'Asking Claude')

LONG = ['The passage turns the desert inward. A sietch, a Fremen settlement cut into the rock, stands for a small calm place '
        'inside a person. Around it lies everything we only half understand, as the open sand lies around the cliff.',
        'The warning is simple: remember the way, because nothing outside will remember it for you.']

def explain():
    return over('Explain', sheet(h1('Explain'), column([prose(LONG), small(NOTE)], 12), 6 * 28 + 32, ANSWER_KEYS))

def explain_long():
    """The tallest sheet: at most 80% of the screen, 12 lines here, then a pager."""
    a = ['The page has just shown that the desert hides its true shape under a soft surface. Now it asks you to see the same '
         'in yourself: a small place of shade, with open and unknown sand on every side.',
         'A sietch is where the Fremen live and store their water. Calling it &#8220;hidden&#8221; says two things at once: it is '
         'safe, and it is hard to find. The calm is real, but it is small, and you have to know the way back to it.',
         'The weather of a life half understood is not named. It is whatever you sense in yourself and do not look at for '
         'long, as a traveler knows that something moves under the sand. Nobody tells you to be brave and dig.']
    foot = row([small(NOTE), pager(1, 2, 200)], 16, 'justify-content:space-between;align-items:center;height:48px')
    return over('Explain, long answer', sheet(h1('Explain'), column([prose(a), foot], 8), 12 * 28 + 56, ANSWER_KEYS))

def language_key():
    return key('Монгол', 140, 48, 'TranslateInto', trail='choose', aria='Translate into: Монгол')

def translate():
    a = ['Энэ амаргүй цөл хоргодох хадан хясааг хүрээлдэг шиг аянчин бүрийн дотор ус, намуухан яриагаар дүүрэн ганц нууц '
         'суурин оршдог ч түүнийг хагас дутуу ойлгосон амьдралын бүх салхи шуурга хүрээлж байдаг.']
    return over('Translate', sheet(h1('Translate'), column([prose(a), small(NOTE)], 12), 4 * 28 + 32, ANSWER_KEYS, language_key()))

QUESTION = 'Is a sietch a real place?'

def asked(question):
    return text(question, 23, SERIF, 500, italic=True, lh=48, style=ELLIPSIS)

def ask():
    return over('Ask', writing('Ask', QUESTION, 'Ask', 'Answer', 'SelectDone'))

def answer():
    a = ['In the story, yes: the Fremen live in them, deep in the rock. But here it is a picture for the one quiet part of a '
         'person, not a place on the map.']
    return over('Your question answered', sheet(asked(QUESTION), column([prose(a), small(NOTE)], 12), 3 * 28 + 32, MORE_KEYS))

# ---------------------------------------------------------------- looking things up
def foot(words, label, href):
    """Under an answer that looked something up: who answers, and the key to what it used."""
    return row([small(words), key(label, 140, 48, href, trail='open')], 16,
               'justify-content:space-between;align-items:center;height:48px')

def searching_book():
    return waiting('Searching this book', 'Ask', 'Searching the pages you have read')

def searching_web():
    return waiting('Searching the web', 'Ask', 'Searching the web')

def from_book():
    a = ['Stilgar leads the Fremen of Sietch Tabr. He is careful with strangers and exact about water, and his people follow '
         'him because he is fair. He takes Paul and Jessica in after they cross the desert.']
    return over('Answer from the book', sheet(asked('Who is Stilgar?'), column([prose(a), foot(NOTE, '3 pages', 'FromBookPages')], 8),
                                              4 * 28 + 56, MORE_KEYS))

PLACES = (   # written for KandleOS, as every sample page
    ('Chapter 4, The Long Shadow', 28, 'Stilgar counted the water twice, wrote nothing down, and told them how far they would '
     'walk that night.'),
    ('Chapter 10, Two Strangers', 53, 'They waited on the rock until Stilgar lifted his hand, and only then did anybody speak&#8230;'),
    ('Chapter 12, Counted Water', 59, 'It was said of Stilgar that he had never raised his voice under a roof, and that nobody '
     'had needed him to.'))

def places():
    rows_ = column([hit(c, p, t, '', word='') for c, p, t in PLACES])
    return over('Pages used', sheet(h1('In this book'), rows_, 3 * 132, [('Answer', 'back', 'FromBook'), ANSWER_KEYS[2]]))

def from_web():
    a = ['Wind lifts grains of sand up the gentle side of a dune and drops them over the steep one. Grain by grain the whole '
         'dune walks downwind. Small ones can move tens of meters in a year; large ones are much slower.']
    return over('Answer from the web', sheet(asked('Do dunes really move?'), column([prose(a), foot('Claude. Searched the web.', '3 sources', 'Sources')], 8),
                                             4 * 28 + 56, MORE_KEYS))

def source(title, address):
    words = column([text(title, 21, SERIF, lh=28, style=ELLIPSIS), text(address, 15, SANS, color=SOFT, lh=20, style=ELLIPSIS)], 4,
                   'flex:1;min-width:0')
    return control(words + f'<span style="display:flex;margin-right:-5px">{chevron(20)}</span>',
                   f'width:{CW}px;height:76px;flex:none;box-sizing:border-box;display:flex;align-items:center;gap:16px;color:{INK};'
                   f'border-bottom:1px solid {INK};', 'Source')

def sources():
    rows_ = column([source('Dune', 'en.wikipedia.org'), source('Barchan', 'en.wikipedia.org'),
                    source('Saltation (geology)', 'en.wikipedia.org')])
    return over('Sources', sheet(h1('Sources'), rows_, 3 * 76, [('Answer', 'back', 'FromWeb'), ANSWER_KEYS[2]]))

def source_open():
    """There is no browser here: the page opens on the phone."""
    code = f'<div style="display:flex;justify-content:center">{qr(7)}</div>'
    where = text('en.wikipedia.org/wiki/Dune', 17, SANS, 600, lh=22, style='text-align:center;' + ELLIPSIS)
    body = column([prose(['To read this page, point your phone&#8217;s camera at the code.']), code, where], 16)
    return over('A source', sheet(h1('Dune'), body, 56 + 16 + 203 + 16 + 22, [('Sources', 'back', 'Sources'), ANSWER_KEYS[2]]))

# ---------------------------------------------------------------- a note, to read
NOTE_KEYS = [('Edit', None, 'NoteWrite'), ('Remove', None, 'Reader'), ('Close', None, 'Reader')]

def note_words():
    return f'<div style="height:28px">{text("&#8220;" + PICKED + "&#8221;", 19, SERIF, italic=True, lh=28, style=ELLIPSIS)}</div>'

def read_note():
    a = ['The calm inside. Compare the page about the cool rooms.']
    return shell('Reading a note', highlighted_page() + sheet(h1('Note'), column([note_words(), prose(a)], 12), 28 + 12 + 2 * 28, NOTE_KEYS))

def read_note_long():
    """A saved answer, say: the same sheet, up to 80% of the screen, then a pager."""
    a = ['The page has just shown that the desert hides its true shape under a soft surface. Now it asks you to see the same '
         'in yourself: a small place of shade, with open and unknown sand on every side.',
         'A sietch is where the Fremen live and store their water. Calling it &#8220;hidden&#8221; says two things at once: it is '
         'safe, and it is hard to find. The calm is real, but it is small, and you have to know the way back to it.',
         'The weather of a life half understood is not named. It is whatever you sense in yourself and do not look at for long.']
    turn = row([pager(1, 2, 200)], 16, 'justify-content:flex-end;height:48px')
    return shell('Reading a long note', highlighted_page() + sheet(h1('Note'), column([note_words(), column([prose(a), turn], 8)], 12), 28 + 12 + 11 * 28 + 56, NOTE_KEYS))

# ---------------------------------------------------------------- when it cannot
def cannot(title, words, lines, action):
    return over(title, sheet(h1('Explain'), prose([words]), 28 * lines, [action, ('Close', None, 'Reader')]))

def no_wifi():
    return cannot('Wi-Fi is off', 'Wi-Fi is off. Explain needs it.', 1, ('Turn on Wi-Fi', None, 'Asking'))

def no_key():
    return cannot('No key yet', 'Explain, Translate and Ask need a key from an AI service. You add it once, from your phone.', 2,
                  ('Add a key', 'add', 'AiKey'))

def bad_key():
    return cannot('Key refused', 'Claude did not accept your key. It may be mistyped, removed or out of credit.', 2,
                  ('Change key', None, 'AiKey'))

def failed():
    return cannot('No answer', 'Claude did not answer.', 1, ('Try again', None, 'Asking'))

