#!/usr/bin/env python3
"""Asks of kandle/ai running in a container (dev/ai_host.lua) against a TLS stand-in for the service on this
computer's loopback, with a throwaway certificate authority. Nothing is sent anywhere else: in the
container the service's real name leads nowhere."""
import json, queue, re, shutil, socket, ssl, subprocess, sys, threading, time, uuid, warnings
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
sys.dont_write_bytecode = True
import run
import release

WORK = run.DEV / "runs" / f"ai-{uuid.uuid4().hex[:6]}"
NAME = "kandle-ai-" + uuid.uuid4().hex[:8]
KEY = "sk-test-" + uuid.uuid4().hex + uuid.uuid4().hex
PASSAGE = "hiddenSietch" + uuid.uuid4().hex[:8]
SECRET_ANSWER = "answerword" + uuid.uuid4().hex[:8]
CLAUDE = (run.PLUGIN / "kandle/ai/claude.lua").read_text()
MODEL = re.search(r'MODEL = "([^"]+)"', CLAUDE).group(1)
failures = []


def check(what, ok, detail=""):
    print(("ok   " if ok else "FAIL ") + what + (f"  [{detail}]" if detail != "" and not ok else ""), flush=True)
    if not ok:
        failures.append(what)


# ---------------------------------------------------------------- certificates

def certificates():
    folder = WORK / "pki"
    folder.mkdir()
    ssl_ = release.openssl
    ext = lambda text: (folder / "ext").write_text(text) and folder / "ext"
    new = lambda name, cn: ssl_("req", "-newkey", "rsa:2048", "-nodes", "-keyout", folder / f"{name}.key",
                                "-out", folder / f"{name}.csr", "-subj", f"/CN={cn}")
    ssl_("req", "-x509", "-newkey", "rsa:2048", "-nodes", "-keyout", folder / "ca.key", "-out", folder / "ca.pem",
         "-days", "2", "-subj", "/CN=Throwaway CA", "-addext", "basicConstraints=critical,CA:TRUE",
         "-addext", "keyUsage=critical,keyCertSign")

    def signed(name, host, *dates):
        new(name, host)
        ssl_("x509", "-req", "-in", folder / f"{name}.csr", "-CA", folder / "ca.pem", "-CAkey", folder / "ca.key",
             "-CAcreateserial", "-out", folder / f"{name}.pem", "-extfile", ext(f"subjectAltName=DNS:{host}\n"),
             *(dates or ("-days", "2")))

    signed("good", "api.test")
    signed("wrong", "other.test")
    signed("expired", "api.test", "-not_before", "20200101000000Z", "-not_after", "20200102000000Z")
    ssl_("req", "-x509", "-newkey", "rsa:2048", "-nodes", "-keyout", folder / "self.key", "-out", folder / "self.pem",
         "-days", "2", "-subj", "/CN=api.test", "-addext", "subjectAltName=DNS:api.test")
    return folder


# ---------------------------------------------------------------- the stand-in

class Listener:
    """One certificate on one port. `script` says what each connection does, in turn (the last one stays)."""

    def __init__(self, pki, cert, maximum=None, plain=False, raw=None):
        self.context, self.names = None, []
        if not plain:
            self.context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
            if maximum:
                warnings.simplefilter("ignore", DeprecationWarning)    # old TLS is what one case offers
                self.context.set_ciphers("DEFAULT@SECLEVEL=0")
                self.context.minimum_version = ssl.TLSVersion.TLSv1
                self.context.maximum_version = maximum
            self.context.load_cert_chain(pki / f"{cert}.pem", pki / f"{cert}.key")
            self.context.sni_callback = lambda _conn, name, _context: self.names.append(name)
        self.raw, self.script, self.seen = raw, [], []
        self.sock = socket.socket()
        self.sock.bind(("127.0.0.1", 0))
        self.sock.listen(32)
        self.port = self.sock.getsockname()[1]
        threading.Thread(target=self.accept, daemon=True).start()

    def accept(self):
        while True:
            conn, _ = self.sock.accept()
            record = {"bytes": 0, "request": b"", "done": threading.Event()}
            behaviour = self.script.pop(0) if len(self.script) > 1 else (self.script[0] if self.script else None)
            self.seen.append(record)
            threading.Thread(target=self.serve, args=(conn, record, behaviour), daemon=True).start()

    def serve(self, conn, record, behaviour):
        try:
            conn.settimeout(20)
            if self.raw:
                self.raw(conn, record)
                return
            if self.context:
                conn = self.context.wrap_socket(conn, server_side=True)
            data = b""
            while True:
                head, sep, body = data.partition(b"\r\n\r\n")
                length = re.search(rb"content-length: (\d+)", head, re.I)
                if sep and length and len(body) >= int(length.group(1)):
                    break
                more = conn.recv(65536)
                if not more:
                    return
                data += more
                record["bytes"] += len(more)
                record["request"] = data
            if behaviour:
                behaviour(conn)
        except (OSError, ssl.SSLError) as error:
            record["error"] = repr(error)
        finally:
            conn.close()
            record["done"].set()

    def set(self, *script):
        self.script, self.seen = list(script), []


def sse(event, data=None):
    return f"event: {event}\ndata: {json.dumps(data or {'type': event}, ensure_ascii=False)}\n\n".encode()


def delta(text):
    return sse("content_block_delta", {"type": "content_block_delta", "index": 0,
                                       "delta": {"type": "text_delta", "text": text}})


START = (sse("message_start", {"type": "message_start", "message": {"id": "m", "content": []}})
         + sse("content_block_start", {"type": "content_block_start", "index": 0,
                                       "content_block": {"type": "text", "text": ""}}))


def end(reason="end_turn"):
    return (sse("content_block_stop") + sse("message_delta", {"type": "message_delta",
                                                             "delta": {"stop_reason": reason}})
            + sse("message_stop"))


STREAM_HEAD = b"HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\nTransfer-Encoding: chunked\r\n\r\n"


def chunk(data):
    return b"%x\r\n%s\r\n" % (len(data), data)


def stream(*parts, finish=True, pause=0, hold=0):
    """A streamed answer: each part one chunk. `finish`: the last chunk is sent. `hold`: then silent."""
    def behave(conn):
        conn.sendall(STREAM_HEAD)
        for part in parts:
            conn.sendall(chunk(part))
            time.sleep(pause)
        if finish:
            conn.sendall(b"0\r\n\r\n")
        if hold:
            silent(hold)(conn)
    return behave


def silent(seconds=30):
    """Says no more, until the other side is gone or the time is up."""
    def behave(conn):
        conn.settimeout(seconds)
        try:
            while conn.recv(1024):
                pass
        except OSError:
            pass
    return behave


def status(code, kind, headers="", code_name=None, message="words that are not looked at: credit balance"):
    error = {"type": kind, "message": message}
    if code_name:
        error["details"] = {"error_code": code_name}
    body = json.dumps({"type": "error", "error": error}).encode()

    def behave(conn):
        conn.sendall(f"HTTP/1.1 {code} X\r\nContent-Type: application/json\r\n{headers}"
                     f"Content-Length: {len(body)}\r\n\r\n".encode() + body)
    return behave


def error_event(kind):
    return sse("error", {"type": "error", "error": {"type": kind, "message": "m"}})


