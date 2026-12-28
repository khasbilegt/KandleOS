"""Settings and the pages behind its rows, from Theme to Software update."""
import re
from kandle import *

def rows(y, items, h=50):
    """items: title, value, the board it opens (None: opens something that is not drawn; False: opens nothing)."""
    return box(M, y, CW, h * len(items), column([leader_row(t, v, to or None, h, to is not False) for t, v, to in items]))

def sentences(y, *paras):
    return box(M, y, CW, 224, f'<div style="font-family:{SERIF};font-size:19px;line-height:28px">{paragraphs(paras)}</div>')

def wide(label, y, href=None, primary=False):
    return box(M, y, CW, 56, key(label, CW, 56, href, primary, size=19))

def settings_body():
    return (screen_head('Settings', 'Home', 'Home')
            + rows(84, [('Theme', 'Paper', 'Theme'), ('Wi-Fi', 'Harbour', None), ('Add books', 'From your phone', 'AddBooks'), ('Lockscreen', 'Candle', 'LockStyles'),
                        ('AI', 'Claude', 'Ai'), ('Sleep after', '15 minutes', 'SleepAfter'), ('Time zone', 'Ulaanbaatar', None),
                        ('Start-up', 'KandleOS', 'StartUp'), ('Software update', '1.1.0 is ready', 'UpdateReady')])
            + rule(M, 542, CW) + rows(550, [('Restart or turn off', '', 'Power')]))

def settings():
    return shell('Settings', settings_body())

def power():
    top = 385                       # between two rows of Settings
    keys = column([key(name, CW, 56, size=19) for name in ('Restart', 'Turn off', 'Restart into Amazon&#8217;s system')], 16)
    return shell('Restart or turn off', settings_body() + box(0, top - 3, W, H - top + 3, style=f'background:{PAPER}') + rule(0, top, W, 3)
                 + box(M, top + 24, CW, 48, text('Restart or turn off', 30, SERIF, 500, italic=True, lh=48)) + box(M, top + 92, CW, 200, keys)
                 + wide('Cancel', 716, 'Settings', True))

def theme():
    """Four samples: each is the page as that theme sets it."""
    cells = []
    for name, t in THEMES.items():
        on = name == 'paper'
        edge = 4 if on else 1.5
        words = (f'<div style="font-family:{t["face"]};font-weight:{t["weight"]};font-size:{t["size"]}px;line-height:{t["lh"]}px;color:{t["fg"]};'
                 f'height:{(224 // t["lh"]) * t["lh"]}px;overflow:hidden">{QUIET}</div>')
        tile = (f'<div style="width:244px;height:256px;box-sizing:border-box;padding:{16 - edge}px;border:{edge}px solid {INK};border-radius:6px;'
                f'background:{t["bg"]};overflow:hidden">{words}</div>')
        label = (f'<div style="display:flex;align-items:center;gap:8px;height:32px;font-family:{SANS};font-size:17px;font-weight:{700 if on else 400}">'
                 f'{t["name"]}{icon("check", 20) if on else ""}</div>')
        cells.append(control(tile + label, f'display:block;width:244px;height:292px;color:{INK};', None, t['name']))
    return shell('Theme', screen_head('Theme', 'Settings', 'Settings') + box(M, 96, CW, 608, grid(cells, 2, 244, 16, 24)))

# ---------------------------------------------------------------- a choice
def option(label, on, h=60, words=''):
    """A choice is a bordered key. The one in use has a 4 border and a check."""
    name = f'<span style="flex:1;font-family:{SERIF};font-size:21px;line-height:28px;font-weight:{700 if on else 400}">{label}</span>' + (icon('check', 24) if on else '')
    if words:
        name = (f'<span style="display:flex">{name}</span>'
                f'<span style="display:block;margin-top:6px;font-family:{SERIF};font-size:17px;line-height:26px;color:{SOFT}">{words}</span>')
    pad = 13 if on else 15.5
    return control(name, f'{"" if words else "display:flex;align-items:center;"}width:{CW}px;height:{h}px;flex:none;'
                   f'padding:{pad - 2 if words else 0}px {pad}px 0;border:{4 if on else 1.5}px solid {INK};border-radius:6px;color:{INK};',
                   attrs='aria-current="true"' if on else '')

def pick(title, back, href, options, on):
    return shell(title, screen_head(title, back, href)
                 + box(M, 96, CW, 72 * len(options), column([option(o, i == on) for i, o in enumerate(options)], 12)))

def sleep_after():
    return pick('Sleep after', 'Settings', 'Settings', ('5 minutes', '10 minutes', '15 minutes', '30 minutes', '1 hour'), 2)

def translate_into():
    return pick('Translate into', 'AI', 'Ai', ('Монгол', 'English', 'Русский', '中文', '日本語', '한국어', 'Deutsch'), 0)

def start_up():
    b = screen_head('Start-up', 'Settings', 'Settings')
    b += box(M, 96, CW, 248, column([
        option('KandleOS', True, 118, 'The Kindle starts straight into KandleOS. Amazon&#8217;s system stays hidden, for recovery.'),
        option('Amazon&#8217;s system', False, 118, 'KandleOS is an app: open it from Amazon&#8217;s library, and close it to go back.')], 12))
    return shell('Start-up', b + rule(M, 364, CW)
                 + footnote(M, 380, CW, 'Both use the same books, notes and settings. The change counts from the next start.'))

