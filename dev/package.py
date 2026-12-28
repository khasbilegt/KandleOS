#!/usr/bin/env python3
"""Builds .dev/dist/kandleos-<version>.zip, to unpack on the Kindle's storage. See docs/SYSTEM-LAYER.md."""
import hashlib, sys, tarfile, time, zipfile
from pathlib import Path, PurePosixPath

ROOT = Path(__file__).resolve().parent.parent
VERSION = "1.0.0"
# KOReader for Kindle firmware 5.16.3 and later (hard float). Put the file in .dev/kindle/.
KOREADER = "koreader-kindlehf-v2026.07.2-439-g7bf98a8_2026-12-22.tar.xz"
URL = f"https://build.koreader.rocks/download/nightly/2026.07.2-439-g7bf98a8/{KOREADER}"
SHA256 = "56fe230a3c1c642fe8bbd0a96ed17d51a8bc83e3bd530a9f62494bea57af514c"
SCRIPTS = ("kandleos.conf", "try.sh", "install.sh", "uninstall.sh", "check.sh", "boot-tap.sh")

SETTINGS = """return {
    ["color_rendering"] = false,
    ["home_dir"] = "/mnt/us/documents",
    ["lastdir"] = "/mnt/us/documents",
    ["kandleos_theme"] = "paper",
    ["quickstart_shown_version"] = 999999999999,
}
"""

README = """KandleOS {version}

Copy the "kandleos" folder to the top of the Kindle's storage, then copy "KandleOS.sh" from it into the
documents folder. Do not replace the documents folder: your books are in it.
With a kandleos folder already there, delete kandleos/a first (a file of the old version left in it would still
run), then copy the files into kandleos and overwrite the old ones. Do not let the computer replace the kandleos
folder itself: that removes data, where your settings are.
If the old version still opens after that, delete kandleos/b as well. Then open KandleOS the way you did before:
tap "KandleOS", or, only if the Kindle already started with it, "KandleOS boot 3 - every start".
The Kindle must be a jailbroken Paperwhite 11 or 12 with firmware 5.16.3 or later, Amazon's updates blocked and
no passcode set.

App mode: KandleOS when you want it. Nothing on the system is changed. Close KOReader, then tap "KandleOS" in
Amazon's library. If it does not open, the reason is on the screen and in kandleos/data/try.log. In KandleOS,
Settings > Close or turn off leads back to Amazon's library.
The same over SSH: sh /mnt/us/kandleos/try.sh

Full mode: the Kindle starts with KandleOS. Go through these steps in order.
The files to tap are in the "taps" folder: copy the one you need into the documents folder.

1. Use app mode first, and see that reading, sleep and Wi-Fi work.
2. Check the way back. The next restart waits a minute: connect the cable and see whether the
   computer shows the Kindle. Then Amazon's system starts. Tap "KandleOS boot 1 - USB test".
3. Start it once. The next restart opens KandleOS; the one after opens Amazon's system.
   Tap "KandleOS boot 2 - start once", unplug the cable, then restart.
4. Keep it, only when everything works. Tap "KandleOS boot 3 - every start". "KandleOS boot off" undoes it.
   From then on, Settings > Start-up in KandleOS switches between the two.

Getting back to Amazon's system from full mode:
  - in KandleOS: Settings, Restart or turn off, Restart into Amazon's system;
  - tap the screen while it says "Starting KandleOS";
  - to stay on Amazon's system, put an empty file named SAFE in the kandleos folder;
  - if the screen is stuck, hold the power button for 40 seconds, then tap when it starts.
It also goes back on its own after repeated crashes or two failed starts.
After two failed starts, put a file named RETRY in the kandleos folder to try KandleOS again.

Removing it (books stay):
       sh /mnt/us/kandleos/uninstall.sh
"""


def koreader():
    """(path in the slot, bytes, mode) of the engine."""
    archive = ROOT / ".dev/kindle" / KOREADER
    if not archive.is_file():
        sys.exit(f"missing {archive}\nDownload it from {URL}")
    if hashlib.sha256(archive.read_bytes()).hexdigest() != SHA256:
        sys.exit(f"sha256 mismatch: {archive}")
    with tarfile.open(archive) as tar:
        for member in tar:
            path = PurePosixPath(member.name)
            if path.parts[0] != "koreader" or member.isdir():
                continue    # the rest of the archive is the KUAL launcher
            if not member.isfile() or ".." in path.parts:
                sys.exit(f"unexpected entry in the archive: {member.name}")
            yield str(path), tar.extractfile(member).read(), member.mode


