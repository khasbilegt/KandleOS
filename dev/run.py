#!/usr/bin/env python3
"""KandleOS dev loop. See docs/DEVELOPING.md."""
import argparse, hashlib, os, re, shutil, subprocess, sys, tarfile, urllib.request, uuid
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DEV = ROOT / ".dev"
RUNTIME = DEV / "koreader"
FIXTURES = DEV / "fixtures"
PLUGIN = ROOT / "kandleos.koplugin"
VERSION = "v2026.07.2-439-g7bf98a8"
ARCHIVE = f"koreader-linux-arm64-{VERSION}_2026-12-22.tar.xz"
URL = f"https://build.koreader.rocks/download/nightly/{VERSION[1:]}/{ARCHIVE}"
SHA256 = "f5dbef35d526557f7779c79cb8a1afdc50256949954bbf6ee9aeb1f1082d8dce"
# Any arm64 Debian 12 or newer image will do: only its C library, sh and timeout are used. Never pulled.
IMAGES = [os.environ.get("KANDLE_IMAGE"), "debian:bookworm-slim", "node:24.22.0-bookworm-slim",
          "bitnamilegacy/minio:2025.5.24-debian-12-r5"]
SIZES = ("1236x1648", "1264x1680")


def fetch(args):
    if (RUNTIME / "bin/koreader").exists():
        print("runtime present:", RUNTIME)
        return
    local = os.environ.get("KANDLE_RUNTIME")
    if local:
        shutil.copytree(local, RUNTIME, symlinks=True)
        return
    DEV.mkdir(exist_ok=True)
    archive = DEV / ARCHIVE
    print("downloading", URL)
    request = urllib.request.Request(URL, headers={"User-Agent": "dev-fetch/1.0"})
    with urllib.request.urlopen(request, timeout=120) as response, archive.open("wb") as target:
        shutil.copyfileobj(response, target)
    if hashlib.sha256(archive.read_bytes()).hexdigest() != SHA256:
        archive.unlink()
        sys.exit("sha256 mismatch")
    RUNTIME.mkdir(exist_ok=True)
    with tarfile.open(archive) as t:
        t.extractall(RUNTIME, filter="tar")
    archive.unlink()


def image():
    for name in filter(None, IMAGES):
        found = subprocess.run(["docker", "image", "inspect", name, "--format", "{{.Architecture}}"], capture_output=True, text=True)
        if found.stdout.strip() == "arm64":
            return name
    sys.exit("Docker is not running, or no arm64 Debian image is present (set KANDLE_IMAGE)")


def docker(mounts, env, command, timeout=120):
    name = "kandle-" + uuid.uuid4().hex[:10]
    cmd = ["docker", "run", "--rm", "--pull=never", "--platform", "linux/arm64", "--name", name,
           "--network", "none", "--user", "0", "--entrypoint", "timeout", "-v", f"{RUNTIME}:/ko:ro"]
    for source, target, mode in mounts:
        cmd += ["-v", f"{source}:{target}:{mode}"]
    for key, value in env.items():
        cmd += ["-e", f"{key}={value}"]
    cmd += [image(), str(timeout)] + command
    try:
        return subprocess.run(cmd, capture_output=True, text=True, errors="replace", timeout=timeout + 60)
    except subprocess.TimeoutExpired:
        subprocess.run(["docker", "rm", "-f", name], capture_output=True)
        raise


def header(scenario, key, default):
    match = re.search(rf"^--\s*{key}:\s*(.+?)\s*$", scenario.read_text(), re.M)
    return match.group(1) if match else default


