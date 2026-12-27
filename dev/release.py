#!/usr/bin/env python3
"""Software updates, the Mac side. See "Sending an update" in docs/DEVELOPING.md.

    dev/release.py keygen                        once: the signing key, and its public half for the Kindle
    dev/release.py pack [--full] [--version X]   .dev/dist/kandleos-<version>-<build>.kandle
    dev/release.py push ADDRESS CODE [FILE]      send it to the Kindle
"""
import argparse, base64, hashlib, http.client, os, re, shutil, subprocess, sys, tempfile, time, zipfile
from pathlib import Path
from urllib.parse import quote

sys.path.insert(0, str(Path(__file__).resolve().parent))
sys.dont_write_bytecode = True
import package

ROOT = package.ROOT
DIST = ROOT / ".dev/dist"
KEY = Path.home() / ".config/kandleos/update-key.pem"    # never leaves this folder
PUBLIC = ROOT / "kandleos.koplugin/kandle/update_key.lua"
MAGIC = b"KANDLEOS-UPDATE 1"
SIGNED = b"KandleOS update 1\n"
LIMIT = 400 * 1024 * 1024    # what the Kindle accepts


def openssl(*args):
    program = next((p for p in ("/opt/homebrew/bin/openssl", shutil.which("openssl")) if p and Path(p).is_file()), None)
    if not program:
        sys.exit("openssl is not installed.")
    result = subprocess.run([program, *map(str, args)], capture_output=True)
    if result.returncode:
        # Its messages name files and algorithms, never key material.
        sys.exit(f"openssl {args[0]} failed (it must know Ed25519):\n{result.stderr.decode(errors='replace')}")
    return result.stdout


def public_of(key):
    """The 32 raw bytes, base64."""
    return base64.b64encode(openssl("pkey", "-in", key, "-pubout", "-outform", "DER")[-32:]).decode()


def public_in(file):
    found = re.fullmatch(r'return "([A-Za-z0-9+/]{43}=)"\s*', file.read_text()) if file.is_file() else None
    return found and found.group(1)


def keygen(key=KEY, public=PUBLIC):
    if not key.exists():
        if public.exists():
            print(f"There is no private key, but {public.name} has a public one. A new key is made: a Kindle with "
                  "the old one takes no update until a new USB package is on it.")
        key.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
        key.parent.chmod(0o700)
        old = os.umask(0o077)
        try:
            # Made beside the target and linked into place, which never replaces a key that is there.
            with tempfile.TemporaryDirectory(dir=key.parent) as folder:
                made = Path(folder) / "key"
                openssl("genpkey", "-algorithm", "ed25519", "-out", made)
                made.chmod(0o600)
                os.link(made, key)
        finally:
            os.umask(old)
        print(f"New private key: {key}. Keep a copy somewhere safe; without it only USB can update the Kindle.")
    public.write_text(f'return "{public_of(key)}"\n')
    print(f"Public key written to {public}.")


def top_changes(dist):
    """The files beside the slots that differ from the newest USB package here; None if there is none."""
    packages = sorted((p for p in dist.glob("kandleos-*.zip")), key=lambda p: p.stat().st_mtime)
    if not packages:
        return None
    with zipfile.ZipFile(packages[-1]) as z:
        was = {n[len("kandleos/"):]: z.read(n) for n in z.namelist()
               if not n.startswith(("kandleos/a/", "kandleos/data/")) and n != "kandleos/README.txt"}
    now = dict(package.top_files())
    return sorted(n for n in was.keys() | now.keys() if was.get(n) != now.get(n))


def pack(version=None, full=False, dist=DIST, key=KEY, public=PUBLIC, build=None):
    version = version or package.VERSION
    build = build or int(time.time())
    if not re.fullmatch(r"[0-9A-Za-z][0-9A-Za-z.+-]{0,31}", version):
        sys.exit("The version may hold letters, digits, dots, + and -.")
    if not key.is_file():
        sys.exit(f"There is no signing key ({key}). Run: dev/release.py keygen")
    if public_in(public) != public_of(key):
        sys.exit(f"{public} does not belong to the signing key. Run: dev/release.py keygen")
    lines, payload = [f"version {version}", f"build {build}"], []
    for path, data, _, engine in package.release_files(version, build):
        # KOReader removes the marker once a one-time user patch has run: always carried, so that it cannot
        # make the Kindle ask for the full update.
        send = full or not engine or path == "koreader/update_once.marker"
        lines.append(f"{hashlib.sha256(data).hexdigest()} {len(data)} {'+' if send else '='} {path}")
        if send:
            payload.append(data)
    manifest = ("\n".join(lines) + "\n").encode()
    with tempfile.TemporaryDirectory() as folder:
        (Path(folder) / "signed").write_bytes(SIGNED + manifest)
        signature = openssl("pkeyutl", "-sign", "-inkey", key, "-rawin", "-in", Path(folder) / "signed")
    head = b"%s\n%s\n%d\n" % (MAGIC, base64.b64encode(signature), len(manifest))
    size = len(head) + len(manifest) + sum(map(len, payload))
    if size > LIMIT:
        sys.exit(f"The package would be {size // 1048576} MB; the Kindle takes at most {LIMIT // 1048576} MB.")
    dist.mkdir(parents=True, exist_ok=True)
    target = dist / f"kandleos-{version}-{build}.kandle"
    partial = target.with_suffix(".part")
    with partial.open("wb") as out:
        for piece in (head, manifest, *payload):
            out.write(piece)
    partial.replace(target)

    changed = top_changes(dist)
    if changed is None:
        print("Warning: no USB package here to compare with. An update never changes the files beside the slots.")
    elif changed:
        print("Warning: these differ from the last USB package, and an update does not carry them: "
              + ", ".join(changed))
    return target


