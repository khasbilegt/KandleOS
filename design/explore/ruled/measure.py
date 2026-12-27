#!/usr/bin/env python3
"""How much of the screen a step between two screens has to change. Usage: python3 -B measure.py [PNG_DIR ...] (needs Pillow)

changed: pixels that differ. erased: black that turns white, which can leave a ghost. box: the one rectangle round all changes.
lines: long lines across that stay / vanish / appear, and how many sit off the skeleton (multiples of 72 units).
"""
import os, sys
from PIL import Image, ImageChops
HERE = os.path.dirname(os.path.abspath(__file__))
STEPS = (('Main', 'Library'), ('Library', 'Settings'), ('Settings', 'Main'), ('Main', 'Quick'), ('Quick', 'Main'),
         ('Reader', 'Select'), ('Select', 'Explain'), ('Explain', 'Select'), ('Lock', 'Passcode'))
def load(d, n): return Image.open(os.path.join(d, n + '.png')).convert('L')
def lines(im):
    """Lower edge, in design units, of every line at least 97% of the width across and at most 8 units thick."""
    W, H = im.size; k = W / 600
    mask = im.point(lambda v: 255 if v < 224 else 0).resize((1, H), Image.Resampling.BOX)
    ys = [y for y in range(H) if mask.getpixel((0, y)) >= 247]
    out = []
    for y in ys:
        if out and y - out[-1][1] <= 1: out[-1][1] = y
        else: out.append([y, y])
    return {round((b + 1) / k) for a, b in out if b - a < 8 * k}
def step(a, b):
    d = ImageChops.difference(a, b).point(lambda v: 255 if v >= 17 else 0); n = a.width * a.height
    e = ImageChops.darker(a.point(lambda v: 255 if v < 64 else 0), b.point(lambda v: 255 if v > 200 else 0))
    x = d.getbbox() or (0, 0, 0, 0)
    return d.histogram()[255] / n, e.histogram()[255] / n, (x[2] - x[0]) * (x[3] - x[1]) / n
if __name__ == '__main__':
    for d in sys.argv[1:] or [os.path.join(HERE, 'png')]:
        print(d)
        names = sorted({n for s in STEPS for n in s})
        im = {n: load(d, n) for n in names}; ln = {n: lines(i) for n, i in im.items()}
        for n in names: print(f'  {n:9} lines {sorted(ln[n])}')
        for a, b in STEPS:
            c, e, x = step(im[a], im[b]); A, B = ln[a], ln[b]
            keep = {y for y in A if any(abs(y - z) <= 1 for z in B)}; new = {z for z in B if not any(abs(y - z) <= 1 for y in A)}
            off = [y for y in A | B if min(y % 72, 72 - y % 72) > 1]
            print(f'  {a:>8} > {b:8} changed {c*100:4.1f}%  erased {e*100:4.1f}%  box {x*100:3.0f}%  lines stay {len(keep)} vanish {len(A)-len(keep)} appear {len(new)}  off {len(off)}')