def lua_string(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"') + '"'


def make_home(run_dir, books, theme, portable, extra):
    home = run_dir / "home"
    config = home / ".config/koreader"
    if portable:    # the Kindle's layout: data directory is KOReader's own, "."
        config = run_dir / "app"
        shutil.copytree(RUNTIME / "lib/koreader", config, symlinks=True)
    (config / "patches").mkdir(parents=True, exist_ok=True)
    (config / "plugins").mkdir(exist_ok=True)
    (home / "books").mkdir(parents=True)
    shutil.copy(ROOT / "dev/harness.lua", config / "patches/2-kandle-harness.lua")
    if books != "empty":
        available = {p.stem: p for p in FIXTURES.iterdir() if p.is_file()} if FIXTURES.exists() else {}
        # fixtures/stock: files for pp_stock, only by name, so that "all" stays the library of the others.
        stock = {p.stem: p for p in (FIXTURES / "stock").iterdir()} if (FIXTURES / "stock").exists() else {}
        names = sorted(available) if books == "all" else books.split()
        available = {**stock, **available}
        for name in names:
            if name not in available:
                sys.exit(f"no fixture '{name}', run: dev/run.py fixtures")
            shutil.copy(available[name], home / "books" / available[name].name)
    settings = {"home_dir": lua_string("/root/books"), "lastdir": lua_string("/root/books"),
                "quickstart_shown_version": "999999999999", "color_rendering": "false",
                "kandleos_theme": lua_string(theme), **extra}
    body = "".join(f"    [{lua_string(k)}] = {v},\n" for k, v in settings.items())
    (config / "settings.reader.lua").write_text("return {\n" + body + "}\n")
    return home, config


def shoot(args):
    fetch(args)
    scenario = Path(args.scenario).resolve()
    size = args.size or header(scenario, "size", SIZES[0])
    width, height = size.split("x")
    books = args.books or header(scenario, "books", "all")
    theme = args.theme or header(scenario, "theme", "paper")
    out = Path(args.out or DEV / "shots" / scenario.stem).resolve()
    out.mkdir(parents=True, exist_ok=True)
    (out / "result.txt").unlink(missing_ok=True)
    run_dir = DEV / "runs" / f"{scenario.stem}-{uuid.uuid4().hex[:6]}"
    portable = args.portable or header(scenario, "portable", "no") == "yes"
    home, config = make_home(run_dir, books, theme, portable, dict(s.split("=", 1) for s in args.set))
    mounts = [(home, "/root", "rw"), (out, "/out", "rw"), (ROOT / "dev", "/dev-kandle", "ro"),
              (scenario, "/scenario.lua", "ro"), (PLUGIN, ("/app" if portable else "/root/.config/koreader") + "/plugins/kandleos.koplugin", "ro")]
    command = ["/ko/bin/koreader"]
    if portable:
        mounts.insert(0, (config, "/app", "rw"))
        command = ["/bin/sh", "-c", "cd /app && LC_ALL=en_US.UTF-8 ./reader.lua"]
    env = {"HOME": "/root", "SDL_VIDEO_DRIVER": "offscreen", "EMULATE_READER_W": width, "EMULATE_READER_H": height,
           "EMULATE_READER_DPI": "300", "KANDLE_SCENARIO": "/scenario.lua"}
    for pair in args.env:
        key, value = pair.split("=", 1)
        env[key] = value
    result = docker(mounts, env, command, args.timeout)
    log = result.stdout + result.stderr
    (out / "koreader.log").write_text(log)
    status = (out / "result.txt").read_text().strip() if (out / "result.txt").exists() else "no result (crash or timeout)"
    for line in log.splitlines():
        if re.search(r"KandleOS|HARNESS| ERROR |stack traceback|\.lua:\d+:", line):
            print(line)
    print("result:", status)
    print("out:", out)
    if args.keep:
        print("home:", home)
    else:
        shutil.rmtree(run_dir, ignore_errors=True)
    if status != "ok":
        print("\n".join(log.splitlines()[-25:]))
        sys.exit(1)


def test(args):
    fetch(args)
    specs = args.specs or sorted("/repo/" + str(p.relative_to(ROOT)) for p in (ROOT / "dev/tests").glob("*_spec.lua"))
    result = docker([(ROOT, "/repo", "ro")], {}, ["/bin/sh", "-c",
                    "cd /ko/lib/koreader && ./luajit /repo/dev/spec.lua " + " ".join(specs)])
    print(result.stdout + result.stderr, end="")
    sys.exit(result.returncode)


def fixtures(args):
    sys.path.insert(0, str(ROOT / "dev/tools"))
    import fixtures as maker
    maker.build(FIXTURES)


def main():
    parser = argparse.ArgumentParser(prog="dev/run.py")
    sub = parser.add_subparsers(dest="command", required=True)
    sub.add_parser("fetch").set_defaults(func=fetch)
    sub.add_parser("fixtures").set_defaults(func=fixtures)
    p = sub.add_parser("shoot")
    p.add_argument("scenario")
    p.add_argument("--out")
    p.add_argument("--size", help="WxH, e.g. " + " or ".join(SIZES))
    p.add_argument("--books", help="all, empty, or fixture names")
    p.add_argument("--theme")
    p.add_argument("--env", action="append", default=[])
    p.add_argument("--set", action="append", default=[], help="extra reader setting, key=<lua value>")
    p.add_argument("--timeout", type=int, default=90)
    p.add_argument("--portable", action="store_true", help="Kindle-like layout (data dir '.', Emulator device)")
    p.add_argument("--keep", action="store_true", help="keep the run's home directory")
    p.set_defaults(func=shoot)
    p = sub.add_parser("test")
    p.add_argument("specs", nargs="*")
    p.set_defaults(func=test)
    args = parser.parse_args()
    args.func(args)


if __name__ == "__main__":
    main()
