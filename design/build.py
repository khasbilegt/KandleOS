#!/usr/bin/env python3
"""Writes the seven lead screens to design/project. Usage: python3 -B design/build.py [Name ...]"""
import os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, 'lib'))
from kandle import *

def page_sel():
    return [TIGRESS, SUBTLE, ALL_A + selection(PICKED) + ALL_B]

# Next follows the Library's "Recent first" order
NEXT = (('Монголын нууц товчоо', '', '25% left'), ('Pride and Prejudice', 'Jane Austen', 'New'),
        ('Преступление и наказание', '', 'New'))

def main(title=SAMPLE['title'], author=SAMPLE['author'], following=NEXT):
    b = tabs('Home')
    size, lh = (40, 44) if len(title) <= 24 else (32, 36)
    words = column([text(title, size, SERIF, 500, italic=True, lh=lh, style=clamp(2)),
                    text(author, 19, SERIF, lh=24, style=ELLIPSIS),
                    f'<div style="width:40px;height:1px;background:{INK};margin:8px 0 6px"></div>',
                    text(SAMPLE['chapter'], 17, lh=24, style=ELLIPSIS),
                    text(f"{SAMPLE['left_text']}, {SAMPLE['hours']}", 17, lh=24)], 6, 'min-height:0')
    hero = column([words, key('Continue reading', 312, 56, 'Reader.dc.html', True, size=19)], 0,
                  'height:100%;justify-content:space-between')
    b += box(M, 96, CW, 256, row([cover('moby', 168, titled=False),
                                  f'<div style="width:312px;height:256px;margin-top:-4px">{hero}</div>'], 24))
    stopped = (column([text('Where you stopped', 17, SANS, 600, lh=22),
                       text('&#8220;' + PICKED + '&#8221;', 20, SERIF, italic=True, lh=30,
                            style=clamp(3) + ';text-indent:-0.45em;padding-left:0.45em;margin-left:-0.45em')], 6, 'width:468px')
               + chevron(24))
    b += box(M, 370, CW, 134, control(stopped,
             f'display:flex;align-items:center;justify-content:space-between;width:{CW}px;height:134px;color:{INK};', 'Reader.dc.html'))
    b += rule(M, 522, CW)
    b += section('Next', M, 544)
    b += box(M, 576, CW, 180, column([leader_row(t, v, a, h=60, size=22) for t, a, v in following]))
    return shell('KandleOS Home', b)

def library():
    b = tabs('Library')
    b += box(396, 11, 48, 48, key('', 48, 48, 'LibrarySearch.dc.html', lead='search', aria='Search the library'))
    b += box(M, 84, CW, 48, row([key('All books', 132, 48, 'ShowBooks.dc.html', trail='choose', aria='Show: all books'),
                                 key('Recent first', 132, 48, 'SortBy.dc.html', trail='choose', aria='Sort: recent first'),
                                 key('Add books', 132, 48, 'AddBooks.dc.html', lead='add')], 54))
    books = (('moby', '60% left', 'Reader.dc.html'), ('secret', '25% left', None), ('pride', 'New', None),
             ('crime', 'New', None), ('walden', '88% left', None), ('anna', '97% left', None))
    b += box(M, 148, CW, 558, grid([book_cell(*x) for x in books], 3, 132, 54, 14))
    b += rule(M, 720, CW)
    b += box(M, 732, CW, 48, pager(1, 3))
    return shell('KandleOS Library', b)

def reader():
    return shell('KandleOS Reader', page_text(PAGE) + page_foot() + reader_top() + reader_panel())

def select():
    return shell('KandleOS Selection', page_text(page_sel()) + page_foot() + selection_bar(SEL_LINE, SEL_LINE+3))

ASKS = ('What does &#8220;insular&#8221; mean here?', 'Why does he choose Tahiti?')

def explain():
    answer = ['Ishmael turns the map of the world inward. Tahiti, a lush island in the Pacific, stands for a small calm '
              'place inside a person. Around it lies everything frightening that we only half understand, as the ocean '
              'lies around the land.',
              'His warning is to stay close to that calm. Leave it, and you may not find the way back.']
    return shell('KandleOS Explain', page_text(page_sel()) + page_foot() + ai_sheet('Explain', answer, ASKS, SHEET_EDGE))

def lock(fraction=SAMPLE['left'], title=SAMPLE['title'], author=SAMPLE['author']):
    return shell('KandleOS Lockscreen', box(24, 24, 552, 576, candle(fraction, 552, 576)) + lock_words(fraction, title, author))

def settings():
    b = tabs('Settings')
    b += section('Theme', M, 86)
    b += box(M, 116, CW, 124, row([theme_tile(k, on=(k == 'paper')) for k in THEMES], 12))
    rows = (('Lockscreen', 'Candle', 'LockPicker'), ('AI service', 'Claude', 'AIService'), ('AI key', 'Added', 'AIKey'),
            ('Translate into', 'Монгол', 'TranslateInto'), ('Add books', 'From your phone', 'AddBooksSettings'),
            ('Sleep after', '10 minutes', 'SleepAfter'), ('Language', 'English', 'Language'),
            ('Software update', 'Version 1.0', 'Update'))
    b += rule(M, 252, CW)
    b += box(M, 256, CW, 400, column([leader_row(k, v, href=f'{t}.dc.html', h=50) for k, v, t in rows]))
    b += footnote(M, 664, CW, 'Each AI question sends the selected text, a few sentences around it, and the '
                              'book&#8217;s title and author. Nothing else.')
    b += rule(M, 716, CW)
    b += box(M, 732, 210, 48, key('Remove KandleOS', 210, 48, 'Remove.dc.html'))
    return shell('KandleOS Settings', b)

SCREENS = {'Main': main, 'Library': library, 'Reader': reader, 'Select': select, 'Explain': explain,
           'Lock': lock, 'Settings': settings}

if __name__ == '__main__':
    for name in (sys.argv[1:] or SCREENS):
        if name in CANVAS_WINS:
            continue
        with open(os.path.join(HERE, 'project', name + '.dc.html'), 'w') as f:
            f.write(SCREENS[name]())
