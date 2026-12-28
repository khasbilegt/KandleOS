"""Set 3: the version 1 screens behind each control. Setup 2 and 3, sheet states, lists and choices.

Usage: python3 -B design/lib/set3.py [Name ...]   writes design/project/<Name>.dc.html
"""
import os, sys

LIB = os.path.dirname(os.path.abspath(__file__))
DESIGN = os.path.dirname(LIB)
sys.path[:0] = [LIB, DESIGN]
from kandle import *
import build

def sentence(s, y, lines=1, size=19):
    return box(M, y, CW, 28 * lines, text(s, size, SERIF, lh=28))

def footer_keys(left, right):
    return box(M, 720, CW, 56, row([left, right], 16))

# ---------------------------------------------------------------- setup
LIMITS = ('Your passcode is off while KandleOS runs. The lockscreen is a sleep picture, not a lock.',
          'After a restart the Kindle shows Amazon&#8217;s screen until you open KandleOS again.',
          'USB file transfer does not work while KandleOS runs. Send books from your phone.',
          'Books bought from Amazon do not open here.',
          'A Kindle with lockscreen ads may not show your lockscreen.')

def setup2():
    b = box(M, 56, CW, 48, text('Before you start', 40, SERIF, 500, italic=True, lh=48))
    items = [f'<div style="padding:18px 0;border-bottom:1px solid {INK};font-family:{SERIF};font-size:19px;line-height:28px">{s}</div>'
             for s in LIMITS]
    b += box(M, 132, CW, 500, column(items, 0, f'border-top:1px solid {INK}'))
    b += box(M, 676, CW, 22, text('Step 2 of 3', 17, SANS, 600, lh=22))
    b += footer_keys(key('Back', 244, 56, 'Welcome.dc.html', size=19), key('Next', 244, 56, 'Setup3.dc.html', True, size=19))
    return shell('KandleOS Setup, step 2', b)

def setup3():
    b = box(M, 56, CW, 48, text('Make it yours', 40, SERIF, 500, italic=True, lh=48))
    b += sentence('Choose how pages look. You can change this in Settings.', 128, 2)
    b += box(M, 204, CW, 124, row([theme_tile(k, on=(k == 'paper')) for k in THEMES], 12))
    b += rule(M, 372, CW)
    b += sentence('Then send your first books from your phone.', 396)
    b += box(M, 444, CW, 56, key('Add books', CW, 56, 'AddBooksSetup.dc.html', lead='add', size=19))
    b += box(M, 676, CW, 22, text('Step 3 of 3', 17, SANS, 600, lh=22))
    b += footer_keys(key('Back', 244, 56, 'Setup2.dc.html', size=19), key('Start', 244, 56, 'Empty.dc.html', True, size=19))
    return shell('KandleOS Setup, step 3', b)

# ---------------------------------------------------------------- on the page
def over_page(title, overlay, sel=PICKED):
    return shell(title, sample_page(sel) + overlay)

def translate():
    answer = ['Энэ амаргүй цөл хоргодох хадан хясааг хүрээлдэг шиг аянчин бүрийн дотор ус, намуухан яриагаар дүүрэн '
              'ганц нууц суурин оршдог ч түүнийг хагас дутуу ойлгосон амьдралын бүх салхи шуурга хүрээлж байдаг.']
    into = key('Монгол', 154, 48, 'TranslatePick.dc.html', trail='choose', aria='Translate into: Монгол')
    return over_page('KandleOS Translate', ai_sheet('Translate', answer, (), SHEET_EDGE, head_key=into))

def explain_long():
    answer = ['The page has just shown that the desert hides its true shape under a soft surface. Now it asks you to see '
              'the same in yourself: a small place of shade, with open and unknown sand on every side.',
              'A sietch is where the Fremen live and store their water. Calling it']
    return over_page('KandleOS Explain, first of two pages',
                     ai_sheet('Explain', answer, build.ASKS, SHEET_EDGE, pages=(1, 2)))

def message(title, words, lines, edge_line, action):
    edge = line_y(edge_line)
    inner = (sheet_head('Explain') + sentence(words, 76, lines)
             + sheet_ends(edge, action, key('Close', 244, 56, 'Reader.dc.html', True, size=19)))
    return over_page(title, top_sheet(inner, edge))

