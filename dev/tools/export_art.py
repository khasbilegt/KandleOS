"""Writes the design's icons and the empty-shelf picture as SVG files. Usage: python3 -B dev/tools/export_art.py"""
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "design/lib"))
import kandle, set1, set2  # noqa: E402
drawn = {name: draw for name, draw in kandle.ICONS.items() if name != "plane"}  # no airplane mode
sys.path.insert(0, str(ROOT / "design"))
import nav, nav3  # noqa: E402,F401  the tabs, the panel and the status bar
for name in ("home", "home_on", "library", "library_on", "night", "settings", "wifi_off", "wifi_none", "charging"):
    drawn[name] = kandle.ICONS[name]
# The status bar's battery, empty: kandle/ui/status_bar.lua draws the level.
drawn["battery"] = nav3.cell(0)

icons = ROOT / "kandleos.koplugin/icons"
art = ROOT / "kandleos.koplugin/art"
icons.mkdir(parents=True, exist_ok=True)
art.mkdir(parents=True, exist_ok=True)
HEAD = '<svg xmlns="http://www.w3.org/2000/svg" width="{0}" height="{1}" viewBox="0 0 {0} {1}">'
for name, draw in drawn.items():
    (icons / f"{name}.svg").write_text(HEAD.format(28, 28) + draw("#000") + "</svg>\n")
shelf = set2.shelf_art()
(art / "shelf.svg").write_text(HEAD.format(264, 184) + shelf[shelf.index(">") + 1:] + "\n")
print(len(drawn), "icons")
