"""Static instances of the variable fonts in google/fonts, for KOReader's FreeType.

Needs fonttools: python3 -m venv .dev/venv && .dev/venv/bin/pip install fonttools
Usage: .dev/venv/bin/python -B dev/tools/make_fonts.py [opsz]
"""
import sys, tempfile, urllib.request
from pathlib import Path
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "kandleos.koplugin/fonts"
BASE = "https://raw.githubusercontent.com/google/fonts/main/ofl/"
OPSZ = float(sys.argv[1]) if len(sys.argv) > 1 else 14     # matches the widths in design/png
SOURCES = {
    "serif": "piazzolla/Piazzolla%5Bopsz%2Cwght%5D.ttf",
    "italic": "piazzolla/Piazzolla-Italic%5Bopsz%2Cwght%5D.ttf",
    "sans": "commissioner/Commissioner%5BFLAR%2CVOLM%2Cslnt%2Cwght%5D.ttf",
}
PIAZZOLLA, COMMISSIONER = {"opsz": OPSZ}, {"slnt": 0, "FLAR": 0, "VOLM": 0}
INSTANCES = [
    ("Piazzolla-Regular", "serif", 400, PIAZZOLLA), ("Piazzolla-Medium", "serif", 500, PIAZZOLLA),
    ("Piazzolla-Bold", "serif", 700, PIAZZOLLA), ("Piazzolla-Italic", "italic", 400, PIAZZOLLA),
    ("Piazzolla-MediumItalic", "italic", 500, PIAZZOLLA), ("Commissioner-Regular", "sans", 400, COMMISSIONER),
    ("Commissioner-Medium", "sans", 500, COMMISSIONER),
    ("Commissioner-SemiBold", "sans", 600, COMMISSIONER), ("Commissioner-Bold", "sans", 700, COMMISSIONER),
]

OUT.mkdir(parents=True, exist_ok=True)
with tempfile.TemporaryDirectory() as tmp:
    for key, path in SOURCES.items():
        urllib.request.urlretrieve(BASE + path, f"{tmp}/{key}.ttf")
    for family in ("piazzolla", "commissioner"):
        urllib.request.urlretrieve(f"{BASE}{family}/OFL.txt", OUT / f"OFL-{family.capitalize()}.txt")
    for name, source, weight, axes in INSTANCES:
        font = instantiateVariableFont(TTFont(f"{tmp}/{source}.ttf"), {"wght": weight, **axes})
        font.save(OUT / f"{name}.ttf")
        print(name, (OUT / f"{name}.ttf").stat().st_size // 1024, "KB")
