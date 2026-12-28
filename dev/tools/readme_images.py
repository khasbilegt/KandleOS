"""Puts the pictures of dev/scenarios/readme.lua into docs/images, 744 wide with a thin edge. Needs macOS's sips.
splash.png is the picture KandleOS starts with, phone.png a browser's picture of kandleos.koplugin/web/send.html with three books in its list.
    python3 dev/run.py shoot dev/scenarios/readme.lua --out .dev/shots/readme && python3 dev/tools/readme_images.py"""
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
for name in ("splash", "explain", "ask", "ai-key", "add-books", "home", "library", "lockscreen", "phone"):
    source, target = ROOT / f".dev/shots/readme/{name}.png", ROOT / f"docs/images/{name}.png"
    if name == "splash":
        source = ROOT / "kandleos.koplugin/art/boot/opening.png"
    if not source.exists():
        print("kept", name)
        continue
    subprocess.run(["sips", "--resampleHeightWidth", "988", "741", source, "--out", target], check=True, stdout=subprocess.DEVNULL)
    subprocess.run(["sips", "--padToHeightWidth", "992", "745", "--padColor", "999999", target], check=True, stdout=subprocess.DEVNULL)
    print("docs/images/" + name + ".png")
