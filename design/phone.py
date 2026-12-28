"""The screens with a code for the phone: books, a photo and the AI key come over Wi-Fi, from the phone's own browser."""
from kandle import *

ADDRESS, CODE = '192.0.2.17:8780', '4827'      # samples: an address kept for documentation

def qr(px=9, n=29, seed=4827):
    """Looks like a QR code and is none."""
    r = random.Random(seed)
    g = [[r.random() < .47 for _ in range(n)] for _ in range(n)]
    def put(x, y, v):
        if 0 <= x < n and 0 <= y < n:
            g[y][x] = v
    for ox, oy in ((0, 0), (n-7, 0), (0, n-7)):            # finders with their white margin
        for y in range(-1, 8):
            for x in range(-1, 8):
                put(ox+x, oy+y, max(abs(x-3), abs(y-3)) in (0, 1, 3))
    for i in range(8, n-8):                                # timing
        put(i, 6, i % 2 == 0); put(6, i, i % 2 == 0)
    for y in range(-2, 3):                                 # alignment
        for x in range(-2, 3):
            put(n-7+x, n-7+y, max(abs(x), abs(y)) != 1)
    return svg(n*px, n*px, path(''.join(f'M{x*px} {y*px}h{px}v{px}h-{px}z' for y in range(n) for x in range(n) if g[y][x])))

def center(s, y, size=17, face=SANS, weight=400, lh=22, style=''):
    return box(M, y, CW, lh, text(s, size, face, weight, lh=lh, style='text-align:center;' + style))

def code_screen(title, back, href, hint, y=(144, 444, 468, 500, 572, 602)):
    """y: the code, the rule under it, the address with its label, the code to type with its label."""
    b = screen_head(title, back, href)
    for i, line in enumerate(hint):
        b += center(line, (92 if len(hint) == 1 else 88) + 28 * i, 19, SERIF, lh=28)
    b += box(170, y[0], 261, 261, qr()) + rule(M, y[1], CW)
    b += center('Or type this address on your phone', y[2], weight=600) + center(ADDRESS, y[3], 36, weight=600, lh=44)
    return b + center('Then enter this code', y[4], weight=600) + center(CODE, y[5], 56, weight=600, lh=68, style='letter-spacing:14px;padding-left:14px')

POINT = 'Point your phone&#8217;s camera at this code'

def add_books():
    b = code_screen('Add books', 'Library', 'Library', (POINT + '.',))
    b += box(M, 676, CW, 48, row([text('Network: Harbour', 19, SERIF, lh=48, style='flex:1'), key('Change', 132)], 16))
    return shell('Add books', b + rule(M, 732, CW)
                 + footnote(M, 744, CW, 'Use the same network on both, and only one you trust: the phone page is not encrypted.'))

def send_photo():
    b = code_screen('Send a photo', 'Lockscreen', 'LockStyles', (POINT + '.',)) + rule(M, 700, CW)
    return shell('Send a photo', b + footnote(M, 716, CW, 'Use the same Wi-Fi on both, and only one you trust: the phone page is not encrypted. It takes one '
                                              'photo and the &#8220;if found&#8221; words, and closes when you leave this screen.', 3))

def ai_key():
    b = code_screen('Claude key', 'AI', 'Ai', (POINT + ',', 'then paste your key on the page that opens.'), (164, 456, 476, 502, 566, 592))
    return shell('Add your Claude key', b + box(M, 712, CW, 60, text('The key stays on this Kindle, in its own file. Send it over a Wi-Fi network you trust.',
                                                                     19, SERIF, lh=28)))