def add_key():
    return key('Add a key', 244, 56, 'PhoneKeyPage.dc.html', lead='add', size=19)

def no_key():
    return message('KandleOS No AI key', 'There is no AI key yet. Send one from your phone.', 1, 6, add_key())

def bad_key():
    return message('KandleOS AI key refused', 'Claude did not accept your key. Check it, or send it again from your phone.',
                   2, 7, add_key())

def highlighted():
    line = (f'<span style="text-decoration:underline;text-decoration-thickness:2px;text-underline-offset:5px;'
            f'text-decoration-skip-ink:none">{PICKED}</span>')
    body = page_text([RIDGES, QUIET, ALL_A + line + ALL_B]) + page_foot()
    body += selection_bar(SEL_LINE, actions=(('note', 'Add note', 'Note.dc.html'),
                                             ('close', 'Remove highlight', 'Reader.dc.html')))
    return shell('KandleOS Highlighted', body)

def note():
    inner = (box(M, 346, CW, 48, row([text('Note', 30, SERIF, 500, italic=True, lh=48),
                                      key('Cancel', 108, href='Select.dc.html')], 16, 'justify-content:space-between'))
             + quoted(406, PICKED)
             + box(M, 480, CW, 56, text_field('The calm inside', 'Your note', caret=150)))
    return shell('KandleOS Note', sample_page(PICKED) + keyboard_sheet(9, inner, 'Save', 'Highlighted.dc.html'))

# ---------------------------------------------------------------- bookmarks and searches
MARKS = (   # written for KandleOS, as every sample page
    ('Chapter 1, First Light', 3, 'The desert was awake before anybody else. It had moved the path in the night, not far, only far enough to be noticed&#8230;'),
    ('Chapter 58, Shade', 245, 'By the third hour they had learned to walk without a rhythm, and to say nothing that could wait for the evening&#8230;'),
    ('Chapter 58, Shade', 250, 'Consider how patient the sand is; how it keeps its true shape out of sight&#8230;'),
    ('Chapter 59, Footprints', 251, 'They went from shade to shade, and where there was none they went quickly and did not look back&#8230;'))

def bookmarks():
    b = screen_head('Bookmarks')
    b += box(M, 84, CW, 528, column([hit(c, p, t, '', word='') for c, p, t in MARKS]))
    b += rule(M, 720, CW) + box(M, 732, CW, 48, pager(1, 1))
    return shell('KandleOS Bookmarks', b)

def marked():
    return shell('KandleOS Reader, bookmarked', page_text(PAGE) + page_foot() + reader_top(marked=True) + reader_panel())

def library_search():
    b = screen_head('Search library', 'Library', 'Library.dc.html')
    b += box(M, 88, CW, 56, row([text_field('th', 'Title or author', 440, lead='search'),
                                 key('', 48, 56, lead='close', aria='Clear search')], 16))
    b += box(M, 160, CW, 22, text('2 books', 17, SANS, 600, lh=22))
    b += box(M, 190, CW, 120, column([leader_row('The Three-Body Problem', '25% left', 'Liu Cixin', h=60, size=22),
                                      leader_row('The Hitchhiker&#8217;s Guide to the Galaxy', 'New', 'Douglas Adams', h=60, size=22)]))
    b += rule(M, 536, CW) + box(37, 552, 526, 234, keyboard('Done', 'Library.dc.html'))
    return shell('KandleOS Library search', b)

# ---------------------------------------------------------------- choices
def option(label, on, href):
    """A choice is a bordered key. The one in use has a 4 border and a check."""
    inner = (f'<span style="font-family:{SERIF};font-size:21px;font-weight:{700 if on else 400};{ELLIPSIS}">{label}</span>'
             + (icon('check', 24) if on else ''))
    return control(inner, f'display:flex;align-items:center;justify-content:space-between;gap:12px;width:{CW}px;height:60px;'
                          f'flex:none;padding:0 {16 - (3 if on else 0)}px;border:{4 if on else 1.5}px solid {INK};'
                          f'border-radius:6px;color:{INK};', href, None, 'aria-current="true"' if on else '')

def choice(page, title, back, href, options, chosen=0, note=''):
    b = screen_head(title, back, href)
    b += box(M, 96, CW, 540, column([option(o, i == chosen, href) for i, o in enumerate(options)], 12))
    if note:
        b += footnote(M, 716, CW, note, 3)
    return shell(f'KandleOS {page}', b)