GOOD = stream(START, delta("Here it means "), delta("like an island."), end())


# ---------------------------------------------------------------- the host in the container

class Host:
    def __init__(self):
        self.events, self.log, self.n = queue.Queue(), [], 0
        self.process = subprocess.Popen(
            ["docker", "run", "-i", "--rm", "--pull=never", "--platform", "linux/arm64", "--name", NAME, "--user", "0",
             "--add-host", "api.test:host-gateway", "--add-host", "api.anthropic.com:127.0.0.1",
             "-v", f"{run.RUNTIME}:/ko:ro", "-v", f"{run.PLUGIN}:/plugin:ro", "-v", f"{run.ROOT / 'dev'}:/dev-kandle:ro",
             "-v", f"{WORK}:/work", "--entrypoint", "/bin/sh", run.image(), "-c",
             # The shell outlives the host script, so that an abandoned request can be watched.
             "cd /ko/lib/koreader && ./luajit /dev-kandle/ai_host.lua; sleep 600"],
            stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        threading.Thread(target=self.read, daemon=True).start()
        self.wait("up", seconds=60)

    def read(self):
        for line in self.process.stdout:
            line = line.decode(errors="replace")
            if line.startswith("@"):
                self.events.put(json.loads(line[1:]))
            else:
                self.log.append(line)

    def send(self, cmd, **more):
        self.process.stdin.write((json.dumps({"cmd": cmd, **more}, ensure_ascii=False) + "\n").encode())
        self.process.stdin.flush()

    def wait(self, ev, seconds=20, keep=None):
        until = time.time() + seconds
        while True:
            try:
                event = self.events.get(timeout=max(0.01, until - time.time()))
            except queue.Empty:
                return None
            if keep is not None:
                keep.append(event)
            if event["ev"] == ev:
                return event

    def quiet(self, seconds=1.0):
        """Everything said in this time."""
        got = []
        self.wait("nothing", seconds, got)
        return got

    def configure(self, port, **more):
        self.send("configure", to={"host": "api.test", "port": port, "cafile": "/work/pki/ca.pem",
                                   "retry_wait": 0.2, **more})

    def start(self, request=None, **more):
        self.n += 1
        self.send("ask", id=self.n, request={**BASE, **(request or {})}, **more)
        return self.n

    def ask(self, request=None, seconds=20, **more):
        ident = self.start(request, **more)
        seen = []
        done = self.wait("done", seconds, seen)
        self.texts = [e for e in seen if e["ev"] == "text" and e["id"] == ident]
        self.early = any(e["ev"] == "early" for e in seen)
        return done["result"] if done else None


def whole_result(text, cut=False, web=False, book=False, places=(), sources=()):
    """A whole good result."""
    return {"ok": True, "text": text, "cut": cut, "used": {"web": web, "book": book},
            "places": list(places), "sources": list(sources)}


BASE = {"kind": "explain", "text": PASSAGE, "before": "An ", "after": " in the rock.", "title": "Dune",
        "author": "Frank Herbert"}


def inside(command):
    return subprocess.run(["docker", "exec", NAME, "/bin/sh", "-c", command], capture_output=True, text=True,
                          errors="replace").stdout


def processes():
    """How many luajit processes the container has, zombies counted: 1 is the host alone."""
    return int(inside("n=0; for p in /proc/[0-9]*; do [ \"$(cat $p/comm 2>/dev/null)\" = luajit ] && n=$((n+1)); "
                      "done; echo $n") or -1)


def alone(seconds=5):
    until = time.time() + seconds
    while time.time() < until:
        if processes() == 1:
            return True
        time.sleep(0.1)
    return False


def reason(result):
    if result is None:
        return "no result"
    return "ok" if result["ok"] else result["reason"]


# ---------------------------------------------------------------- the cases

def normal(host, good):
    good.set(stream(START, *[delta(f"word{i} ") for i in range(20)], delta(SECRET_ANSWER), end(), pause=0.1))
    host.configure(good.port)
    result = host.ask()
    expected = "".join(f"word{i} " for i in range(20)) + SECRET_ANSWER
    check("normal: the whole answer", result == whole_result(expected), result)
    check("normal: nothing before ask returned", not host.early)
    texts = [e["text"] for e in host.texts]
    times = [e["t"] for e in host.texts]
    check("normal: text arrives while it streams, each longer than the last",
          len(texts) >= 3 and all(b.startswith(a) and len(b) > len(a) for a, b in zip(texts, texts[1:])), len(texts))
    check("normal: at most about 3 a second", all(b - a >= 0.3 for a, b in zip(times, times[1:])),
          [round(b - a, 2) for a, b in zip(times, times[1:])])
    head, _, body = good.seen[0]["request"].partition(b"\r\n\r\n")
    lines = head.decode().split("\r\n")
    headers = dict(line.split(": ", 1) for line in lines[1:])
    body = json.loads(body)
    check("the server name is asked for (SNI)", set(good.names) == {"api.test"}, good.names)
    check("max_tokens is a whole number", re.search(rb'"max_tokens":4096[,}]', good.seen[0]["request"]))
    check("request line", lines[0] == "POST /v1/messages HTTP/1.1", lines[0])
    check("request headers", headers.get("x-api-key") == KEY and headers.get("anthropic-version") == "2026-10-21"
          and headers.get("anthropic-beta") == "server-side-fallback-2026-07-01"
          and headers.get("content-type") == "application/json" and headers.get("host") == f"api.test:{good.port}",
          sorted(headers))
    check("request body: these fields and no others", sorted(body) == sorted(
        ["model", "max_tokens", "stream", "system", "messages", "output_config", "fallbacks"]), sorted(body))
    check("request body: values", body["model"] == MODEL and body["max_tokens"] == 4096 and body["stream"] is True
          and body["output_config"] == {"effort": "low"} and body["fallbacks"] == "default"
          and [m["role"] for m in body["messages"]] == ["user"] and PASSAGE in body["messages"][0]["content"]
          and "Answer in English" in body["system"])

    good.set(GOOD)
    result = host.ask({"kind": "ask", "question": "Why?", "history": [{"answer": "Because."},
                                                                     {"question": "And?", "answer": "So."}]})
    body = json.loads(good.seen[0]["request"].partition(b"\r\n\r\n")[2])
    check("ask with history", reason(result) == "ok" and [m["role"] for m in body["messages"]] ==
          ["user", "assistant", "user", "assistant", "user"] and body["messages"][-1]["content"] == "Why?", result)


FULL = "Монгол арал — 日本語 🙂.\n\n## Гарчиг\n**Тод** үг\n- мөр"
CLEAN = "Монгол арал — 日本語 🙂.\n\nГарчиг\nТод үг\nмөр"


def noisy():
    """Everything a stream may hold that is not the answer, with CRLF line ends."""
    text = (": keep alive\n\n".encode() + START + sse("ping")
            + sse("content_block_start", {"type": "content_block_start", "index": 1,
                                          "content_block": {"type": "thinking", "thinking": ""}})
            + sse("content_block_delta", {"type": "content_block_delta", "index": 1,
                                          "delta": {"type": "thinking_delta", "thinking": "not this"}})
            + sse("content_block_delta", {"type": "content_block_delta", "index": 1,
                                          "delta": {"type": "signature_delta", "signature": "nor this"}})
            + sse("something_new") + delta(FULL[:9])
            + sse("content_block_start", {"type": "content_block_start", "index": 2,
                                          "content_block": {"type": "fallback"}})
            + delta(FULL[9:]) + end())
    return text.replace(b"\n", b"\r\n")


def pieces(host, good):
    def raw(data):
        def behave(conn):
            conn.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
            for i in range(len(data)):    # a TLS record for every byte
                conn.sendall(data[i:i + 1])
        return behave

    text = noisy()
    whole = STREAM_HEAD + b"".join(chunk(text[i:i + 1]) for i in range(len(text))) + b"0\r\n\r\n"
    host.configure(good.port)
    for tls, listener in (("1.3", good), ("1.2", good12)):
        host.configure(listener.port)
        listener.set(raw(whole))
        result = host.ask(seconds=60)
        check(f"byte by byte, chunks of one byte, TLS {tls}", result == whole_result(CLEAN),
              result)
    host.configure(good.port)
    good.set(raw(b"HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\n\r\n" + noisy()))
    result = host.ask(seconds=60)
    check("byte by byte, ended by the close", reason(result) == "ok" and result["text"] == CLEAN, result)


def errors(host, good):
    host.configure(good.port)

    def case(what, expected, connections, *script):
        good.set(*script)
        result = host.ask()
        time.sleep(0.2)
        check(f"{what}: {expected}, {connections} request(s)",
              reason(result) == expected and len(good.seen) == connections, (reason(result), len(good.seen)))
        return result

    case("401", "bad_key", 1, status(401, "authentication_error"))
    case("403", "bad_key", 1, status(403, "permission_error"))
    case("402", "no_credit", 1, status(402, "billing_error"))
    case("400 billing", "no_credit", 1, status(400, "billing_error"))
    too_low = "Your credit balance is too low to access the Anthropic API."
    case("400 with nothing left", "no_credit", 1, status(400, "invalid_request_error", message=too_low))
    case("404 with those words", "no_answer", 1, status(404, "not_found_error", message=too_low))
    case("400 other", "no_answer", 1, status(400, "invalid_request_error"))
    case("404", "no_answer", 1, status(404, "not_found_error"))
    case("429 twice", "busy", 2, status(429, "rate_limit_error"))
    case("429 asking for a long wait", "busy", 1, status(429, "rate_limit_error", "Retry-After: 60\r\n"))
    case("429 spend cap", "no_credit", 1, status(429, "rate_limit_error", code_name="enforced_spend_limit_reached"))
    started = time.time()
    case("429 with a short wait, then fine", "ok", 2, status(429, "rate_limit_error", "Retry-After: 1\r\n"), GOOD)
    check("the short wait was waited", time.time() - started >= 1)
    case("529 then fine", "ok", 2, status(529, "overloaded_error"), GOOD)
    case("529 twice", "busy", 2, status(529, "overloaded_error"))
    case("500 then fine", "ok", 2, status(500, "api_error"), GOOD)
    case("500 twice", "no_answer", 2, status(500, "api_error"))
    case("error event before any text, then fine", "ok", 2, stream(START, error_event("overloaded_error")), GOOD)
    result = case("error event after text: not retried", "busy", 1,
                  stream(START, delta("half"), error_event("overloaded_error")), GOOD)
    check("error event: no partial answer", result and "text" not in result, result)
    case("error event: authentication", "bad_key", 1, stream(START, error_event("authentication_error")))
    case("error event: unknown", "no_answer", 1, stream(START, delta("half"), error_event("new_error")))
    case("redirect is not followed", "no_answer", 1,
         status(307, "x", f"Location: https://api.test:{good.port}/elsewhere\r\n"))
    case("200 that is not a stream", "no_answer", 1, status(200, "x"))
    case("not HTTP", "no_answer", 1, lambda c: c.sendall(b"SSH-2.0-nothing\r\n\r\n"))
    case("closed with no answer: not retried", "no_answer", 1, lambda c: None, GOOD)
    case("data that is not JSON", "no_answer", 1, stream(START, b"data: {oops\n\n", end()))
    case("an endless line", "no_answer", 1, stream(*[b"data: " + b"a" * 60000] * 6))
    case("an endless answer", "no_answer", 1, stream(START, *[delta("a" * 30000)] * 4, end()))

    case("cut before message_stop, last chunk sent", "no_answer", 1,
         stream(START, delta("half"), sse("content_block_stop")))
    case("cut before message_stop, connection closed", "no_answer", 1, stream(START, delta("half"), finish=False))
    case("cut inside a chunk", "no_answer", 1,
         lambda c: c.sendall(STREAM_HEAD + chunk(START) + b"400\r\nevent: content_blo"))

    case("refused after some text", "refused", 1, stream(START, delta("half"), end("refusal")))
    case("refused before any text", "refused", 1, stream(START, end("refusal")))
    result = case("out of tokens", "ok", 1, stream(START, delta("half an answer"), end("max_tokens")))
    check("out of tokens: cut", result == whole_result("half an answer", cut=True), result)
    case("out of tokens with nothing said", "no_answer", 1, stream(START, end("max_tokens")))
    case("an empty answer", "no_answer", 1, stream(START, delta("  "), end()))


def stalls(host, good):
    def timed(what, expected, connections, script, low, high, **limits):
        host.configure(good.port, **limits)
        good.set(script)
        started = time.time()
        result = host.ask()
        took = time.time() - started
        check(f"{what}: {expected} after {low} to {high} s",
              reason(result) == expected and low <= took <= high and len(good.seen) == connections,
              (reason(result), round(took, 2), len(good.seen)))
        check(f"{what}: no process left", alone())

    timed("silent after the request", "no_answer", 1, silent(), 1.8, 4, idle=2)
    timed("silent in mid-stream", "no_answer", 1, stream(START, delta("half"), finish=False, hold=30), 1.8, 4, idle=2)

    def pinging(conn):
        conn.sendall(STREAM_HEAD + chunk(START))
        for _ in range(100):
            conn.sendall(chunk(sse("ping")))
            time.sleep(0.3)

    timed("pings for ever", "no_answer", 1, pinging, 3.8, 6, idle=2, whole=4)
    good.set(stream(START, sse("ping"), sse("ping"), sse("ping"), delta("late"), end(), pause=1.2))
    host.configure(good.port, idle=2)
    check("slow but not silent: ok", reason(host.ask()) == "ok")

    good.set(stream(START, *[delta(f"part{i} ") for i in range(8)], end(), pause=0.7))
    host.send("clock", back=True)
    host.configure(good.port, idle=2)
    result = host.ask()
    host.send("clock", back=False)
    check("the clock set back while it streams: ok", reason(result) == "ok", reason(result))

    good.set(stream(START, delta("all of it"), end()))
    host.configure(good.port)
    result = host.ask({"kind": "translate", "text": "y" * 8001})
    check("a selection too long to send whole: the translation is marked cut", result and result.get("cut") is True, result)
    result = host.ask({"text": "y" * 8001})
    check("and an explanation of it is not", result and result.get("cut") is False, result)

    host.configure(mute.port, connect=2)
    mute.set()
    started = time.time()
    result = host.ask()
    took = time.time() - started
    check("no handshake: no_answer after the connect limit, not retried",
          reason(result) == "no_answer" and 1.8 <= took <= 4 and len(mute.seen) == 1, (result, took, len(mute.seen)))
    host.send("wifi", on=False)
    check("no handshake with Wi-Fi off: no_wifi", reason(host.ask()) == "no_wifi")
    host.send("wifi", on=True)
    check("no handshake: no process left", alone())


def trust(host, good):
    for what, listener, more in (("another host's certificate", wrong, {}), ("self-signed", selfsigned, {}),
                                 ("expired", expired, {}), ("TLS 1.1 only", old, {}), ("no TLS", plain, {}),
                                 ("an authority we do not know", good, {"cafile": "data/ca-bundle.crt"}),
                                 ("no certificate list", good, {"cafile": "/work/nothing.pem"})):
        listener.set(GOOD)
        host.configure(listener.port, **more)
        result = host.ask()
        for record in listener.seen:
            record["done"].wait(25)
        sent = sum(r["bytes"] for r in listener.seen) if listener is not plain else 0
        check(f"{what}: insecure", reason(result) == "insecure", result)
        check(f"{what}: nothing of the request arrived, one try", sent == 0 and len(listener.seen) <= 1,
              (sent, len(listener.seen)))
    check("plain server: the key never went in the clear", not any(KEY.encode() in r.get("clear", b"")
                                                                  for r in plain.seen))


def network(host, good):
    nobody = socket.socket()
    nobody.bind(("127.0.0.1", 0))    # bound, not listening: refused
    closed = nobody.getsockname()[1]
    for online, expected in ((True, "no_answer"), (False, "no_wifi")):
        host.send("wifi", on=online)
        host.configure(closed, connect=3)    # Docker's way to this computer may not refuse, only hang
        check(f"connection refused, Wi-Fi {'on' if online else 'off'}: {expected}", reason(host.ask()) == expected)
        host.configure(good.port, host="nothing.invalid", connect=3)
        check(f"unknown name, Wi-Fi {'on' if online else 'off'}: {expected}", reason(host.ask()) == expected)
    host.send("wifi", on=True)
    hangup.set()
    host.configure(hangup.port)
    check("closed in the handshake: no_answer, tried twice",
          reason(host.ask()) == "no_answer" and len(hangup.seen) == 2, len(hangup.seen))
    host.send("configure", to={})
    check("with nothing configured: the real name, which leads nowhere here", reason(host.ask()) == "no_answer")
    nobody.close()


def cancels(host, good):
    def quiet_after(what, ident_seen=()):
        said = host.quiet(1.0)
        check(f"cancel {what}: no callback after it", not [e for e in said if e["ev"] in ("text", "done")], said)
        check(f"cancel {what}: no process left", alone())

    def cancel(what, listener, script, delay, **limits):
        host.configure(listener.port, **limits)
        listener.set(script)
        ident = host.start()
        host.wait("asked")
        time.sleep(delay)
        during = processes()
        host.send("cancel", id=ident)
        host.wait("cancelled")
        quiet_after(what)
        return during

    host.configure(good.port)
    good.set(GOOD)
    host.start(cancel_now=True)
    host.wait("asked")
    quiet_after("at once")
    check("cancel during the handshake: a child was running", cancel("during the handshake", mute, None, 0.5) == 2)
    check("cancel before the headers: a child was running", cancel("before the headers", good, silent(), 0.7) == 2)
    cancel("in mid-stream", good, stream(START, delta("half"), finish=False, hold=30), 1.0)
    cancel("in the retry wait", good, status(529, "overloaded_error", "Retry-After: 4\r\n"), 1.0)
    check("cancel in the retry wait: not tried again", len(good.seen) == 1)

    host.configure(good.port)
    good.set(stream(START, delta("one "), delta("two"), finish=False, hold=30))
    host.start(cancel_in_text=True)
    host.wait("text")
    quiet_after("from inside on_text")

    good.set(silent())
    host.start()
    host.start()
    time.sleep(0.7)
    host.send("stop")
    host.wait("stopped")
    quiet_after("all with ai.stop")

    good.set(GOOD)
    ident = host.n + 1
    host.ask()
    host.send("cancel", id=ident)
    check("cancel after the end is nothing", host.wait("cancelled") is not None)

    good.set(silent())
    host.start()
    time.sleep(0.7)
    host.send("sleep", on=True)
    check("asleep: the child is ended", alone(3))
    check("asleep: nothing is said", not [e for e in host.quiet(1.5) if e["ev"] in ("text", "done")])
    host.send("sleep", on=False)
    done = host.wait("done", 5)
    check("awake again: no_answer", done and reason(done["result"]) == "no_answer", done)


def secrets(host, good):
    good.set(stream(START, delta(SECRET_ANSWER), finish=False, hold=30))
    host.configure(good.port)
    ident = host.start()
    time.sleep(0.7)
    listing = inside("cat /proc/[0-9]*/cmdline /proc/[0-9]*/environ 2>/dev/null | tr '\\0' '\\n'")
    check("a child is running", processes() == 2)
    check("key, words and answer in no argument or environment",
          "luajit" in listing and not any(s in listing for s in (KEY, PASSAGE, SECRET_ANSWER)))
    host.send("cancel", id=ident)
    host.wait("cancelled")
    holding = inside(f"grep -rl -e {KEY} -e {PASSAGE} -e {SECRET_ANSWER} /work/data /tmp /var/tmp 2>/dev/null").split()
    check("no file holds anything of it, not even the key's own", holding == [],
          holding)


# ---------------------------------------------------------------- turns with searches

def event(name, **more):
    return sse(name, {"type": name, **more})


def start_block(block):
    return lambda i: event("content_block_start", index=i, content_block=block)


def deltas(i, *changes):
    return b"".join(event("content_block_delta", index=i, delta=change) for change in changes)


def halves(text):
    return [text[:len(text) // 2], text[len(text) // 2:]]


def said(text, *cites):
    def make(i):
        block = {"type": "text", "text": ""}
        return (start_block(block)(i) + deltas(i, *[{"type": "citations_delta", "citation": c} for c in cites])
                + deltas(i, *[{"type": "text_delta", "text": part} for part in halves(text) if part])
                + event("content_block_stop", index=i))
    return make


def thinking(words, signature):
    def make(i):
        return (start_block({"type": "thinking", "thinking": "", "signature": ""})(i)
                + deltas(i, *[{"type": "thinking_delta", "thinking": part} for part in halves(words)])
                + deltas(i, {"type": "signature_delta", "signature": signature}) + event("content_block_stop", index=i))
    return make


def call(kind, ident, name, raw):
    def make(i):
        return (start_block({"type": kind, "id": ident, "name": name, "input": {}})(i)
                + deltas(i, *[{"type": "input_json_delta", "partial_json": part} for part in halves(raw) if part])
                + event("content_block_stop", index=i))
    return make


def book_call(ident, query=None, raw=None):
    return call("tool_use", ident, "search_book", raw if raw is not None else json.dumps({"query": query}))


def web_call(ident, query):
    return call("server_tool_use", ident, "web_search", json.dumps({"query": query}))


def whole(block):
    return lambda i: start_block(block)(i) + event("content_block_stop", index=i)


def web_result(ident, *found, error=None, size=0):
    content = [{"type": "web_search_result", "title": t, "url": u, "encrypted_content": "enc+/=" + u + "A" * size,
                "page_age": None} for t, u in found]
    if error:
        content = {"type": "web_search_tool_result_error", "error_code": error}
    return whole({"type": "web_search_tool_result", "tool_use_id": ident, "content": content})


def from_web(url, title):
    return {"type": "web_search_result_location", "url": url, "title": title, "encrypted_index": "ix",
            "cited_text": "c"}


def from_book(source):
    return {"type": "search_result_location", "source": source, "title": "t", "cited_text": "c",
            "search_result_index": 0, "start_block_index": 0, "end_block_index": 1}


def turn(*blocks, stop="end_turn", pause=0.15):
    parts = [event("message_start", message={"id": "m", "content": []})]
    parts += [make(i) for i, make in enumerate(blocks)]
    parts.append(event("message_delta", delta={"stop_reason": stop}) + event("message_stop"))
    return stream(*parts, pause=pause)


def asks(*blocks, **more):
    return turn(*blocks, stop="tool_use", **more)


def bodies(listener):
    return [json.loads(r["request"].partition(b"\r\n\r\n")[2]) for r in listener.seen]


def place(n, match="Stilgar"):
    return {"start": f"/p[{n}]", "end": f"/p[{n}].8", "page": n, "label": str(n), "chapter": f"Chapter {n}",
            "before": "Then ", "match": match, "after": " spoke."}


BOOK = {"any": [place(3), place(7)]}


def tools(host, good):
    host.configure(good.port)

    def run(script, book=None, web=False, request=None, seconds=30):
        host.send("web", on=web)
        good.set(*script)
        ident = host.start({**(request or {"kind": "ask", "question": "Who?"}),
                            **({"stub": book} if book is not None else {})})
        seen = []
        done = host.wait("done", seconds, seen)
        time.sleep(0.2)
        mine = [e for e in seen if e.get("id") == ident]
        statuses = [(e["what"], e["fresh"]) for e in mine if e["ev"] == "status"]
        texts = [e["text"] for e in mine if e["ev"] == "text"]
        return (done["result"] if done else None), bodies(good), statuses, texts

    def results(body):
        return body["messages"][-1]["content"]

    # one search of the book, cited
    first = asks(thinking("Hmm. Монгол", "sig+/=\\x"), said("Let me look. "), book_call("t1", "Stilgar"))
    final = turn(said("He is a leader.", from_book("place-2"), from_book("place-1"), from_book("place-2")))
    result, sent, statuses, texts = run([first, final], BOOK)
    check("book: the answer, the places in the order first cited",
          result == whole_result("He is a leader.", book=True, places=[place(7), place(3)]), result)
    check("book: the short words before the search are taken back", statuses == [("book", True)]
          and (not texts or texts[-1] == "He is a leader."), (statuses, texts))
    check("book: two requests, the same tools and system", len(sent) == 2 and sent[0]["tools"] == sent[1]["tools"]
          and sent[0]["system"] == sent[1]["system"] and [t["name"] for t in sent[0]["tools"]] == ["search_book"],
          len(sent))
    check("book: the body with tools", sorted(sent[0]) == sorted(
        ["model", "max_tokens", "stream", "system", "messages", "output_config", "fallbacks", "tools"]))
    schema = sent[0]["tools"][0]["input_schema"]
    check("book: the tool's schema", schema["required"] == ["query"] and schema["type"] == "object"
          and "has already read" in sent[0]["tools"][0]["description"], schema)
    check("book: rules for searching, none for the web", "Look things up" in sent[0]["system"]
          and "Search the web" not in sent[0]["system"])
    check("book: the turn goes back as it came", sent[1]["messages"][1] == {"role": "assistant", "content": [
        {"type": "thinking", "thinking": "Hmm. Монгол", "signature": "sig+/=\\x"},
        {"type": "text", "text": "Let me look. "},
        {"type": "tool_use", "id": "t1", "name": "search_book", "input": {"query": "Stilgar"}}]},
        sent[1]["messages"][1])
    block = results(sent[1])[0]
    check("book: only tool results, with search results that can be cited",
          len(results(sent[1])) == 1 and block["tool_use_id"] == "t1" and "is_error" not in block
          and block["content"][0] == {"type": "search_result", "source": "place-1", "title": "Chapter 3, page 3",
                                      "content": [{"type": "text", "text": "Then Stilgar spoke."}],
                                      "citations": {"enabled": True}}
          and block["content"][1]["source"] == "place-2", block)

    long = {"any": [{**place(1), "before": "б" * 600, "match": "м" * 600, "after": "а" * 600}] * 20}
    result, sent, _, _ = run([asks(book_call("t1", "x" * 1000)), final], long)
    block = results(sent[1])[0]["content"]
    check("book: about 900 bytes a place, ten at most", len(block) == 10
          and all(800 <= len(b["content"][0]["text"].encode()) <= 900 for b in block), len(block))
    check("book: the same place cited twice is told once", result and len(result["places"]) == 1, result and result["places"])

    # several searches, two calls in one response
    script = [asks(book_call("t1", "a"), book_call("t2", "b")), asks(book_call("t3", "c")),
              turn(said("Done.", from_book("place-3"), from_book("place-1")))]
    result, sent, statuses, _ = run(script, {"places": {"a": [place(1)], "b": [place(2)], "c": [place(9)]}})
    check("book: two calls, two results in one message", len(sent) == 3
          and [r["tool_use_id"] for r in results(sent[1])] == ["t1", "t2"], len(sent))
    check("book: sources numbered across searches", result == whole_result("Done.", book=True, places=[place(9), place(1)]),
          result)
    check("book: the history grows", [m["role"] for m in sent[2]["messages"]] ==
          ["user", "assistant", "user", "assistant", "user"])

    result, sent, _, _ = run([asks(book_call("t1", "zebra")), turn(said("No."))], {"any": []})
    check("book: nothing found", results(sent[1])[0]["content"] == [{"type": "text", "text": "No results found."}]
          and result == whole_result("No.", book=True), (results(sent[1]), result))
    check("{} and []: empty lists are lists", b'"content":[{' in good.seen[1]["request"])

    result, sent, _, _ = run([asks(book_call("t1", "q")), turn(said("Sorry."))], {"fail": True})
    check("book: a search that fails says so and nothing of why", results(sent[1])[0] ==
          {"type": "tool_result", "tool_use_id": "t1", "is_error": True, "content": "The search failed."}
          and result == whole_result("Sorry."), (results(sent[1]), result))

    bad = [asks(book_call("t1", raw='{"query": "  "}'), book_call("t2", raw='{"query": 5}'), book_call("t3", raw=""),
                book_call("t4", raw='{"query": '), book_call("t5", raw="[]"), call("tool_use", "t6", "rm", "{}")),
           turn(said("Well."))]
    result, sent, _, _ = run(bad, BOOK)
    got = results(sent[1])
    check("bad input: one error result for each, none searched", [r["tool_use_id"] for r in got] ==
          [f"t{n}" for n in range(1, 7)] and all(r["is_error"] for r in got) and result == whole_result("Well."), got)
    raw = good.seen[1]["request"]
    check("{} stays {} and never []", b'"input":[]' not in raw and raw.count(b'"input":{}') == 4, raw.count(b'"input":{}'))

    result, sent, statuses, _ = run([turn(said("Half. "), book_call("t1", "a"), stop="max_tokens")], BOOK)
    check("max_tokens with a call: not run, one request, the words stand",
          len(sent) == 1 and result == whole_result("Half.", cut=True), (len(sent), result))

    # the limits
    many = lambda n: asks(*[book_call(f"c{n}-{i}", "a") for i in range(3)])
    result, sent, _, _ = run([many(1), many(2), turn(said("Enough."))], BOOK)
    errors_ = [r.get("is_error", False) for r in results(sent[2])]
    check("limit: five book searches, then an error result", errors_ == [False, False, True]
          and results(sent[2])[2]["content"] == "Search limit reached. Answer now with what you have.",
          errors_)
    one = [asks(book_call(f"c{i}", "a")) for i in range(1, 7)]
    result, sent, _, _ = run(one, BOOK)
    check("limit: six requests, the last told to answer; no text then: no_answer", len(sent) == 6
          and reason(result) == "no_answer" and results(sent[5])[0]["content"].startswith("Search limit")
          and not results(sent[4])[0].get("is_error"), (len(sent), result))
    result, sent, _, _ = run(one[:5] + [turn(said("At last."))], BOOK)
    check("limit: an answer on the last request", len(sent) == 6 and result == whole_result("At last.", book=True), result)

    result, sent, _, _ = run([one[0], status(529, "overloaded_error")] + one[1:5] + [turn(said("At last."))], BOOK)
    check("limit: a retry is not one of the six", len(sent) == 7 and reason(result) == "ok", (len(sent), result))

    result, sent, _, _ = run(one[:5] + [asks(said("Short answer."), book_call("c6", "a"))], BOOK)
    check("limit: words said before one search too many are the answer", len(sent) == 6
          and result == whole_result("Short answer.", book=True), result)
    result, sent, _, _ = run([asks(said("Let me look."), book_call("c1", "a"))] + one[1:], BOOK)
    check("limit: words from before an early search are not", reason(result) == "no_answer", result)
    result, _, _, _ = run([asks(said("Looking."), book_call("t1", "a"), pause=0),
                           turn(said("Quick."), pause=0)], BOOK)
    check("all in one go: the whole answer, whether or not the search was announced",
          result == whole_result("Quick.", book=True), result)

    # the web
    url = "https://www.Example.org:443/sand%20dune?a=1"
    searched = turn(said("I'll check. "), web_call("s1", "dune"),
                    web_result("s1", ("Sand dune", url)),
                    said("Dunes walk. ", from_web(url, "  Sand\n**dune** "), from_web("ftp://x.org/", "no"),
                         from_web("http://en.wikipedia.org/wiki/Copepod", ""), from_web(url, "again")),
                    said("Small."))
    result, sent, statuses, texts = run([searched], web=True)
    check("web: the answer and its sources", result == whole_result("Dunes walk. Small.", web=True, sources=[
        {"title": "Sand dune", "url": url, "host": "example.org"},
        {"title": "en.wikipedia.org", "url": "http://en.wikipedia.org/wiki/Copepod", "host": "en.wikipedia.org"}]),
        result)
    check("web: status, the preamble taken back", statuses == [("web", True)], statuses)
    check("web: the tool and its rules", sent[0]["tools"] == [{"type": "web_search_20250305", "name": "web_search",
                                                               "max_uses": 3}]
          and "search the web, also when" in sent[0]["system"], sent[0].get("tools"))

    result, _, _, _ = run([turn(web_call("s1", "q"), web_result("s1", error="max_uses_exceeded"), said("Unsure."))],
                          web=True)
    check("web: an error block: the answer, nothing searched", result == whole_result("Unsure."), result)

    # all that a search found comes as one event, on one line
    result, _, _, _ = run([turn(web_call("s1", "q"), web_result("s1", *[("T", url)] * 10, size=200_000),
                                said("Large.", from_web(url, "T")))], web=True)
    check("web: two megabytes found", result and result.get("text") == "Large." and len(result["sources"]) == 1,
          result and result.get("reason"))

    # the service takes no request with these tools: the answer without a search
    refuse = status(400, "invalid_request_error", message="tools.0: not for this model")
    result, sent, statuses, _ = run([refuse, turn(said("Plain."))], BOOK, web=True)
    check("tools refused: asked again without any", result == whole_result("Plain.") and len(sent) == 2
          and "tools" in sent[0] and "tools" not in sent[1] and "Look things up" not in sent[1]["system"]
          and sent[1]["messages"] == sent[0]["messages"], (result, len(sent)))
    result, sent, _, _ = run([asks(book_call("t1", "a")), refuse, turn(said("Plain."))], BOOK, web=True)
    check("results refused: from the start, without any", result == whole_result("Plain.") and len(sent) == 3
          and "tools" not in sent[2] and sent[2]["messages"] == sent[0]["messages"], (result, len(sent)))
    long = "Words told before. " * 30
    result, sent, _, _ = run([asks(said(long), book_call("t1", "a")), refuse, turn(said("Plain."))], BOOK)
    check("results refused: what was told is taken back", result == whole_result("Plain."), result)
    result, sent, _, _ = run([refuse, refuse], BOOK, web=True)
    check("refused twice: no_answer, no third request", len(sent) == 2 and reason(result) == "no_answer", len(sent))

    # long words before a search stay, then a paragraph
    keep = "A long first part. " * 20
    result, _, statuses, texts = run([turn(said(keep.rstrip()), web_call("s1", "q"), web_result("s1"),
                                           said("More."))], web=True)
    check("long text before a search is kept, with a paragraph break", statuses == [("web", False)]
          and result == whole_result(keep.rstrip() + "\n\nMore.", web=True), (statuses, result))
    result, _, statuses, _ = run([turn(said("Cited.", from_web(url, "T")), web_call("s1", "q"), web_result("s1"),
                                       said(" And."))], web=True)
    check("short but cited text before a search is kept", statuses == [("web", False)] and result
          and result["text"] == "Cited.\n\n And." and len(result["sources"]) == 1, (statuses, result))
    result, _, statuses, _ = run([turn(said("Only this."), web_call("s1", "q"), web_result("s1"), said("  "))],
                                 web=True)
    check("nothing after the search: what was taken back is the answer", result == whole_result("Only this.", web=True),
          result)
    result, sent, statuses, texts = run([asks(said("Looking."), book_call("t1", "a"), pause=0.5),
                                         turn(said("Found it."), pause=0.5)], BOOK)
    check("the text is told again after it was taken back", texts and texts[0] == "Looking."
          and result["text"] == "Found it.", (texts, result))

    # both, and pause_turn
    both = [asks(web_call("s1", "w"), web_result("s1", ("W", url)), book_call("t1", "a")),
            turn(said("Both.", from_web(url, "W"), from_book("place-1")))]
    result, sent, statuses, _ = run(both, BOOK, web=True)
    check("web and book in one response", result == whole_result("Both.", web=True, book=True, places=[place(3)], sources=[
        {"title": "W", "url": url, "host": "example.org"}]) and [w for w, _ in statuses] == ["web", "book"]
        and [t["name"] for t in sent[0]["tools"]] == ["search_book", "web_search"], (result, statuses))
    back = sent[1]["messages"][1]["content"]
    check("web: the result goes back whole", [b["type"] for b in back] ==
          ["server_tool_use", "web_search_tool_result", "tool_use"]
          and back[1]["content"][0]["encrypted_content"] == "enc+/=" + url and back[1]["content"][0]["page_age"] is None
          and back[0]["input"] == {"query": "w"}, back)

    paused = turn(web_call("s1", "w"), stop="pause_turn")
    result, sent, _, _ = run([paused, turn(web_result("s1", ("W", url)), said("After a pause."))], web=True)
    check("pause_turn: sent back with no new message", len(sent) == 2
          and [m["role"] for m in sent[1]["messages"]] == ["user", "assistant"]
          and result == whole_result("After a pause.", web=True), (len(sent), result))
    result, sent, _, _ = run([paused], web=True)
    check("pause_turn for ever: six requests, no_answer", len(sent) == 6 and reason(result) == "no_answer",
          (len(sent), result))

    # text with citations goes back as it came
    result, sent, _, _ = run([asks(said("Cited words.", from_web(url, "T")), book_call("t1", "a")),
                              turn(said("End."))], BOOK, web=True)
    check("text goes back with its citations", sent[1]["messages"][1]["content"][0] ==
          {"type": "text", "text": "Cited words.", "citations": [from_web(url, "T")]},
          sent[1]["messages"][1]["content"][0])

    # a fallback mid-stream
    fell = asks(thinking("old", "s0"), whole({"type": "redacted_thinking", "data": "r"}), said("Kept. "),
                web_call("s0", "lost"), web_call("s1", "w"), web_result("s1"), book_call("t0", "a"),
                whole({"type": "fallback", "from": {"model": "a"}, "to": {"model": "b"}}),
                thinking("new", "s2"), book_call("t1", "a"))
    result, sent, _, _ = run([fell, turn(said("Fine."))], BOOK, web=True)
    back = sent[1]["messages"][1]["content"]
    check("fallback: what the first model may not send back is dropped", [b["type"] for b in back] ==
          ["text", "server_tool_use", "web_search_tool_result", "fallback", "thinking", "tool_use"]
          and back[1]["id"] == "s1" and back[2]["content"] == [] and [r["tool_use_id"] for r in results(sent[1])] == ["t1"],
          [b["type"] for b in back])

    # web search switched off for the account
    off = status(400, "invalid_request_error", message="Web search is not enabled for this organization.")
    result, sent, _, _ = run([off, turn(said("Without."))], web=True, request={"kind": "explain"})
    check("web not enabled: asked again without it, silently", len(sent) == 2 and "tools" not in sent[1]
          and "Search" not in sent[1]["system"] and result == whole_result("Without."), (len(sent), result))
    result, sent, _, _ = run([off, asks(book_call("t1", "a")), turn(said("Book only."))], BOOK, web=True)
    check("web not enabled with a book: the book stays", len(sent) == 3
          and all([t["name"] for t in b["tools"]] == ["search_book"] for b in sent[1:])
          and reason(result) == "ok", len(sent))
    result, sent, _, _ = run([off], web=True)
    check("web not enabled twice: once more, then no_answer", len(sent) == 2 and reason(result) == "no_answer",
          (len(sent), result))

    # a later round that fails
    again = asks(book_call("t1", "a"))
    result, sent, _, _ = run([again, status(529, "overloaded_error"), turn(said("Then."))], BOOK)
    check("later round busy once: tried again", len(sent) == 3 and reason(result) == "ok"
          and sent[1] == sent[2], (len(sent), result))
    result, sent, _, _ = run([again, status(529, "overloaded_error")], BOOK)
    check("later round busy twice: busy", len(sent) == 3 and reason(result) == "busy", (len(sent), result))
    result, sent, _, _ = run([again, stream(START, delta("half"), error_event("overloaded_error"))], BOOK)
    check("later round failing after text: not retried", len(sent) == 2 and reason(result) == "busy",
          (len(sent), result))

    cut_off = stream(START, sse("content_block_delta", {"type": "content_block_delta", "index": 0, "delta": {
        "type": "citations_delta", "citation": from_web(url, "Lost")}}), error_event("overloaded_error"))
    result, _, _, _ = run([cut_off, turn(said("Clean."))], web=True)
    check("a failed try cites nothing", result == whole_result("Clean."), result)

    # no searching where it is not wanted
    result, sent, _, _ = run([GOOD], BOOK, web=True, request={"kind": "translate"})
    check("translate: no tools, no rules for them", "tools" not in sent[0] and "Search" not in sent[0]["system"]
          and reason(result) == "ok", sorted(sent[0]))
    result, sent, _, _ = run([GOOD], BOOK)
    check("web off: the book only", [t["name"] for t in sent[0]["tools"]] == ["search_book"])
    result, sent, _, _ = run([GOOD])
    check("web off and no book: no tools", "tools" not in sent[0] and "Search" not in sent[0]["system"])

    # what the child says of its searching, spoiled
    for what, text in (("not JSON", "{oops"), ("another shape", '{"used":5,"places":"x","sources":[1,{}]}'),
                       ("too large", '{"used":{"web":true},"places":[' + ",".join(["{}"] * 100000) + "]}")):
        host.send("tail", text=text)
        result, _, _, _ = run([turn(web_call("s1", "w"), web_result("s1"), said("Still."))], web=True)
        check(f"end message {what}: the answer with empty lists", result == whole_result("Still."), result)
    host.send("tail")

    # time
    host.configure(good.port, idle=2)
    result, _, _, _ = run([again, turn(said("Slow book."))], {**BOOK, "delay": 4})
    check("a book search longer than the idle limit does not end the job", reason(result) == "ok", result)
    host.configure(good.port, whole=3, whole_tools=20)
    result, _, _, _ = run([again, turn(said("Longer."))], {**BOOK, "delay": 4})
    check("with tools the longer whole limit holds", reason(result) == "ok", result)

    host.configure(good.port)
    host.send("web", on=False)
    good.set(again, turn(said("never")))
    host.start({"kind": "ask", "question": "Who?", "stub": {**BOOK, "delay": 30}})
    host.wait("status")
    time.sleep(0.5)
    during = processes()
    ident = host.n
    host.send("cancel", id=ident)
    host.wait("cancelled")
    check("cancel during a book search: the child is gone", during == 2 and alone(3), during)
    check("cancel during a book search: nothing more", not [e for e in host.quiet(1.0) if e["ev"] in ("text", "done")]
          and len(good.seen) == 1)
    good.set(asks(said("Hm."), book_call("t1", "a")), turn(said("never")))
    host.start({"kind": "ask", "question": "Who?", "stub": BOOK}, cancel_in_status=True)
    host.wait("status")
    check("cancel from inside on_status", alone(3)
          and not [e for e in host.quiet(1.0) if e["ev"] == "done"])

    # nothing private in a log or a file, with searches too
    good.set(asks(book_call("t1", SECRET_ANSWER)), stream(START, delta(SECRET_ANSWER), finish=False, hold=30))
    host.start({"kind": "ask", "question": PASSAGE, "stub": {"any": [place(1, PASSAGE)]}})
    time.sleep(1.5)
    listing = inside("cat /proc/[0-9]*/cmdline /proc/[0-9]*/environ 2>/dev/null | tr '\\0' '\\n'")
    check("searching: nothing private in an argument or environment",
          not any(s in listing for s in (KEY, PASSAGE, SECRET_ANSWER)))
    host.send("cancel", id=host.n)
    host.wait("cancelled")
    holding = inside(f"grep -rl -e {KEY} -e {PASSAGE} -e {SECRET_ANSWER} /work/data /tmp /var/tmp 2>/dev/null").split()
    check("searching: nothing private in a file", holding == [], holding)


def keys(host):
    def key(**more):
        host.send("key", **more)
        return host.wait("key")

    gone = key()
    check("no key: not ready", not gone["ready"] and gone["name"] == "Claude")
    result = host.ask()
    check("no key: no_key, nothing sent, not before ask returns", reason(result) == "no_key" and not host.early
          and processes() == 1, result)
    bad = key(key="two words are not a key")
    check("a wrong string is not saved", not bad["ok"] and bad["reason"] == "invalid" and not bad["ready"], bad)
    saved = key(key=f"  {KEY}\n", umask=0)
    check("saved, trimmed, mode 0600 even under umask 0",
          saved["ok"] and saved["read"] == KEY and saved["mode"] == "rw-------" and saved["ready"],
          {k: v for k, v in saved.items() if k != "read"})
    again = key(key=KEY, umask=0)
    check("saved again, still 0600", again["ok"] and again["mode"] == "rw-------")

    # the file is sealed, the secret is somewhere else
    path, secret = "/work/data/settings/kandleos-claude-key", "/var/local/kandleos/key-secret"
    def ask_again():
        host.send("key", look=True)
        return host.wait("key")
    key(key=KEY)
    first = inside(f"od -An -tx1 {path}")
    check("the key cannot be read in its file", inside(f"grep -c {KEY} {path}").strip() == "0" and first)
    check("the secret: 32 bytes, 0600, away from the storage", inside(f"stat -c '%s %a' {secret}").strip() == "32 600",
          inside(f"stat -c '%s %a' {secret}"))
    key(key=KEY)
    check("never sealed the same way twice", inside(f"od -An -tx1 {path}") != first)
    inside(f"cp {path} /tmp/kept")
    inside(f"printf x | dd of={path} bs=1 seek=40 conv=notrunc 2>/dev/null")
    check("one byte changed: no key", ask_again()["read"] == "")
    inside(f"cp /tmp/kept {path}; mv {secret} /tmp/secret")
    check("a copy of the storage alone: no key", ask_again()["read"] == "")
    inside(f"mv /tmp/secret {secret}")
    check("with the secret back: the key", ask_again()["read"] == KEY)
    inside(f"mv {path} {path}.tmp; head -c 200 /dev/zero > {path}")
    check("a save cut off half-way: the key", ask_again()["read"] == KEY)
    inside(f"rm -f {path}.tmp {secret}; printf '{KEY}\\n' > {path}")
    old = ask_again()
    check("a key that 0.5 saved: read, and sealed on the way", old["read"] == KEY and old["mode"] == "rw-------"
          and inside(f"grep -c {KEY} {path}").strip() == "0" and ask_again()["read"] == KEY, old)
    inside(f"rm -f {path}; printf '{KEY}\\n' > {path}.tmp")
    left = ask_again()
    check("what a cut-off save of 0.5 left: read, sealed and in its place", left["read"] == KEY and left["mode"] == "rw-------"
          and inside(f"cat {path}* | grep -c {KEY}").strip() == "0" and inside(f"ls {path}*").split() == [path], left)
    inside(f"printf '{KEY}\\n' > {path}.tmp")
    check("a stray part beside a good key goes", ask_again()["read"] == KEY and inside(f"ls {path}*").split() == [path])
    inside(f"rm -rf {path} {secret} /var/local/kandleos; : > /var/local/kandleos")
    refused = key(key=KEY)
    check("no place for the secret: not saved at all", refused["ok"] is False and refused["reason"] == "write"
          and refused["read"] == "" and not inside(f"ls {path}* 2>/dev/null").strip(), refused)
    inside("rm -f /var/local/kandleos")
    key(key=KEY)
    key()
    check("removed: neither file is left", not inside(f"ls {path}* {secret}* 2>/dev/null").strip())
    key(key=KEY)


def orphan(what, listener, script, **limits):
    host = Host()
    try:
        host.send("key", key=KEY)
        host.wait("key")
        listener.set(script)
        host.configure(listener.port, **limits)
        host.start()
        time.sleep(0.7)
        check(f"KOReader gone {what}: a child was running", processes() == 2, processes())
        host.send("abandon")
        until = time.time() + 3
        while time.time() < until and processes() != 0:
            time.sleep(0.1)
        check(f"KOReader gone {what}: the child ends at once", processes() == 0, processes())
    finally:
        subprocess.run(["docker", "rm", "-f", NAME], capture_output=True)
        host.process.wait(timeout=30)
    return "".join(host.log)


def main():
    global good12, wrong, selfsigned, expired, old, plain, mute, hangup
    run.fetch(None)
    (WORK / "data/settings").mkdir(parents=True)
    pki = certificates()
    good = Listener(pki, "good")
    good12 = Listener(pki, "good", maximum=ssl.TLSVersion.TLSv1_2)
    wrong, selfsigned, expired = (Listener(pki, name) for name in ("wrong", "self", "expired"))
    old = Listener(pki, "good", maximum=ssl.TLSVersion.TLSv1_1)

    def clear(conn, record):
        record["clear"] = conn.recv(65536)
        conn.sendall(b"HTTP/1.1 200 OK\r\n\r\n")

    plain = Listener(pki, "good", plain=True, raw=clear)
    mute = Listener(pki, "good", raw=lambda conn, record: silent()(conn))
    hangup = Listener(pki, "good", raw=lambda conn, record: conn.recv(10))
    host = Host()
    try:
        keys(host)
        for part in (normal, pieces, errors, stalls, network, cancels, secrets, tools):
            part(host, good)
        trust(host, good)
        host.send("times")
        times = host.wait("times")
        print(f"     longest ask() {times['ask']:.1f} ms, longest turn of the loop {times['task']:.1f} ms")
        check("the screen is never held 50 ms", times["ask"] < 50 and times["task"] < 50, times)
    except Exception:
        failures.append("the test stopped")
        raise
    finally:
        log = "".join(host.log)
        subprocess.run(["docker", "rm", "-f", NAME], capture_output=True)
        host.process.wait(timeout=30)
        log += orphan("in mid-answer", good, silent())
        log += orphan("in the handshake", mute, None)
        log += orphan("in the retry wait", good, status(529, "overloaded_error", "Retry-After: 4\r\n"))
        check("key, words and answer never in the log", not any(s in log for s in (KEY, PASSAGE, SECRET_ANSWER)))
        check("no Lua error in the log", "stack traceback" not in log and "error in subprocess" not in log)
        if failures:
            print(log[-4000:])
        shutil.rmtree(WORK, ignore_errors=True)
    print(f"{len(failures)} failed")
    sys.exit(1 if failures else 0)


if __name__ == "__main__":
    main()
