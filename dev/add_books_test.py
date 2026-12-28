#!/usr/bin/env python3
"""Add books from end to end: the real app (dev/add_books_host.lua, in the emulator) shows the screen, and this
computer sends an EPUB and a PDF to it over HTTP. They must be in the Library and open; leaving the screen
and sleep must stop the server. The port is published on this computer's loopback only."""
import http.client, shutil, socket, subprocess, sys, time, uuid
from pathlib import Path
from urllib.parse import quote

sys.path.insert(0, str(Path(__file__).resolve().parent))
sys.dont_write_bytecode = True
import run

ID = uuid.uuid4().hex[:8]
NAME = "kandle-addbooks-" + ID
WORK = run.DEV / "runs" / f"addbooks-{ID}"
OUT = run.DEV / "shots/add_books_test"
PORT = 8780    # the first of receive.lua's ports, free in a new container
failures = []


def check(what, ok, detail=""):
    print(("ok   " if ok else "FAIL ") + what + (f"  [{detail}]" if detail and not ok else ""))
    if not ok:
        failures.append(what)


def running():
    found = subprocess.run(["docker", "inspect", "-f", "{{.State.Running}}", NAME], capture_output=True, text=True)
    return found.stdout.strip() == "true"


def wait(predicate, seconds=120):
    end = time.time() + seconds
    while time.time() < end:
        value = predicate()
        if value:
            return value
        time.sleep(0.2)
    return None


def hear(name):
    """Waits for the app's side, and gives up as soon as it has."""
    assert wait(lambda: (OUT / name).exists() or not running()) and (OUT / name).exists(), f"the app never said {name}"
    return (OUT / name).read_text().split("\n")


def say(name):
    (OUT / name).write_text("")


def inside(command):
    return subprocess.run(["docker", "exec", NAME, "/bin/sh", "-c", command], capture_output=True, text=True).stdout


def listening():
    return inside(f"awk '$4==\"0A\" && $2 ~ /:{PORT:04X}$/' /proc/net/tcp /proc/net/tcp6").strip() != ""


def readers():
    """KOReader and whatever it has forked."""
    return len(inside("for p in /proc/[0-9]*; do case $(readlink $p/exe) in */luajit) echo $p;; esac; done").split())


def parts():
    return [p.name for p in (WORK / "home/books").glob(".kandle-upload-*")]


class Phone:
    def __init__(self, info, port):
        self.url, self.address, self.code = info[:3]
        self.port = port
        self.home = "/" + self.url.rsplit("/", 1)[1]
        self.headers = {"Host": self.address, "Origin": "http://" + self.address}

    def request(self, method, path, body=None):
        c = http.client.HTTPConnection("127.0.0.1", self.port, timeout=30)
        try:
            c.request(method, path, body, self.headers)
            r = c.getresponse()
            return r.status, r.read().decode(), r.getheader("Location")
        finally:
            c.close()

    def send(self, path):
        """As web/send.html does: ask first, then the bytes."""
        data = path.read_bytes()
        name = quote(path.name)
        asked = self.request("POST", f"{self.home}/check?name={name}&size={len(data)}")[:2]
        sent = self.request("POST", f"{self.home}/upload?name={name}", data)[:2]
        check(f"{path.name} is accepted", asked == (200, path.name) and sent == (200, path.name), (asked, sent))
        saved = WORK / "home/books" / path.name
        check(f"{path.name} arrives byte for byte", saved.exists() and saved.read_bytes() == data)

    def half(self):
        """An upload that stays under way."""
        s = socket.create_connection(("127.0.0.1", self.port), timeout=30)
        s.sendall(f"POST {self.home}/upload?name=half.epub HTTP/1.1\r\nHost: {self.address}\r\n"
                  f"Content-Length: 1000000\r\n\r\n".encode() + b"x" * 300000)
        check("a third file is under way", wait(parts, 20))
        return s


def serving(when):
    check(f"{when}: listening, in a child of the reader", listening() and wait(lambda: readers() >= 2, 20), readers())


