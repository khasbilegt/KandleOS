#!/usr/bin/env python3
"""Real HTTP requests against kandle/receive running in a container (dev/receive_host.lua), with a stub
iptables. The port is published on this computer's loopback only."""
import hashlib, hmac, http.client, json, os, re, shutil, socket, subprocess, sys, threading, time, uuid
from pathlib import Path
from urllib.parse import quote

sys.path.insert(0, str(Path(__file__).resolve().parent))
sys.dont_write_bytecode = True
import run

WORK = run.DEV / "runs" / f"receive-{uuid.uuid4().hex[:6]}"
NAME = "kandle-recv-" + uuid.uuid4().hex[:8]
BIG = 200 * 1024 * 1024
failures = []


def check(what, ok, detail=""):
    print(("ok   " if ok else "FAIL ") + what + (f"  [{detail}]" if detail and not ok else ""))
    if not ok:
        failures.append(what)


def wait(predicate, seconds=60):
    end = time.time() + seconds
    while time.time() < end:
        value = predicate()
        if value:
            return value
        time.sleep(0.1)
    return None


def inside(command):
    return subprocess.run(["docker", "exec", NAME, "/bin/sh", "-c", command], capture_output=True, text=True).stdout


def command(text, answer):
    (WORK / answer).unlink(missing_ok=True)
    (WORK / "command.tmp").write_text(text + "\n")
    (WORK / "command.tmp").rename(WORK / "command")
    assert wait(lambda: (WORK / answer).exists()), f"no answer to {text}"
    return (WORK / answer).read_text().split("\n")


class Server:
    def __init__(self, port, start="start"):
        self.url, self.address, self.code = command(start, "info")[:3]
        self.port = port
        self.home = "/" + self.url.rsplit("/", 1)[1]

    def request(self, method, path, body=None, headers=None, host=True):
        c = http.client.HTTPConnection("127.0.0.1", self.port, timeout=120)
        h = {"Host": self.address} if host else {}
        h.update(headers or {})
        c.putrequest(method, path, skip_host=True, skip_accept_encoding=True)
        if body is not None and "Content-Length" not in h:
            h["Content-Length"] = str(len(body))
        for key, value in h.items():
            c.putheader(key, value)
        c.endheaders(body)
        r = c.getresponse()
        data = r.read().decode()
        c.close()
        return r.status, data, r

    def send(self, name, data, **kw):
        return self.request("POST", f"{self.home}/upload?name={quote(name, safe='')}", data, **kw)

    def partial(self, name, total, sent):
        """An upload that stops after `sent` bytes; the socket stays open."""
        s = socket.create_connection(("127.0.0.1", self.port), timeout=30)
        s.sendall(f"POST {self.home}/upload?name={quote(name)} HTTP/1.1\r\nHost: {self.address}\r\n"
                  f"Content-Length: {total}\r\n\r\n".encode() + b"x" * sent)
        return s


CLIENT = r'''require("setupkoenv")
local socket = require("socket")
local s = socket.tcp()
assert(s:bind(arg[1], 0))
s:settimeout(5)
assert(s:connect("127.0.0.1", tonumber(arg[2])))
local f = assert(io.open("/work/request", "rb"))
s:send(f:read("*a"))
local all, _, part = s:receive("*a")
io.write(all or part or "")
'''


def from_inside(server, address, method, path, body=""):
    """A request from another address than this computer's: (status, the answer), status 0 for none."""
    (WORK / "client.lua").write_text(CLIENT)
    (WORK / "request").write_bytes(f"{method} {path} HTTP/1.1\r\nHost: {server.address}\r\n"
                                   f"Content-Length: {len(body)}\r\n\r\n{body}".encode())
    answer = inside(f"cd /ko/lib/koreader && ./luajit /work/client.lua {address} {server.port}")
    answer = answer[answer.find("HTTP/"):] if "HTTP/" in answer else ""    # after setupkoenv's chatter
    return int(answer.split()[1]) if answer else 0, answer


def processes():
    """[pid, parent, VmRSS, VmHWM] of every luajit in the container: the host script and its server."""
    out = inside("for p in /proc/[0-9]*; do [ \"$(cat $p/comm 2>/dev/null)\" = luajit ] && echo ${p#/proc/} "
                 "$(awk '/^(PPid|VmRSS|VmHWM):/{print $1, $2}' $p/status); done")
    rows = []
    for line in out.split("\n"):
        f = dict(zip(line.split()[1::2], line.split()[2::2]))
        if "VmRSS:" in f:    # not a zombie
            rows.append([int(line.split()[0]), int(f["PPid:"]), int(f["VmRSS:"]), int(f["VmHWM:"])])
    return rows


def server_process():
    rows = processes()
    return next(r for r in rows if r[1] in {x[0] for x in rows})


