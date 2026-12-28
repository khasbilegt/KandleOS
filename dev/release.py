#!/usr/bin/env python3
"""Software updates, the Mac side. See "Sending an update" in docs/DEVELOPING.md.

    dev/release.py keygen                        once: the signing key, and its public half for the Kindle
    dev/release.py pack [--full] [--version X]   .dev/dist/kandleos-<version>-<build>.kandle
    dev/release.py push ADDRESS CODE [FILE]      send it to the Kindle
    dev/release.py publish [--yes]               the version in package.py as a release on GitHub

The signing key is a document in 1Password (`op` asks for approval) and is only ever held in memory. Without
1Password, KANDLEOS_KEY names a file with the key.
"""
import argparse, base64, hashlib, http.client, os, re, shutil, subprocess, sys, tempfile, time, zipfile
from pathlib import Path
from urllib.parse import quote

sys.path.insert(0, str(Path(__file__).resolve().parent))
sys.dont_write_bytecode = True
import package

ROOT = package.ROOT
DIST = ROOT / ".dev/dist"
ITEM, VAULT = "KandleOS release signing key", "Private"
KEY = Path(os.environ["KANDLEOS_KEY"]) if os.environ.get("KANDLEOS_KEY") else None    # None: 1Password
REPO = "khasbilegt/KandleOS"
CHANGELOG = ROOT / "kandleos.koplugin/CHANGELOG.md"
PUBLIC = ROOT / "kandleos.koplugin/kandle/update_key.lua"
MAGIC = b"KANDLEOS-UPDATE 1"
SIGNED = b"KandleOS update 1\n"
LIMIT = 400 * 1024 * 1024    # what the Kindle accepts


_kept = None


def vault(*args, data=None):
    try:
        return subprocess.run(["op", "document", *args, "--vault", VAULT], input=data, capture_output=True, timeout=120)
    except FileNotFoundError:
        sys.exit("The 1Password command line tool (op) is not installed. Or name a key file in KANDLEOS_KEY.")
    except subprocess.TimeoutExpired:
        sys.exit("1Password did not answer. Unlock it and approve the request, then run this again.")


def signing_key(key=KEY):
    """The private key's bytes, from the file `key` or from 1Password; None if there is none."""
    global _kept
    if key:
        return key.read_bytes() if key.is_file() else None
    if _kept is None:
        found = vault("get", ITEM)
        if found.returncode:
            said = found.stderr.decode(errors="replace").strip()
            if "isn't an item" in said:
                return None
            sys.exit(f"1Password: {said}")
        _kept = found.stdout
    return _kept


def openssl(*args, data=None):
    program = next((p for p in ("/opt/homebrew/bin/openssl", shutil.which("openssl")) if p and Path(p).is_file()), None)
    if not program:
        sys.exit("openssl is not installed.")
    result = subprocess.run([program, *map(str, args)], input=data, capture_output=True)
    if result.returncode:
        # Its messages name files and algorithms, never key material.
        sys.exit(f"openssl {args[0]} failed (it must know Ed25519):\n{result.stderr.decode(errors='replace')}")
    return result.stdout


def public_of(key):
    """The 32 raw bytes, base64, of the private key's bytes."""
    return base64.b64encode(openssl("pkey", "-in", "/dev/stdin", "-pubout", "-outform", "DER", data=key)[-32:]).decode()


def public_in(file):
    found = re.fullmatch(r'return "([A-Za-z0-9+/]{43}=)"\s*', file.read_text()) if file.is_file() else None
    return found and found.group(1)


def keygen(key=KEY, public=PUBLIC):
    if signing_key(key) is None:
        if public.exists():
            print(f"There is no private key, but {public.name} has a public one. A new key is made: a Kindle with "
                  "the old one takes no update until a new USB package is on it.")
        made = openssl("genpkey", "-algorithm", "ed25519")
        if key:
            key.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
            with os.fdopen(os.open(key, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600), "wb") as out:
                out.write(made)
            print(f"New private key: {key}. Keep a copy somewhere safe; without it only USB can update the Kindle.")
        else:
            stored = vault("create", "-", "--title", ITEM, "--file-name", "update-key.pem", data=made)
            if stored.returncode or signing_key() != made:
                sys.exit("1Password did not keep the new key. " + stored.stderr.decode(errors="replace").strip())
            print(f"New private key: in 1Password, vault {VAULT}, as {ITEM}.")
    public.write_text(f'return "{public_of(signing_key(key))}"\n')
    print(f"Public key written to {public}.")


def top_changes(dist):
    """What no update carries and differs from the newest USB package here: the start-up hook, and the files to tap
    in taps/. None if there is no package."""
    packages = sorted((p for p in dist.glob("kandleos-*.zip")), key=lambda p: p.stat().st_mtime)
    if not packages:
        return None
    with zipfile.ZipFile(packages[-1]) as z:
        was = {n[len("kandleos/"):]: z.read(n) for n in z.namelist()
               if n == "kandleos/kandleos.conf" or n.startswith("kandleos/taps/")}
    now = {n: data for n, data in package.top_files() if n == "kandleos.conf" or n.startswith("taps/")}
    return sorted(n for n in was.keys() | now.keys() if was.get(n) != now.get(n))