SERVICES = ('Claude', 'OpenAI-compatible service', 'Local model')
LANGUAGES = ('Монгол', 'English', 'Русский', 'Deutsch', 'Français')

def sort_by():
    return choice('Sort books', 'Sort', 'Library', 'Library.dc.html', ('Recent first', 'Title', 'Author'))

def show_books():
    return choice('Show books', 'Show', 'Library', 'Library.dc.html', ('All books', 'New', 'Being read', 'Finished'),
                  note='Your collections are listed here too, after these four.')

def ai_service():
    return choice('AI service', 'AI service', 'Settings', 'Settings.dc.html', SERVICES,
                  note='Each AI question sends the selected text, a few sentences around it, and the book&#8217;s title '
                       'and author. Nothing else.')

def translate_into():
    return choice('Translate into', 'Translate into', 'Settings', 'Settings.dc.html', LANGUAGES)

def translate_pick():
    return choice('Translate into, from the page', 'Translate into', 'Back', 'Translate.dc.html', LANGUAGES)

def sleep_after():
    return choice('Sleep after', 'Sleep after', 'Settings', 'Settings.dc.html',
                  ('5 minutes', '10 minutes', '30 minutes', '1 hour'), 1)

def language():
    return choice('Language', 'Language', 'Settings', 'Settings.dc.html', ('English', 'Монгол', 'Русский'))

def ai_key():
    b = screen_head('AI key', 'Settings', 'Settings.dc.html')
    b += sentence('A key for Claude is saved on this Kindle.', 100)
    b += box(M, 152, CW, 128, column([key('Send a new key from your phone', CW, 56, 'PhoneKey.dc.html', True, size=19),
                                      key('Remove key', CW, 56, size=19)], 16))
    b += footnote(M, 304, CW, 'The key stays in its own file on your Kindle and is never written to logs.')
    return shell('KandleOS AI key', b)

def update():
    b = screen_head('Software update', 'Settings', 'Settings.dc.html')
    b += sentence('You have KandleOS 1.0.', 100)
    b += box(M, 152, CW, 128, column([key('Check for updates', CW, 56, primary=True, size=19),
                                      key('Go back to the version before', CW, 56, size=19, disabled=True)], 16))
    b += footnote(M, 304, CW, 'Checking needs Wi-Fi. If an update fails to start, you can go back.')
    return shell('KandleOS Software update', b)

def remove():
    top = 368
    b = build.settings().replace('<title>KandleOS Settings</title>', '<title>KandleOS Remove, confirm</title>')
    s = box(0, top, W, H - top, style=f'background:{PAPER};border-top:3px solid {INK}')
    s += box(M, top + 24, CW, 48, text('Remove KandleOS?', 30, SERIF, 500, italic=True, lh=48))
    s += sentence('<b>Removed:</b> KandleOS and its launcher, your settings and your AI key.', top + 92, 2)
    s += sentence('<b>Stays:</b> your books, the highlights and notes saved beside them, and Amazon&#8217;s own system.',
                  top + 164, 2)
    s += sentence('The Kindle returns to Amazon&#8217;s screen.', top + 236)
    s += footer_keys(key('Remove', 244, 56, size=19), key('Cancel', 244, 56, 'Settings.dc.html', True, size=19))
    return b.replace('\n</div></x-dc>', s + '\n</div></x-dc>')

SCREENS = {'Setup2': setup2, 'Setup3': setup3, 'Translate': translate, 'TranslatePick': translate_pick,
           'ExplainLong': explain_long, 'NoKey': no_key, 'BadKey': bad_key, 'Highlighted': highlighted, 'Note': note,
           'Bookmarks': bookmarks, 'Marked': marked, 'LibrarySearch': library_search, 'SortBy': sort_by,
           'ShowBooks': show_books, 'ChooseService': ai_service, 'AddKey': ai_key, 'TranslateInto': translate_into,
           'SleepAfter': sleep_after, 'Language': language, 'Update': update, 'Remove': remove}

if __name__ == '__main__':
    for name in (sys.argv[1:] or SCREENS):
        if name in CANVAS_WINS:
            continue
        with open(os.path.join(DESIGN, 'project', name + '.dc.html'), 'w') as f:
            f.write(SCREENS[name]())