def state():
    lines = (WORK / "state").read_text().split("\n")
    return lines[0], {f[0]: f[1:] for f in (line.split("\t") for line in lines[1:] if line)}


def item(name, status):
    return wait(lambda: state()[1].get(name, [None])[0] == status and state()[1][name], 30)


def books():
    return sorted(p.name for p in (WORK / "books").iterdir())


def iptables():
    # Read where it is written: the shared folder can be behind for a file that was just replaced.
    return inside("cat /work/iptables.log").split("\n")[:-1]


def served(server):
    try:
        return server.request("GET", server.home)[0] == 200
    except (OSError, http.client.HTTPException):
        return False


# The key from the phone (accept = "key") -------------------------------------------------------------------

# receive_host.lua with every start turned into a key's, and a stand-in for kandle/ai/store: the real one
# keeps the key where only a Kindle has it.
KEY_HOST = r'''package.preload["kandle/ai/store"] = function()
    return {
        looksRight = function(key) return #key >= 8 and #key <= 512 and not key:find("[^ -~]") end,
        saveKey = function(key)
            if io.open("/work/broken", "r") then return false, "made to fail" end
            local f = assert(io.open("/work/key", "wb"))
            f:write(key)
            f:close()
            return true
        end,
    }
end
package.preload["kandle/receive"] = function()
    local receive = dofile("/plugin/kandle/receive.lua")
    local start, state = receive.start, receive.state
    receive.start = function(o)
        o.accept, o.dir = "key", nil
        return start(o)
    end
    receive.state = function() -- the host writes only the items down
        local now = state()
        if now.saved then now.items[#now.items + 1] = { name = "saved", status = "yes", percent = 0 } end
        return now
    end
    return receive
end
dofile("/dev-kandle/receive_host.lua")
'''

# Stand-ins for the phone's browser, for the page's own script. In: a list of { key, hash, random, typed }.
BROWSER = r'''var out = CASES.map(function (c) {
  var sent = { url: null, body: null }, nodes = {};
  function node(id) { return nodes[id] || (nodes[id] = { value: "", textContent: "" }); }
  var document = { body: { className: c.typed ? "send typed" : "send" }, getElementById: node };
  var location = { pathname: "/0123abc", hash: c.hash };
  var crypto = { getRandomValues: function (a) { for (var i = 0; i < a.length; i++) a[i] = c.random[i]; return a; } };
  function XMLHttpRequest() {
    this.open = function (method, url) { sent.url = method + " " + url; };
    this.setRequestHeader = function () {};
    this.send = function (body) { sent.body = body; };
  }
  (function (document, location, crypto, XMLHttpRequest) { PAGE })(document, location, crypto, XMLHttpRequest);
  node("key").value = c.key;
  node("form").onsubmit({ preventDefault: function () {} });
  sent.status = node("status").textContent;
  return sent;
});
var said = JSON.stringify(out);
if (typeof process === "undefined") said; else console.log(said);
'''

ENGINES = [e for e in (["node"], ["osascript", "-l", "JavaScript"]) if shutil.which(e[0])]


def browser(cases, engine=None):
    page = (run.PLUGIN / "web/key.html").read_text()
    script = re.search(r"<script>(.*)</script>", page, re.S).group(1)
    source = "var CASES = " + json.dumps(cases) + ";\n" + BROWSER.replace("PAGE", script)
    (WORK / "browser.js").write_text(source)
    said = subprocess.run((engine or ENGINES[0]) + [str(WORK / "browser.js")], capture_output=True, text=True, timeout=60)
    assert said.returncode == 0, said.stderr
    (WORK / "browser.js").unlink()    # it holds the secret and the key
    return json.loads(said.stdout)