def bad_path(path):
    """Why the Kindle's updater would refuse this path, or None."""
    if path.startswith("/") or "\\" in path or any(ord(c) < 32 or ord(c) == 127 for c in path):
        return "not a plain relative path"
    if any(part in ("", "..") or part.endswith((".", " ")) for part in path.split("/")):
        return "a part is empty, or ends in a dot or a space"


def release_files(version, build):
    """One release: (path in the slot, bytes, mode, engine). The USB package and an update both carry this."""
    files = [(path, data, mode, True) for path, data, mode in koreader()]
    plugin = ROOT / "kandleos.koplugin"
    for file in sorted(plugin.rglob("*")):
        relative = file.relative_to(plugin)
        if file.is_file() and not any(part.startswith(".") for part in relative.parts):
            files.append((f"koreader/plugins/kandleos.koplugin/{relative.as_posix()}", file.read_bytes(), 0o644, False))
    for name in ("session.sh", "picture.sh"):
        files.append((name, (ROOT / "system" / name).read_bytes(), 0o755, False))
    # session.sh puts these beside the slots once the release has had a good start.
    files += [(f"top/{name}", data, 0o644, False) for name, data in top_files() if "/" not in name]
    files.append(("release", f"{version}\n{build}\n".encode(), 0o644, False))
    seen = set()
    for path, *_ in files:
        if bad_path(path) or path.lower() in seen:
            sys.exit(f"cannot be on the Kindle: {path!r} ({bad_path(path) or 'the same name twice, ignoring case'})")
        seen.add(path.lower())
    return files


def top_files():
    """What sits beside the slots: (name, bytes)."""
    system = ROOT / "system"
    return ([(name, (system / name).read_bytes()) for name in SCRIPTS]
            + [("settings.default.lua", SETTINGS.encode())]    # session.sh copies it on a first start
            + [("KandleOS.sh", (system / "tap.sh").read_bytes())]
            + [(f"taps/{tap.name}", tap.read_bytes()) for tap in sorted((system / "taps").glob("*.sh"))])


def add(out, name, data, built, mode=0o644):
    # Dated by the build: a copy that compares size and time must see a new file as changed.
    info = zipfile.ZipInfo(name, date_time=time.localtime(built)[:6])
    info.external_attr = (0o100000 | mode) << 16
    info.compress_type = zipfile.ZIP_DEFLATED
    out.writestr(info, data)


def build(dist=ROOT / ".dev/dist"):
    dist.mkdir(parents=True, exist_ok=True)
    target = dist / f"kandleos-{VERSION}.zip"
    partial = target.with_suffix(".part")
    built = int(time.time())
    with zipfile.ZipFile(partial, "w") as out:
        for path, data, mode, _ in release_files(VERSION, built):
            add(out, f"kandleos/a/{path}", data, built, mode)
        # Only in a USB package, never in an update: install.sh and try.sh tell the two apart by it.
        add(out, "kandleos/a/usb", b"", built)
        for name, data in top_files():
            add(out, f"kandleos/{name}", data, built, 0o755)
        add(out, "kandleos/README.txt", README.format(version=VERSION).encode(), built)
    partial.replace(target)
    return target


def key_warning():
    """Why a Kindle with this package could not be updated over Wi-Fi from this computer, or None."""
    import release
    private = release.signing_key()
    if private is None:
        return f"There is no signing key ({release.KEY or '1Password'})."
    if release.public_in(release.PUBLIC) != release.public_of(private):
        return f"{release.PUBLIC.name} is not the public half of this computer's signing key."


if __name__ == "__main__":
    print(build())
    warning = key_warning()
    if warning:
        print(f"Warning: {warning} With this package on it, a Kindle takes no update from this computer.\n"
              "Run dev/release.py keygen, then this again, before you copy the package.")
