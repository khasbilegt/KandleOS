#!/usr/bin/env python3
"""Draws every board of the design into project/ and checks the set: links, tags, greys, sizes.

Usage: python3 -B design/build.py [SHOT [Name ...]]
SHOT is a program that renders a board (FILE.html OUT.png WIDTH HEIGHT PIXELS); with it, png/ is drawn too.
"""
import json, re, subprocess, sys
from concurrent.futures import ThreadPoolExecutor
from html.parser import HTMLParser
from pathlib import Path
import ai, books, everyday, lockscreen, phone, reading, settings

HERE = Path(__file__).resolve().parent
PAGES = (   # id, name, rows of (heading, boards); a board is its file's name, its title and what draws it
    ('everyday', 'Every day', (
        ('Home and Library', (('Home', 'Home', everyday.home), ('Library', 'Library', everyday.library), ('LibrarySearch', 'Typing a search', everyday.library_search),
                              ('Filter', 'Filter', everyday.filter_sheet), ('LibraryEmpty', 'No books yet', everyday.library_empty),
                              ('Panel', 'Pull-down panel', everyday.panel), ('CoverShapes', 'The rule for covers', books.cover_shapes))),
        ('Books from your phone', (('AddBooks', 'Add books', phone.add_books),)))),
    ('reading', 'Reading', (
        ('A book', (('Reader', 'Controls', reading.reader), ('ReaderMarked', 'Page bookmarked', reading.reader_marked), ('Type', 'Type', reading.type_panel),
                    ('Contents', 'Contents', reading.contents), ('BookSearch', 'Search in the book', reading.book_search), ('Bookmarks', 'Bookmarks', reading.bookmarks))),
        ('Selecting text', (('SelectFirst', 'The first drag takes whole words', reading.select_first), ('SelectEnd', 'Then an end, letter by letter', reading.select_end),
                            ('SelectDone', 'Both ends moved', reading.select_done), ('SelectWord', 'Hold a word', reading.select_word),
                            ('SelectWithoutAi', 'With the AI off', reading.select_without_ai))),
        ('Highlights and notes', (('Highlighted', 'Tap a highlight', reading.highlighted), ('NoteWrite', 'Write a note', reading.note_write),
                                  ('NoteRead', 'Tap a highlight with a note', ai.read_note), ('NoteLong', 'A long note', ai.read_note_long))))),
    ('ai', 'Ask the page', (
        ('A passage', (('Asking', 'Asking', ai.asking), ('Explain', 'Explain', ai.explain), ('ExplainLong', 'Explain, long answer', ai.explain_long),
                       ('Translate', 'Translate', ai.translate), ('Ask', 'Ask', ai.ask), ('Answer', 'Your question answered', ai.answer))),
        ('A word', (('WordExplain', 'Explain the word here', ai.word_explain), ('WordTranslate', 'Translate the word here', ai.word_translate))),
        ('Looking things up', (('SearchingBook', 'Searching this book', ai.searching_book), ('FromBook', 'Answered from the book', ai.from_book),
                               ('FromBookPages', 'The pages it used', ai.places), ('SearchingWeb', 'Searching the web', ai.searching_web),
                               ('FromWeb', 'Answered from the web', ai.from_web), ('Sources', 'Its sources', ai.sources),
                               ('Source', 'Open a source on your phone', ai.source_open))),
        ('When it cannot', (('NoWifi', 'Wi-Fi is off', ai.no_wifi), ('NoKey', 'No key yet', ai.no_key), ('KeyRefused', 'Key refused', ai.bad_key),
                            ('NoAnswer', 'No answer', ai.failed))))),
    ('settings', 'Settings', (
        ('Settings', (('Settings', 'Settings', settings.settings), ('Theme', 'Theme', settings.theme), ('SleepAfter', 'Sleep after', settings.sleep_after),
                      ('StartUp', 'What the Kindle starts with', settings.start_up), ('Power', 'Restart or turn off', settings.power))),
        ('AI', (('Ai', 'AI', settings.ai), ('AiOff', 'AI off', settings.ai_off), ('AiKey', 'Add a key', phone.ai_key),
                ('TranslateInto', 'Translate into', settings.translate_into), ('WebSearch', 'Web search', settings.web_search))),
        ('Updates from GitHub', (('UpToDate', 'Up to date', settings.up_to_date), ('UpdateReady', 'A new version', settings.update_ready),
                                 ('UpdateLoading', 'Downloading', settings.update_loading), ('UpdateRestart', 'Downloaded', settings.update_restart),
                                 ('WhatsNew', 'What is new, every version', settings.whats_new))))),
    ('lockscreen', 'Lockscreen and start-up', (
        ('Lockscreen', (('Lockscreen', 'Candle', lockscreen.candle), ('LockLow', 'Near the end', lockscreen.candle_low),
                        ('LockBurning', 'How it burns down', lockscreen.candle_burning), ('LockCover', 'Cover', lockscreen.cover_style),
                        ('LockQuote', 'Quote', lockscreen.quote_style), ('LockPlain', 'Plain', lockscreen.plain_style),
                        ('LockStyles', 'Choosing a style', lockscreen.styles), ('SendPhoto', 'Send a photo', phone.send_photo))),
        ('Start-up', (('StartTap', 'First three seconds', lockscreen.start_tap), ('StartOpening', 'Opening', lockscreen.start_opening),
                      ('StartAmazon', 'Handing over', lockscreen.start_amazon), ('AmazonLibrary', 'In Amazon&#8217;s library', lockscreen.amazon_library))),
        ('Pictures and icons', (('Pictures', 'Every picture', lockscreen.every_picture), ('Icons', 'Every icon', lockscreen.every_icon))))),
)
# Opened by a gesture or by the Kindle itself, not by a key.
GESTURES = {'Home', 'SelectFirst', 'SelectEnd', 'SelectDone', 'SelectWord', 'SelectWithoutAi', 'NoteRead', 'NoteLong', 'StartTap', 'LibraryEmpty'}
VOID = {'meta', 'link', 'br', 'input', 'img', 'hr'}
RAMP = {'#%x%x%x' % (i, i, i) for i in range(16)}
STEP_X, STEP_Y = 680, 1240