def stopped(when, phone):
    check(f"{when}: nothing listens", wait(lambda: not listening(), 20))
    try:
        answer = phone.request("GET", phone.home)[0]
    except (OSError, http.client.HTTPException):
        answer = None
    check(f"{when}: no answer from outside", answer is None, answer)
    check(f"{when}: no server process left", wait(lambda: readers() == 1, 40), readers())
    check(f"{when}: no half file", wait(lambda: not parts(), 20), parts())
    check(f"{when}: no note of an open port", wait(lambda: not (WORK / "app/cache/kandleos-receive").exists(), 20))


def app(port):
    info = hear("info")
    phone = Phone(info, port)
    check("the screen found an address of its own", phone.address == inside("hostname -i").split()[0] + f":{PORT}",
          phone.address)
    status, _, location = phone.request("POST", "/code", f"code={phone.code}".encode())
    check("the typed code leads where the QR code does", (status, location) == (303, phone.home), (status, location))
    status, body, _ = phone.request("GET", phone.home)
    check("the upload page is served", status == 200 and 'class="send"' in body, status)
    serving("on the screen")
    for name in ("dune.epub", "fieldnotes.pdf"):
        phone.send(run.FIXTURES / name)
    half = phone.half()
    say("uploaded")
    hear("left")
    stopped("after leaving", phone)
    half.close()
    say("checked_left")

    phone = Phone(hear("info2"), port)    # both books have opened by now
    check("a second visit serves again", phone.request("GET", phone.home)[0] == 200)
    serving("second visit")
    half = phone.half()
    say("under_way")
    hear("asleep")
    stopped("asleep", phone)
    half.close()
    say("checked_asleep")


def main():
    run.fetch(None)
    for name in ("dune.epub", "fieldnotes.pdf"):
        if not (run.FIXTURES / name).exists():
            sys.exit("no fixtures, run: dev/run.py fixtures")
    shutil.rmtree(OUT, ignore_errors=True)
    OUT.mkdir(parents=True)
    home, config = run.make_home(WORK, "empty", "paper", True, {})
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        port = s.getsockname()[1]
    mounts = [(config, "/app", "rw"), (home, "/root", "rw"), (OUT, "/out", "rw"), (run.ROOT / "dev", "/dev-kandle", "ro"),
              (run.ROOT / "dev/add_books_host.lua", "/scenario.lua", "ro"),
              (run.PLUGIN, "/app/plugins/kandleos.koplugin", "ro"), (run.RUNTIME, "/ko", "ro")]
    env = {"HOME": "/root", "SDL_VIDEO_DRIVER": "offscreen", "EMULATE_READER_W": "1236", "EMULATE_READER_H": "1648",
           "EMULATE_READER_DPI": "300", "KANDLE_SCENARIO": "/scenario.lua"}
    command = ["docker", "run", "-d", "--pull=never", "--platform", "linux/arm64", "--name", NAME, "--user", "0",
               "-p", f"127.0.0.1:{port}:{PORT}", "--entrypoint", "timeout"]
    for source, target, mode in mounts:
        command += ["-v", f"{source}:{target}:{mode}"]
    for key, value in env.items():
        command += ["-e", f"{key}={value}"]
    command += [run.image(), "300", "/bin/sh", "-c", "cd /app && LC_ALL=en_US.UTF-8 ./reader.lua"]
    try:
        subprocess.run(command, check=True, capture_output=True)
        app(port)
        wait(lambda: not running())
    except Exception as error:
        check("the test ran to its end", False, repr(error))
    finally:
        logs = subprocess.run(["docker", "logs", NAME], capture_output=True, text=True, errors="replace")
        log = logs.stdout + logs.stderr
        (OUT / "koreader.log").write_text(log)
        subprocess.run(["docker", "rm", "-f", NAME], capture_output=True)
        shutil.rmtree(WORK, ignore_errors=True)
    status = (OUT / "result.txt").read_text().strip() if (OUT / "result.txt").exists() else "no result"
    check("the app's side passes", status == "ok", status)
    if failures:
        print("\n".join(log.splitlines()[-30:]))
    print(f"{len(failures)} failed")
    print("out:", OUT)
    sys.exit(1 if failures else 0)


if __name__ == "__main__":
    main()