# ---------------------------------------------------------------- AI
def on_off(on, to_on, to_off):
    def cell(label, here, href, first):
        mark = f'<span style="position:absolute;inset:4px;border:3px solid {INK};border-radius:4px"></span>' if here else ''
        return control(mark + label, f'position:relative;flex:1 1 0;height:53px;display:flex;align-items:center;justify-content:center;'
                       f'color:{INK};font-family:{SANS};font-size:17px;font-weight:{700 if here else 400};line-height:22px;'
                       + ('' if first else f'border-left:1px solid {INK}'), href)
    return box(M, 88, CW, 56, cell('On', on, to_on, True) + cell('Off', not on, to_off, False),
               f'display:flex;border:1.5px solid {INK};border-radius:6px')

def ai():
    b = screen_head('AI', 'Settings', 'Settings') + on_off(True, 'Ai', 'AiOff')
    b += rows(156, [('Service', 'Claude', False), ('Key', 'Saved', 'AiKey'), ('Translate into', 'Монгол', 'TranslateInto'),
                    ('Answer in', 'English', None), ('Web search', 'On', 'WebSearch')])
    return shell('AI', b + rule(M, 416, CW) + section('What is sent', M, 434)
                 + sentences(464, 'The text you selected, a few sentences around it, the book&#8217;s title and author, and what you ask. To answer '
                             'from the book, also short passages from pages you have read. Nothing is sent before you tap Explain, Translate or Ask.'))

def ai_off():
    return shell('AI, off', screen_head('AI', 'Settings', 'Settings') + on_off(False, 'Ai', 'AiOff') + rows(156, [('Key', 'Saved', 'AiKey')])
                 + rule(M, 216, CW) + sentences(234, 'AI is off. Selected text shows only Highlight and Note, and nothing is sent.'))

def web_search():
    return shell('Web search', screen_head('Web search', 'AI', 'Ai') + on_off(True, 'WebSearch', None)
                 + sentences(164, 'Explain and Ask may look something up when Claude needs it. Translate never does.',
                             'Claude writes the search words from what you selected and asked. A search takes a few seconds longer and adds a few '
                             'cents to the cost of the answer.'))

# ---------------------------------------------------------------- updates
def says(s, y, lines=1):
    return box(M, y, CW, 28 * lines, text(s, 19, SERIF, lh=28))

def title_line(left, right, y):
    return box(M, y, CW, 40, row([text(left, 27, SERIF, 500, italic=True, lh=40), text(right, 15, SANS, color=SOFT, lh=40)], 12,
                                 'justify-content:space-between'))

def notes(items, y):
    """items: a change and how many lines it takes. Returns the drawing and where it ends."""
    b = ''
    for words, lines in items:
        b += says('&#8226;', y) + box(M + 18, y, CW - 18, 28 * lines, text(words, 19, SERIF, lh=28))
        y += 28 * lines + 6
    return b, y - 6

def update_page(body, back='Settings', title='Software update'):
    return shell(title, screen_head(title, back, 'Settings' if back == 'Settings' else 'UpToDate') + body)

def update_rows(y):
    return rule(M, y, CW) + rows(y + 12, [('Look for updates', 'Every day', None), ('What&#8217;s new', '', 'WhatsNew'), ('Send from a computer', '', None)], 52)

def up_to_date():
    return update_page(title_line('KandleOS 1.0.0', 'Build 1798466343', 96) + says('This is the newest version.', 140) + wide('Look now', 192) + update_rows(276))

def update_ready():
    b, y = notes((('Books can be sorted into collections.', 1), ('The clock corrects itself over Wi-Fi.', 1), ('Pages in large PDF files turn faster.', 1)), 184)
    return update_page(title_line('KandleOS 1.1.0 is ready', '5 MB', 96) + says('You have 1.0.0 (1798466343).', 140) + b
                       + wide('Download and install', y + 24, 'UpdateLoading', True) + update_rows(y + 108))

def update_loading():
    return update_page(says('You have KandleOS 1.0.0.', 100) + says('Downloading 60%', 156) + says('Keep this screen open.', 196))

def update_restart():
    return update_page(says('You have KandleOS 1.0.0.', 100) + says('Version 1.1.0 is ready.', 156) + wide('Restart now', 228, None, True)
                       + wide('Later', 300, 'Settings') + footnote(M, 376, CW, 'If the new version does not start, the one you have now comes back.'))

def whats_new():
    b, y = notes((('A new candle on the lockscreen, new icons everywhere, and new pictures at start-up and in an empty library.', 2),
                  ('KandleOS has a cover in Amazon&#8217;s library.', 1), ('New versions come from GitHub over Wi-Fi: Settings, Software update.', 2),
                  ('What every version changed can be read on the Kindle.', 1),
                  ('The AI key is stored encrypted: a copy of the Kindle&#8217;s USB drive cannot be opened. If you go back to 0.5, enter the key again.', 3),
                  ('One package for both ways to use it: opened from Amazon&#8217;s library when you want it, or as the system the Kindle starts with.', 3)), 134)
    c, _ = notes((('Asking again about words that are highlighted already puts the new answer under the old note.', 2),
                  ('A long note scrolls with a swipe while you edit it.', 1), ('The covers on the page you see are drawn first.', 1)), y + 70)
    return update_page(title_line('1.0.0', '28 December 2026', 88) + b + rule(M, y + 12, CW) + title_line('0.5.2', '27 December 2026', y + 24) + c
                       + box(M, 728, CW, 48, pager(1, 4)), 'Back', 'What&#8217;s new')
