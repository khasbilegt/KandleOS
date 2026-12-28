"""Lays a screenshot beside its design and as a red/cyan overlay. Needs Pillow (.dev/venv).

Usage: .dev/venv/bin/python -B dev/tools/compare.py shot.png design/png/Home.png out.png
out.png: design, screenshot, overlay (design red, screenshot cyan; black where both have ink).
"""
import sys
from PIL import Image

shot, design, out = sys.argv[1:4]
a = Image.open(design).convert("L")
b = Image.open(shot).convert("L").resize(a.size)
overlay = Image.merge("RGB", (b, a, a))
sheet = Image.new("RGB", (a.width * 3 + 40, a.height), (128, 128, 128))
for i, image in enumerate((a.convert("RGB"), b.convert("RGB"), overlay)):
    sheet.paste(image, (i * (a.width + 20), 0))
sheet.save(out)