class Refused(Exception):
    pass


def push(address, code, file, progress=lambda percent: None):
    """Sends `file` to the Kindle's screen at `address` ("192.168.1.5:8780") with its four-digit `code`."""
    address = re.sub(r"^https?://", "", address.strip()).split("/")[0]
    if ":" not in address:
        address += ":8780"
    if not re.fullmatch(r"[^:\s]+:\d{1,5}", address):
        raise Refused("Type the address as the Kindle shows it, for example 192.168.1.5:8780.")
    if not re.fullmatch(r"\d{4}", code):
        raise Refused("The code is the four digits on the Kindle's screen.")
    with file.open("rb") as f:
        if f.readline(64) != MAGIC + b"\n":
            raise Refused(f"{file.name} is not a KandleOS update.")
    size = file.stat().st_size
    host, port = address.rsplit(":", 1)

    def connect():
        return http.client.HTTPConnection(host, int(port), timeout=90)

    def answer(c):
        r = c.getresponse()
        text = r.read().decode(errors="replace").strip()
        c.close()
        return r, text

    try:
        c = connect()
        c.request("POST", "/code", f"code={code}", {"Content-Type": "application/x-www-form-urlencoded"})
        r, text = answer(c)
        home = r.getheader("Location", "")
        if r.status != 303 or not re.fullmatch(r"/[0-9a-f]+", home):
            if "Too many wrong codes" in text:
                raise Refused("Too many wrong codes. Close the screen on the Kindle and open it again.")
            if "not the code" in text:
                raise Refused("That is not the code on the Kindle.")
            raise Refused("The Kindle did not accept the request. Type the address exactly as its screen shows it.")
        query = f"?name={quote(file.name, safe='')}"
        c = connect()
        c.request("POST", f"{home}/check{query}&size={size}")    # before the bytes travel
        r, text = answer(c)
        if r.status != 200:
            raise Refused(text or "The Kindle refused the file.")
        c = connect()
        c.putrequest("POST", f"{home}/upload{query}", skip_accept_encoding=True)
        c.putheader("Content-Type", "application/octet-stream")
        c.putheader("Content-Length", str(size))
        c.endheaders()
        sent = 0
        try:
            with file.open("rb") as f:
                while chunk := f.read(65536):
                    c.send(chunk)
                    sent += len(chunk)
                    progress(sent * 100 // size)
        except (BrokenPipeError, ConnectionResetError):
            pass    # the Kindle answered early: read why
        r, text = answer(c)
        if r.status != 200:
            raise Refused(text or "The Kindle refused the file.")
    except (OSError, http.client.HTTPException):
        raise Refused(f"Could not reach the Kindle at {address}, or the connection was lost. Both must be on the "
                      "same Wi-Fi, with the Kindle's screen still open.")


def main():
    parser = argparse.ArgumentParser(description="Signed KandleOS updates.")
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("keygen")
    p = commands.add_parser("pack")
    p.add_argument("--full", action="store_true", help="carry the engine too")
    p.add_argument("--version")
    p = commands.add_parser("push")
    p.add_argument("address")
    p.add_argument("code")
    p.add_argument("file", nargs="?", type=Path)
    args = parser.parse_args()
    if args.command == "keygen":
        keygen()
    elif args.command == "pack":
        target = pack(args.version, args.full)
        print(f"{target}  ({target.stat().st_size / 1e6:.1f} MB)")
    else:
        newest = sorted(DIST.glob("*.kandle"), key=lambda f: f.stat().st_mtime)
        file = args.file or (newest[-1] if newest else None)
        if not file or not file.is_file():
            sys.exit("There is no package to send. Run: dev/release.py pack")

        def progress(percent):
            if sys.stdout.isatty():
                print(f"\rSending {file.name}: {percent}%", end="", flush=True)

        try:
            push(args.address, args.code, file, progress)
        except Refused as error:
            sys.exit(f"\n{error}")
        print(f"\nSent {file.name}. The Kindle checks it now; follow its screen.")


if __name__ == "__main__":
    main()