def sealed(secret, nonce, key):
    """web/key.html's construction, written a second time."""
    mac = lambda k, m: hmac.new(k, m, hashlib.sha256).digest()
    enc, auth = mac(secret, b"kandle-key enc v1"), mac(secret, b"kandle-key mac v1")
    stream = b"".join(mac(enc, nonce + i.to_bytes(4, "big")) for i in range(len(key) // 32 + 1))
    data = nonce + bytes(a ^ b for a, b in zip(key.encode(), stream))
    return (data + mac(auth, data)).hex()


UNSEAL = r'''require("setupkoenv")
package.path = "/plugin/?.lua;" .. package.path
local server = require("kandle/receive_server")
local sha = require("ffi/sha2")
for line in io.lines("/work/vectors") do
    local secret, hex = line:match("^(%x+) (%S*)$")
    local key = server.unseal(sha.hex2bin(secret), hex)
    io.write("= ", key and sha.bin2hex(key) or "nil", "\n")
end
'''


def unsealed(pairs):
    (WORK / "unseal.lua").write_text(UNSEAL)
    (WORK / "vectors").write_text("".join(f"{secret.hex()} {hex_}\n" for secret, hex_ in pairs))
    said = inside("cd /ko/lib/koreader && ./luajit /work/unseal.lua")
    (WORK / "vectors").unlink()
    return [None if x == "nil" else bytes.fromhex(x).decode() for x in re.findall(r"^= (\S+)$", said, re.M)]


def flip(hex_, at):
    return hex_[:at] + "0123456789abcdef"[int(hex_[at], 16) ^ 1] + hex_[at + 1:]


def vectors():
    secret, nonce = bytes(range(32)), bytes(range(100, 116))
    # Lengths at the edges of SHA-256's padding (the tag covers 16 more) and across the keystream's blocks.
    keys = [("vector-" * 80)[:n] for n in (1, 31, 32, 33, 39, 40, 47, 48, 49, 64, 65, 200, 512)]
    expected = [sealed(secret, nonce, k) for k in keys]
    cases = [{"key": k, "hash": "#" + secret.hex(), "random": list(nonce)} for k in keys]
    check("a JavaScript to run the page with", ENGINES)
    for engine in ENGINES:
        got = browser(cases, engine)
        check(f"{engine[0]}: the page seals as the vectors say",
              [g["body"] for g in got] == ["sealed=" + e for e in expected],
              [len(k) for k, g, e in zip(keys, got, expected) if g["body"] != "sealed=" + e])
    check("Lua opens every vector", unsealed([(secret, e) for e in expected]) == keys)
    one = expected[3]
    bad = [flip(one, 0), flip(one, 32), flip(one, len(one) - 1), flip(one, len(one) - 65), one[:-2], one + "00",
           one[:-1], one[:96], sealed(secret, nonce, "x" * 513)]
    got = unsealed([(secret, b) for b in bad] + [(bytes(32), one)])
    check("a changed byte, length or secret opens nothing", got == [None] * (len(bad) + 1), got)


def key_mode(port):
    vectors()
    (WORK / "command").write_text("abandon\n")
    assert wait(lambda: not processes(), 10)
    (WORK / "host.lua").write_text(KEY_HOST)
    subprocess.run(["docker", "exec", "-d", NAME, "/bin/sh", "-c",
                    "cd /ko/lib/koreader && exec ./luajit /work/host.lua > /work/host.log 2>&1"], check=True)
    key = "sk-fake-test-" + "Qz7" * 25
    saved = lambda: (WORK / "key").read_text() if (WORK / "key").exists() else None
    secrets = []

    def start():
        server = Server(port)
        url, secret = server.url.split("#")
        server.home = "/" + url.rsplit("/", 1)[1]
        secrets.append(secret)
        return server, secret

    def post(server, body, **kw):
        return server.request("POST", server.home + "/key", body.encode(), **kw)[:2]

    def phone(server, hash_, typed=False):
        """What the page sends from the address the phone has: (request line, body)."""
        case = {"key": f"  {key}\n", "hash": hash_, "random": list(os.urandom(16)), "typed": typed}
        got = browser([case])[0]
        return got["url"], got["body"]

    def typed(server):
        """The address by hand: the code, and where it leads."""
        r = server.request("POST", "/code", f"code={server.code}".encode())[2]
        return r.headers["Location"]

    def post_typed(server, body, **kw):
        return server.request("POST", typed(server) + "/key", body.encode(), **kw)[:2]

    server, secret = start()
    check("the url ends in a secret of 32 bytes", re.fullmatch("[0-9a-f]{64}", secret) and len(server.home) == 33)
    status, body, _ = server.request("GET", server.home)
    check("the key page", status == 200 and 'class="send"' in body and 'id="key"' in body and secret not in body)
    check("the field has no name, so no script sends nothing", not re.search(r'<input[^>]*id="key"[^>]*name=', body)
          and 'autocomplete="off"' in body and "localStorage" not in body and "http://" not in body)
    check("key: / asks for the code", 'class="code"' in server.request("GET", "/")[1])
    check("key: no upload, no check", server.send("a.epub", b"data")[0] == 404
          and server.request("POST", server.home + "/check?name=a.epub&size=5")[0] == 404
          and server.request("GET", server.home + "/key")[0] == 404)
    line, body = phone(server, "#" + secret)
    check("the page: sealed, to a path with neither key nor secret",
          line == "POST /0123abc/key" and body.startswith("sealed=") and key not in body and secret not in body, line)
    check("the page: a damaged secret sends nothing", phone(server, "#" + secret[:-1]) == (None, None))
    check("the page: a lost secret sends nothing", phone(server, "") == (None, None))
    check("the page: a typed address sends the key as typed", phone(server, "", True) == (line, "key=" + key))
    check("only the typed address's page says so", 'class="send typed"' in server.request("GET", typed(server))[1]
          and "send typed" not in server.request("GET", server.home)[1])
    hex_ = body[len("sealed="):]
    for what, at in (("nonce", 0), ("ciphertext", 40), ("tag", len(hex_) - 1)):
        status, said = post(server, "sealed=" + flip(hex_, at))
        check(f"a changed {what} is refused", status == 403 and "did not arrive whole" in said, (status, said))
    check("the typed address is another one", typed(server) != server.home and len(typed(server)) == 33)
    for what, text in (("a key as typed", "key=" + key), ("neither form", "sealed=zz"), ("nothing", "")):
        status, said = post(server, text)
        check(f"under the code's address, {what} is refused", status == 403 and "did not arrive whole" in said
              and saved() is None, (status, said))
    status, said = post_typed(server, body)
    check("under the typed address, a sealed key is refused", status == 422 and saved() is None, (status, said))
    status, said = post(server, "sealed=" + sealed(bytes.fromhex(secret), bytes(16), "a b"))
    check("refused: sealed but wrong", status == 422 and "look like a key" in said, (status, said))
    for what, text in (("too short", "key=abc"), ("no key", "key="), ("not printable", "key=abcdefgh\x01ijk")):
        status, said = post_typed(server, text)
        check(f"refused: {what}", status == 422 and "look like a key" in said, (status, said))
    check("oversize", post(server, "key=" + "x" * 1200)[0] == 413)
    check("oversize, only claimed", server.request("POST", server.home + "/key", b"key=",
                                                    {"Content-Length": "1000000000"})[0] == 413)
    check("key: chunked refused", server.request("POST", server.home + "/key", None,
                                                 {"Transfer-Encoding": "chunked", "Content-Length": "5"})[0] == 411)
    check("key: foreign Origin", post(server, body, headers={"Origin": "http://evil.example"})[0] == 403)
    check("key: nothing saved so far", saved() is None)
    (WORK / "broken").write_text("")
    status, said = post(server, body)
    check("a key that cannot be saved is said so", status == 500 and "could not save" in said, (status, said))
    (WORK / "broken").unlink()
    check("sealed: saved", post(server, body) == (200, "Saved") and saved() == key, saved() and len(saved()))
    check("state says saved", item("saved", "yes"))
    (WORK / "key").unlink()
    check("replayed: refused", post(server, body)[0] == 409 and saved() is None)
    check("and no second key", post(server, "key=" + key)[0] == 409 and saved() is None)
    command("stop", "stopped")

    server, secret2 = start()
    check("a new start, a new secret", secret2 != secrets[0])
    check("an earlier session's message is refused", post(server, body)[0] == 403 and saved() is None)
    check("as typed: saved", post_typed(server, f"key= {key} ") == (200, "Saved") and saved() == key)
    (WORK / "key").unlink()
    command("stop", "stopped")

    server, _secret = start()
    wrong = "0000" if server.code != "0000" else "1111"
    answers = [server.request("POST", "/code", f"code={wrong}".encode())[0] for _ in range(5)]
    status, said, r = server.request("POST", "/code", f"code={server.code}".encode())
    check("key: five wrong codes lock the address out", answers == [403] * 5 and status == 403
          and "Claude key" in said and "Location" not in r.headers, said[-400:])
    command("stop", "stopped")

    # Neither the key nor a secret is anywhere but in the store's file: not in what was printed, not in a file.
    found = []
    docker_log = subprocess.run(["docker", "logs", NAME], capture_output=True)
    texts = {"docker logs": docker_log.stdout + docker_log.stderr}
    texts.update({str(f.relative_to(WORK)): f.read_bytes() for f in WORK.rglob("*")
                  if f.is_file() and f.stat().st_size < 1 << 20 and f.name not in ("info", "request")})
    for where, text in texts.items():
        for what in [key.encode()] + [x.encode() for x in secrets] + [bytes.fromhex(x) for x in secrets]:
            if what in text:
                found.append(where)
    check("the key and the secrets are in no log or file", "host.log" in texts and not found, sorted(set(found)))


def main():
    run.fetch(None)
    (WORK / "books").mkdir(parents=True)
    (WORK / "data").mkdir()
    (WORK / "bin").mkdir()
    (WORK / "bin/iptables").write_text('#!/bin/sh\necho "$*" >> /work/iptables.log\n')
    (WORK / "bin/iptables").chmod(0o755)
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        port = s.getsockname()[1]
    subprocess.run(["docker", "run", "-d", "--pull=never", "--platform", "linux/arm64", "--name", NAME, "--user", "0",
                    "-p", f"127.0.0.1:{port}:{port}", "-v", f"{run.RUNTIME}:/ko:ro", "-v", f"{run.PLUGIN}:/plugin:ro",
                    "-v", f"{run.ROOT / 'dev'}:/dev-kandle:ro", "-v", f"{WORK}:/work", "-e", f"PORT={port}",
                    "-e", "PATH=/work/bin:/usr/bin:/bin", "--entrypoint", "/bin/sh", run.image(), "-c",
                    # The shell outlives the host script, so that an abandoned server can be watched.
                    "cd /ko/lib/koreader && ./luajit /dev-kandle/receive_host.lua; sleep 600"],
                   check=True, capture_output=True)
    try:
        scenario(port)
    except Exception:
        failures.append("the test stopped")
        raise
    finally:
        log = subprocess.run(["docker", "logs", NAME], capture_output=True, text=True)
        subprocess.run(["docker", "rm", "-f", NAME], capture_output=True)
        if failures:
            print(log.stdout[-3000:] + log.stderr[-3000:])
        shutil.rmtree(WORK, ignore_errors=True)
    print(f"{len(failures)} failed")
    sys.exit(1 if failures else 0)


def scenario(port):
    server = Server(port)
    token = server.home[1:]
    check("start returns url, address and code", server.url == f"http://127.0.0.1:{port}/{token}"
          and len(token) == 32 and len(server.code) == 4 and server.code.isdigit())
    added = iptables()
    check("firewall opened", len(added) == 2 and all(line.startswith("-A ") for line in added), added)

    idle_rss = server_process()[2]

    # Who is served
    status, body, _ = server.request("GET", "/")
    check("/ asks for the code and tells nothing", status == 200 and 'class="code"' in body and token not in body)
    check("wrong token", server.request("GET", "/" + "0" * 32)[:2] == (403, ""))
    check("token prefix", server.request("GET", server.home[:-1])[0] == 403)
    check("upload without token", server.request("POST", "/upload?name=a.epub", b"data")[0] == 403)
    check("not connected yet", state()[0].startswith("connected=false"))
    status, body, r = server.request("GET", server.home)
    check("page with token", status == 200 and 'class="send"' in body and "not encrypted" in body)
    check("page headers", r.headers["Referrer-Policy"] == "same-origin" and "default-src 'none'" in r.headers["Content-Security-Policy"])
    check("connected", wait(lambda: state()[0].startswith("connected=true"), 10))
    check("wrong Host", server.request("GET", server.home, headers={"Host": "evil.example"}, host=False)[0] == 403)
    check("no Host", server.request("GET", server.home, host=False)[0] == 403)
    check("foreign Origin", server.send("a.epub", b"data", headers={"Origin": "http://evil.example"})[0] == 403)
    check("Origin null", server.send("a.epub", b"data", headers={"Origin": "null"})[0] == 403)
    check("nothing listed or downloaded", server.request("GET", server.home + "/a.epub")[0] == 404
          and server.request("GET", server.home + "/../data/cache/kandleos-receive")[0] == 404)
    check("nothing saved so far", books() == [], books())

    wrong = "0000" if server.code != "0000" else "1111"
    status, body, _ = server.request("POST", "/code", f"code={wrong}".encode())
    check("wrong code", status == 403 and "not the code" in body and token not in body)
    status, _, r = server.request("POST", "/code", f"code={server.code}".encode(), {"Origin": "http://" + server.address})
    check("right code leads to the page", status == 303 and r.headers["Location"] == server.home)

    # Uploads
    origin = {"Origin": "http://" + server.address}
    check("one file", server.send("first.epub", b"first", headers=origin)[:2] == (200, "first.epub"))
    check("its bytes", (WORK / "books/first.epub").read_bytes() == b"first")
    check("state says done", item("first.epub", "done"))
    check("one after another", server.send("second.pdf", b"second")[0] == 200)
    payload = {f"par{i}.epub": os.urandom(3 * 1024 * 1024) for i in range(5)}
    results = {}
    threads = [threading.Thread(target=lambda n=n: results.update({n: server.send(n, payload[n])[0]})) for n in payload]
    [t.start() for t in threads]
    [t.join() for t in threads]
    check("several at once", all(results.get(n) == 200 and (WORK / "books" / n).read_bytes() == payload[n] for n in payload), results)
    a, b = server.partial("slow-a.epub", 10, 4), server.partial("slow-b.epub", 10, 4)
    check("interleaved uploads both under way", item("slow-a.epub", "receiving") and item("slow-b.epub", "receiving"))
    b.sendall(b"y" * 6)
    check("the later one finishes first", b"200 OK" in b.recv(4096) and (WORK / "books/slow-b.epub").stat().st_size == 10)
    a.sendall(b"y" * 6)
    check("then the other", b"200 OK" in a.recv(4096))
    a.close(), b.close()

    check("../ is dropped", server.send("../x.epub", b"x")[:2] == (200, "x.epub") and (WORK / "books/x.epub").exists()
          and not (WORK / "x.epub").exists())
    cyrillic = "Анна Каренина.epub"
    check("Cyrillic name", server.send(cyrillic, "анна".encode())[0] == 200 and cyrillic in books())
    status, body, _ = server.send("first.epub", b"other")
    check("duplicate gets a number", (status, body) == (200, "first (2).epub")
          and (WORK / "books/first.epub").read_bytes() == b"first" and (WORK / "books/first (2).epub").read_bytes() == b"other")
    before = books()
    status, body, _ = server.send("evil.sh", b"x" * 100000)
    check("forbidden type", status == 415 and "Not a book" in body, (status, body))
    check("forbidden type in the state", item("evil.sh", "failed"))
    status, body, _ = server.request("POST", server.home + "/check?name=evil.sh&size=5")
    check("asked first: type", status == 415)
    check("asked first: fine", server.request("POST", server.home + "/check?name=ok.epub&size=5")[:2] == (200, "ok.epub"))
    status, body, _ = server.request("POST", server.home + "/check?name=huge.epub&size=5000000000")
    check("asked first: too large", status == 413, (status, body))
    check("empty file", server.send("empty.epub", b"")[0] == 422)
    check("no length", server.request("POST", server.home + "/upload?name=n.epub")[0] == 411)
    check("chunked refused", server.request("POST", server.home + "/upload?name=n.epub", None,
                                            {"Transfer-Encoding": "chunked", "Content-Length": "5"})[0] == 411)
    check("refusals left nothing", books() == before, books())

    # A stranger sending a byte now and then must not keep every connection
    hogs = []
    for _ in range(24):
        s = socket.create_connection(("127.0.0.1", port), timeout=30)
        try:
            s.sendall(b"POST /x HTTP/1.1\r\nHost: nope\r\nContent-Length: 1000000000\r\n\r\n")
        except OSError:
            pass    # more than one address may hold: closed at once
        hogs.append(s)
    done = threading.Event()

    def drip():
        while not done.wait(2):
            for s in hogs:
                try:
                    s.send(b"x")
                except OSError:
                    pass

    dripper = threading.Thread(target=drip)
    dripper.start()
    time.sleep(14)    # past the one deadline a refused request gets
    asked = time.time()
    try:
        c = http.client.HTTPConnection("127.0.0.1", port, timeout=8)
        c.request("GET", server.home, headers={"Host": server.address})
        answer = c.getresponse().status
        c.close()
    except (OSError, http.client.HTTPException) as error:
        answer = repr(error)
    check("refused requests give their connections back", answer == 200, (answer, time.time() - asked))
    done.set()
    dripper.join()
    [s.close() for s in hogs]

    # One address cannot take every connection: with 24 idle ones from here, another still gets in
    idle = [socket.create_connection(("127.0.0.1", port), timeout=30) for _ in range(24)]
    time.sleep(1)
    status = from_inside(server, "127.0.0.2", "GET", server.home)[0]
    check("one address cannot take every connection", status == 200, status)
    [s.close() for s in idle]
    # The server accepts before it reads the closes: until it has, this address is still at its limit.
    check("closed connections are given back", wait(lambda: served(server), 10))

    # Dropped connection
    s = server.partial("dropped.epub", 1000000, 300000)
    check("part file while receiving", wait(lambda: any(n.startswith(".kandle-upload-") and n.endswith(".part") for n in books()), 10))
    s.close()
    dropped = item("dropped.epub", "failed")
    check("dropped: failed with a reason", dropped and "lost" in dropped[2], dropped)
    check("dropped: nothing left", books() == before, books())

    # 200 MB, streamed from here and written there
    before_rss = server_process()[2]
    digest = hashlib.sha256()
    chunk = os.urandom(1024 * 1024)
    seen = []

    def pieces():
        for i in range(BIG // len(chunk)):
            digest.update(chunk)
            if i % 20 == 10:
                time.sleep(0.6)
                seen.append(int(state()[1].get("big.pdf", [None, 0])[1]))
            yield chunk

    started = time.time()
    status = server.request("POST", server.home + "/upload?name=big.pdf", pieces(), {"Content-Length": str(BIG)})[0]
    elapsed = time.time() - started
    peak = server_process()[3]
    written = hashlib.sha256()
    with (WORK / "books/big.pdf").open("rb") as f:
        while block := f.read(1 << 20):
            written.update(block)
    check("200 MB arrives whole", status == 200 and written.digest() == digest.digest())
    print(f"     200 MB in {elapsed:.1f} s; server process {idle_rss} kB idle at start, {before_rss} kB before, peak {peak} kB")
    check("200 MB: memory grows under 20 MB", peak - idle_rss < 20 * 1024, (idle_rss, peak))
    check("200 MB: progress moved", len(set(seen)) > 3, seen)

    # stop() during an upload
    before = books()
    s = server.partial("stopped.epub", 1000000, 300000)
    assert item("stopped.epub", "receiving")
    changes, longest = command("stop", "stopped")[0].split()
    check("on_change was called", int(changes) > 5, changes)
    check("the caller was never held up", float(longest) < 0.5, longest)
    check("stop: the upload is failed", state()[1]["stopped.epub"][0] == "failed")
    check("stop: nothing left", books() == before, books())
    log = iptables()
    check("stop: exactly the added rules removed", log[2:] == [line.replace("-A ", "-D ", 1) for line in log[:2]], log)
    try:
        server.request("GET", server.home)
        check("stop: port closed", False)
    except OSError:
        check("stop: port closed", True)
    check("stop: no child left, not even a zombie", len(processes()) == 1
          and "Z" not in inside("cat /proc/[0-9]*/status | awk '/^State:/{print $2}'"), processes())
    s.close()

    # Wrong codes run out
    server = Server(port)
    check("a new start, a new token", server.home[1:] != token)
    wrong = "0000" if server.code != "0000" else "1111"
    answers = [server.request("POST", "/code", f"code={wrong}".encode())[0] for _ in range(5)]
    status, body, r = server.request("POST", "/code", f"code={server.code}".encode())
    check("after five wrong codes even the right one is refused", answers == [403] * 5 and status == 403
          and "Too many" in body and "Location" not in r.headers)
    for _ in range(20):    # tries that are not looked at use up nobody else's
        server.request("POST", "/code", f"code={wrong}".encode())
    check("one address cannot lock out the others", "locked=false" in state()[0]
          and from_inside(server, "127.0.0.2", "POST", "/code", f"code={server.code}")[0] == 303, state()[0])
    for last in (3, 4, 5):
        for _ in range(5):
            from_inside(server, f"127.0.0.{last}", "POST", "/code", f"code={wrong}")
    check("state says locked after twenty from all", wait(lambda: "locked=true" in state()[0], 10))
    status, body = from_inside(server, "127.0.0.6", "POST", "/code", f"code={server.code}")
    check("and then no address is let in by the code", status == 403 and "Too many" in body, (status, body))
    check("the link still works", server.request("GET", server.home)[0] == 200)
    command("stop", "stopped")

    # Not enough room
    server = Server(port, "start 1000000000000000")
    status, body, _ = server.send("full.epub", b"x" * 1000)
    check("refused when storage would be too full", status == 507 and "space" in body, (status, body))
    check("asked first: no room", server.request("POST", server.home + "/check?name=a.epub&size=5")[0] == 507)

    # start() again without stop(), then KOReader dies with an upload under way
    inside("rm /work/iptables.log")
    server = Server(port)
    log = iptables()
    check("start while running closes the old one first", [x[:2] for x in log] == ["-D", "-D", "-A", "-A"], log)
    s = server.partial("orphan.epub", 1000000, 300000)
    assert item("orphan.epub", "receiving")
    inside("rm /work/iptables.log")
    (WORK / "command").write_text("abandon\n")
    check("parent gone: child ends", wait(lambda: not processes(), 10), processes())
    check("parent gone: rules removed", wait(lambda: [x[:2] for x in iptables()] == ["-D", "-D"], 10), iptables())
    check("parent gone: nothing left", not any(n.endswith(".part") or n == "orphan.epub" for n in books()), books())
    s.close()
    subprocess.run(["docker", "exec", "-d", NAME, "/bin/sh", "-c",
                    "cd /ko/lib/koreader && exec ./luajit /dev-kandle/receive_host.lua"], check=True)
    leftover(port)
    key_mode(port)


def update_mode(port):
    """accept = "update": one .kandle file, no books, and the end is told when the server dies."""
    (WORK / "update").mkdir()
    updates = lambda: sorted(p.name for p in (WORK / "update").iterdir())
    server = Server(port, "update")
    before = books()
    check("a book is no update", server.send("a.epub", b"data")[0] == 415)
    check("asked first: update", server.request("POST", server.home + "/check?name=k-1.0-5.kandle&size=5")[:2]
          == (200, "update.kandle"))
    check("asked first: book", server.request("POST", server.home + "/check?name=a.epub&size=5")[0] == 415)
    check("asked first: over 400 MB", server.request(
        "POST", server.home + f"/check?name=a.kandle&size={400 * 1024 * 1024 + 1}")[0] == 413)
    status, body, _ = server.request("GET", server.home)
    check("no book page", status == 200 and "<" not in body and "computer" in body, body)
    status, body, r = server.request("POST", "/code", f"code={server.code}".encode())
    check("the code still leads to the token", status == 303 and r.headers["Location"] == server.home)
    s = server.partial("first.kandle", 10, 4)
    assert item("update.kandle", "receiving")
    check("not two at once", server.send("second.kandle", b"other")[0] == 409)
    s.sendall(b"y" * 6)
    check("the update arrives", b"200 OK" in s.recv(4096) and item("update.kandle", "done")
          and (WORK / "update/update.kandle").read_bytes() == b"x" * 4 + b"y" * 6)
    s.close()
    check("and no second one", server.send("third.kandle", b"other")[0] == 409
          and server.request("POST", server.home + "/check?name=b.kandle&size=5")[0] == 409)
    check("nothing else saved", updates() == ["update.kandle"] and books() == before, updates())
    command("stop", "stopped")
    (WORK / "update/update.kandle").unlink()

    # dev/release.py's push, as the computer runs it
    import release
    server = Server(port, "update")
    package = WORK / "kandleos-0.2.0-200.kandle"
    package.write_bytes(release.MAGIC + b"\n" + os.urandom(300000))

    def pushed(code, file):
        try:
            release.push(f"127.0.0.1:{port}", code, file)
            return "sent"
        except release.Refused as error:
            return str(error)

    # The server answers only to its own address, which in the container has the same port.
    wrong = "0000" if server.code != "0000" else "1111"
    check("push: wrong code", "not the code" in pushed(wrong, package))
    odd = WORK / "odd.epub"
    odd.write_bytes(package.read_bytes())
    check("push: a file that is no update", "not a KandleOS update" in pushed(server.code, odd) and updates() == [])
    server2 = Server(port, "update")
    check("push: the package arrives", pushed(server2.code, package) == "sent"
          and (WORK / "update/update.kandle").read_bytes() == package.read_bytes())
    check("not ended", "ended=false" in state()[0])
    command("stop", "stopped")
    check("stop is not an end of its own", "ended=false" in state()[0])
    (WORK / "update/update.kandle").unlink()

    server = Server(port, "update 8")
    check("a lower limit for the test", server.send("big.kandle", b"123456789")[0] == 413 and updates() == [])
    for row in processes():
        if row[1] in {x[0] for x in processes()}:
            inside(f"kill -9 {row[0]}")
    check("the server died: ended", wait(lambda: "ended=true" in state()[0], 15), state()[0])

    server = Server(port)
    check("books refuse an update", server.send("a.kandle", b"data")[0] == 415)
    check("a new start is not ended", "ended=false" in state()[0])
    command("stop", "stopped")


def leftover(port):
    """Both processes gone at once (power loss): the next start cleans up after them."""
    (WORK / "data/cache").mkdir(exist_ok=True)
    (WORK / "data/cache/kandleos-receive").write_text("8799\n/work/books\n")
    (WORK / "books/.kandle-upload-00000000-1.part").write_bytes(b"half")
    inside("rm /work/iptables.log")
    Server(port)
    log = iptables()
    check("leftover rules removed before the new ones", [x[:2] for x in log] == ["-D", "-D", "-A", "-A"]
          and "--dport 8799" in log[0] and "--sport 8799" in log[1], log)
    check("leftover part file removed", not any(n.endswith(".part") for n in books()), books())
    command("stop", "stopped")

    update_mode(port)

    # accept = "photo": its own page, and no books (pictures themselves are dev/scenarios/receive.lua's).
    server = Server(port, "photo")
    status, body, _ = server.request("GET", server.home)
    check("the photo page", status == 200 and "photo" in body.lower(), status)
    before = books()
    status, body, _ = server.send("a.epub", b"data")
    check("a photo takes no book", status != 200 and "not a JPEG or PNG" in body and books() == before, (status, body))
    status, body, _ = server.request("POST", server.home + "/words", body=b"secret words 555-0100")
    check("words are taken", status == 200 and "555-0100" in body, (status, body))
    status, body, _ = server.request("GET", "/")
    check("the words are not on the code page", status == 200 and "555-0100" not in body, status)
    status, body, _ = server.request("POST", "/code", body=b"code=abc")
    check("nor on the wrong-code page", status == 403 and "555-0100" not in body, status)
    status, body, _ = server.request("GET", server.home)
    check("and are on the page behind the code", "555-0100" in body, status)
    command("stop", "stopped")

    server = Server(port, "lan")
    own = inside("hostname -i").split()[0]
    check("finds its own address", server.address == f"{own}:{port}", (server.address, own))
    check("and answers to it", server.request("GET", server.home)[0] == 200)
    command("stop", "stopped")


if __name__ == "__main__":
    main()
