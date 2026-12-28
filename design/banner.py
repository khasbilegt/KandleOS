#!/usr/bin/env python3
"""Draws the banner of README.md: the candle, burnt down to a short one, and the name beside it.

Usage: python3 -B design/banner.py SHOT      (SHOT as for build.py) writes docs/images/banner.png
"""
import subprocess, sys, tempfile
from pathlib import Path
from art import candle_disc
from kandle import FONTS, SERIF

W, H = 1200, 360
LEFT = .42      # the disc of light stands just above the table
PAGE = f'''<!doctype html><html lang="en"><head><meta charset="utf-8"><title>KandleOS</title><link href="{FONTS}" rel="stylesheet">
<style>body{{margin:0;background:#fff}}svg{{display:block}}</style></head><body><svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}">
<rect width="{W}" height="{H}" fill="#fff"/><g transform="translate(25 -188)">{candle_disc(LEFT)}</g>
<text x="535" y="206" font-family="{SERIF}" font-style="italic" font-weight="500" font-size="124" fill="#000">KandleOS</text></svg></body></html>'''

out = Path(__file__).resolve().parents[1] / 'docs/images/banner.png'
with tempfile.TemporaryDirectory() as tmp:
    page = Path(tmp) / 'banner.html'
    page.write_text(PAGE)
    print(subprocess.run([sys.argv[1], page, out, str(W), str(H), str(2 * W)], capture_output=True, text=True, check=True).stdout.strip())