def canvas():
    """The layout of the canvas: a page for each part, a row for each heading."""
    boards, notes, order, note_order = {}, {}, [], []
    for page, _, rows in PAGES:
        for r, (heading, items) in enumerate(rows):
            note = f'{page}{r + 1}'
            notes[note] = dict(kind='title1', maxW=STEP_X * len(items) - 80, page=page, text=heading, w=240, x=0, y=r * STEP_Y - 260)
            note_order.append(note)
            for i, (name, title, _) in enumerate(items):
                boards[name + '.dc.html'] = dict(h=800, is_interactive=True, page=page, title=title.replace('&#8217;', '\u2019'), w=600, x=i * STEP_X, y=r * STEP_Y)
                order.append(name + '.dc.html')
    for item in [*boards.values(), *notes.values()]:
        if item['page'] == PAGES[0][0]: del item['page']    # the canvas's way of saying the first page
    return dict(v=3, attachments={}, boards=boards, createdOnFiles=dict(at='2026-12-22T19:32:26Z', v=1), designSystems=[], launch=dict(view='canvas'),
                noteOrder=note_order, notes=notes, order=order, pages=[dict(id=p, name=n) for p, n, _ in PAGES], title='KandleOS')


class Tags(HTMLParser):
    def __init__(self):
        super().__init__()
        self.stack, self.bad = [], []

    def handle_starttag(self, tag, attrs):
        if tag not in VOID: self.stack.append(tag)

    def handle_startendtag(self, tag, attrs): pass

    def handle_endtag(self, tag):
        if not self.stack or self.stack.pop() != tag: self.bad.append(tag)


def check(files):
    problems, linked = [], set()
    for name, html in files.items():
        body = html.split('</helmet>')[1].split('</x-dc>')[0]
        tags = Tags()
        tags.feed(body)
        if tags.bad or tags.stack: problems.append(f'{name}: tags {tags.bad} {tags.stack}')
        links = set(re.findall(r'href="([^"]+)\.dc\.html"', body))
        linked |= links - {name}
        problems += [f'{name}: no board {x}' for x in links - set(files)]
        problems += [f'{name}: {bad!r}' for bad in ('{{', 'opacity', 'shadow:', 'gradient', 'blur', '\u2014') if bad in body]
        problems += [f'{name}: grey {c}' for c in set(re.findall(r'#[0-9a-f]{3}\b', body)) if c not in RAMP]
        problems += [f'{name}: type of {s}' for s in re.findall(r'font-size:([0-9.]+)px', body) if float(s) < 14]
    return problems, set(files) - linked - GESTURES


def main():
    boards = {name: draw() for _, _, rows in PAGES for _, items in rows for name, _, draw in items}
    project, png = HERE / 'project', HERE / 'png'
    project.mkdir(exist_ok=True)
    for old in project.glob('*.dc.html'):
        if old.name[:-8] not in boards: old.unlink()
    for name, html in boards.items():
        (project / f'{name}.dc.html').write_text(html)
    (project / 'canvas.json').write_text(json.dumps(canvas(), indent=1, ensure_ascii=False) + '\n')
    problems, alone = check(boards)
    print(len(boards), 'boards. No key leads to:', ', '.join(sorted(alone)) or 'none')
    if len(sys.argv) > 1:
        png.mkdir(exist_ok=True)
        def render(name):
            return subprocess.run([sys.argv[1], project / f'{name}.dc.html', png / f'{name}.png', '600', '800', '1236'],
                                  capture_output=True, text=True, check=True).stdout
        names = sys.argv[2:] or list(boards)
        with ThreadPoolExecutor(5) as pool:
            for name, size in zip(names, pool.map(render, names)):
                if '"sw":600,"sh":800' not in size: problems.append(f'{name}: size {size.strip()}')
    print('\n'.join(problems) or 'checks pass')
    return 1 if problems else 0


if __name__ == '__main__':
    sys.exit(main())
