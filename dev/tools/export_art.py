"""Writes the design's icons and pictures (design/art.py, design/pictures.py) as the SVG files the plugin draws, and the page's one icon.
Usage: python3 -B dev/tools/export_art.py
With --shots DIR, what dev/scenarios/boot_pictures.lua drew there: the start-up pictures, and the tile in system/tap.sh."""
import base64, re, shutil, sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
PLUGIN = ROOT / "kandleos.koplugin"
sys.path.insert(0, str(ROOT / "design"))
import art, pictures  # noqa: E402

HEAD = '<svg xmlns="http://www.w3.org/2000/svg" width="{0}" height="{1}" viewBox="0 0 {0} {1}">'
# The status bar's battery is empty: kandle/ui/status_bar.lua draws the level.
for name, body in art.ICONS.items():
    (PLUGIN / "icons" / f"{name}.svg").write_text(HEAD.format(28, 28) + body + "</svg>\n")
# The candle itself is art/candle.lua: it is drawn for what is left of the book.
files = ["empty", "quote_mark"] + [n for n in pictures.PICTURES if n.startswith("lock_")]
for name in files:
    w, h, body = pictures.PICTURES[name]
    (PLUGIN / "art" / f"{name}.svg").write_text(HEAD.format(w, h) + body() + "</svg>\n")
# The KandleOS tile in Amazon's library and the sample books' covers: dev/scenarios/boot_pictures.lua sets their words.
for name in ("library_cover", "dune", "three_body", "guide", "kubernetes", "hamming"):
    w, h, body = pictures.PICTURES[name]
    (ROOT / "dev/art" / f"{name}.svg").write_text(HEAD.format(w, h) + body() + "</svg>\n")
add = art.ICONS["add"].replace("#000", "currentColor")
page = PLUGIN / "web/send.html"
text, n = re.subn(r'(<svg viewBox="0 0 28 28"[^>]*>).*?(</svg>)', lambda m: m[1] + add + m[2], page.read_text())
assert n == 1, "the icon in send.html"
page.write_text(text)
stale = {p.stem for p in (PLUGIN / "icons").glob("*.svg")} - set(art.ICONS)
stale |= {p.stem for p in (PLUGIN / "art").glob("*.svg")} - set(files)
print(len(art.ICONS), "icons,", len(files), "pictures; no longer drawn:", sorted(stale) or "none")

if sys.argv[1:2] == ["--shots"]:
    shots = Path(sys.argv[2])
    for name in ("tap", "opening", "amazon"):
        shutil.copyfile(shots / f"{name}.png", PLUGIN / "art/boot" / f"{name}.png")
    for name in ("dune", "three_body", "guide", "kubernetes", "hamming"):    # for dev/tools/fixtures.py
        shutil.copyfile(shots / f"{name}.png", ROOT / "dev/art" / f"{name}.png")
    # KindleModding's sh_integration reads "# Icon: " in the first six lines of a script.
    tap = ROOT / "system/tap.sh"
    lines = [line for line in tap.read_text().splitlines() if not line.startswith("# Icon: ")]
    lines.insert(3, "# Icon: data:image/png;base64," + base64.b64encode((shots / "tile.png").read_bytes()).decode())
    tap.write_text("\n".join(lines) + "\n")
    print("tap.sh", tap.stat().st_size, "bytes")