def pack(version=None, full=False, dist=DIST, key=KEY, public=PUBLIC, build=None):
    version = version or package.VERSION
    build = build or int(time.time())
    if not re.fullmatch(r"[0-9A-Za-z][0-9A-Za-z.+-]{0,31}", version):
        sys.exit("The version may hold letters, digits, dots, + and -.")
    private = signing_key(key)
    if private is None:
        sys.exit(f"There is no signing key ({key or '1Password'}). Run: dev/release.py keygen")
    if public_in(public) != public_of(private):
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
        signature = openssl("pkeyutl", "-sign", "-inkey", "/dev/stdin", "-rawin", "-in", Path(folder) / "signed", data=private)
    head = b"%s\n%s\n%d\n" % (MAGIC, base64.b64encode(signature), len(manifest))
    size = len(head) + len(manifest) + sum(map(len, payload))
    if size > LIMIT:
        sys.exit(f"The package would be {size // 1048576} MB; the Kindle takes at most {LIMIT // 1048576} MB.")
    dist.mkdir(parents=True, exist_ok=True)
    target = dist / f"kandleos-{version}-{build}{'-full' if full else ''}.kandle"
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


def changes(version, text=None):
    """(date, notes) of a version in CHANGELOG.md."""
    text = CHANGELOG.read_text() if text is None else text
    found = re.search(rf"^## {re.escape(version)} \((\d{{4}}-\d\d-\d\d)\)\n(.*?)(?=^## |\Z)", text, re.M | re.S)
    if not found or not found.group(2).strip():
        sys.exit(f"CHANGELOG.md says nothing about {version}. Add: ## {version} ({time.strftime('%Y-%m-%d')})")
    return found.group(1), found.group(2).strip() + "\n"


def publish(yes=False):
    """Tag, notes from CHANGELOG.md, and three files: the update, the full update and the USB package."""
    version = package.VERSION
    tag, (_, notes) = f"v{version}", changes(version)

    def git(*args):
        return subprocess.run(["git", *args], cwd=ROOT, check=True, capture_output=True, text=True).stdout.strip()

    if git("status", "--porcelain", "--untracked-files=no"):
        sys.exit("There are changes that are not committed. A release is made from a commit.")
    # package.py takes every file of these folders, also one that git does not have.
    extra = [line[3:] for line in git("status", "--porcelain", "--ignored", "--untracked-files=all", "--",
                                      "kandleos.koplugin", "system").splitlines()
             if not any(part.startswith(".") for part in Path(line[3:].strip('"')).parts)]
    if extra:
        sys.exit("These files are not in git and would be published:\n  " + "\n  ".join(extra))
    if not re.fullmatch(r"\d+(\.\d+)+", version):
        sys.exit(f"The Kindle finds releases by numbers and dots only, not {version!r}.")
    git("fetch", "origin", "main")
    head = git("rev-parse", "HEAD")
    if head != git("rev-parse", "origin/main"):
        sys.exit("HEAD is not what origin/main has. Push main first.")
    there = subprocess.run(["gh", "release", "view", tag, "-R", REPO, "--json", "isDraft", "--jq", ".isDraft"],
                           capture_output=True, text=True)
    if there.returncode == 0:
        sys.exit(f"{tag} is on GitHub already." if there.stdout.strip() != "true" else
                 f"A draft of {tag} was left by a try that was cut off; nobody sees it. Delete it, then publish again:\n"
                 f"  gh release delete {tag} -R {REPO}")
    build = int(time.time())
    files = [pack(version, build=build), pack(version, full=True, build=build), package.build()]
    print(f"{tag} from {head[:7]} to {REPO}:\n\n{notes}")
    for file in files:
        print(f"  {file.name}  ({file.stat().st_size / 1e6:.1f} MB)")
    if not yes and input("\nEveryone can see this. Publish? (yes) ").strip() != "yes":
        sys.exit("Not published.")
    with tempfile.NamedTemporaryFile("w", suffix=".md") as body:
        body.write(notes)
        body.flush()
        # A draft until every file is there: the Kindle does not see drafts.
        subprocess.run(["gh", "release", "create", tag, *map(str, files), "-R", REPO, "--target", head, "--draft",
                        "--title", f"KandleOS {version}", "--notes-file", body.name], check=True)
    subprocess.run(["gh", "release", "edit", tag, "-R", REPO, "--draft=false", "--latest"], check=True)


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
    p = commands.add_parser("publish")
    p.add_argument("--yes", action="store_true", help="do not ask")
    args = parser.parse_args()
    if args.command == "keygen":
        keygen()
    elif args.command == "pack":
        target = pack(args.version, args.full)
        print(f"{target}  ({target.stat().st_size / 1e6:.1f} MB)")
    elif args.command == "publish":
        publish(args.yes)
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
