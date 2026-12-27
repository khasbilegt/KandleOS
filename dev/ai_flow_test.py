#!/usr/bin/env python3
"""The AI actions with the real parts together: the app in the emulator over a real book (dev/ai_flow_host.lua),
keys sealed by the key page's own script and sent to the real server, and kandle/ai asking a TLS stand-in for
the service on this computer's loopback. Nothing is sent anywhere else: in the container the service's real
name leads nowhere. Needs node or osascript, and the fixtures."""
import http.client, json, os, re, shutil, socket, subprocess, sys, time, uuid
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
sys.dont_write_bytecode = True
import run
import ai_test as service
import receive_test as phone_

ID = uuid.uuid4().hex[:8]
NAME = "kandle-aiflow-" + ID
WORK = run.DEV / "runs" / f"aiflow-{ID}"
OUT = run.DEV / "shots/ai_flow_test"
PORT = 8780    # the first of receive.lua's ports, free in a new container
KEYS = {step: "sk-test-" + uuid.uuid4().hex for step in ("first", "second", "third")}
Q1, Q2, Q3, Q4, Q5 = ("question" + uuid.uuid4().hex[:8] for _ in range(5))
ANSWERS = {step: f"answer{uuid.uuid4().hex[:8]} for {step}."
           for step in ("first", "translate", "ask", "more", "second", "book", "web", "pdf")}
QUERY = {"book": "Queequeg", "pdf": "tide tables"}
SOURCES = [("Right whale", "https://en.wikipedia.org/wiki/Right_whale"),
           ("Copepod", "https://en.wikipedia.org/wiki/Copepod")]
failures, secrets = [], []


def check(what, ok, detail=""):
    print(("ok   " if ok else "FAIL ") + what + (f"  [{detail}]" if detail != "" and not ok else ""), flush=True)
    if not ok:
        failures.append(what)


def running():
    found = subprocess.run(["docker", "inspect", "-f", "{{.State.Running}}", NAME], capture_output=True, text=True)
    return found.stdout.strip() == "true"


def wait(predicate, seconds=90):
    end = time.time() + seconds
    while time.time() < end:
        value = predicate()
        if value:
            return value
        time.sleep(0.1)
    return None


def hear(name):
    """Waits for the app's side, and gives up as soon as it has."""
    assert wait(lambda: (OUT / name).exists() or not running()) and (OUT / name).exists(), f"the app never said {name}"
    return json.loads((OUT / name).read_text() or "{}")


def say(name, text=""):
    (OUT / (name + ".tmp")).write_text(text)
    (OUT / (name + ".tmp")).rename(OUT / name)


def answer(step):
    return service.stream(service.START, service.delta(ANSWERS[step]), service.end())


def readers():
    """KOReader and whatever it has forked."""
    found = subprocess.run(["docker", "exec", NAME, "/bin/sh", "-c",
                            "for p in /proc/[0-9]*; do case $(readlink $p/exe) in */luajit) echo $p;; esac; done"],
                           capture_output=True, text=True).stdout
    return len(found.split())


def send_key(step, port):
    """As the phone: the page from the server, sealed by its own script, and posted."""
    info = hear("info-" + step)
    url, secret = info["url"].split("#")
    home = "/" + url.rsplit("/", 1)[1]
    secrets.append(secret)
    c = http.client.HTTPConnection("127.0.0.1", port, timeout=30)
    c.request("GET", home, headers={"Host": info["address"]})
    page = c.getresponse().read().decode()
    script = lambda html: re.search(r"<script>(.*)</script>", html, re.S).group(1)
    check(f"{step} key: the page is served", script(page) == script((run.PLUGIN / "web/key.html").read_text()))
    sent = phone_.browser([{"key": KEYS[step], "hash": "#" + secret, "random": list(os.urandom(16))}])[0]
    check(f"{step} key: it leaves the phone sealed", sent["body"].startswith("sealed=") and KEYS[step] not in sent["body"])
    c = http.client.HTTPConnection("127.0.0.1", port, timeout=30)
    c.request("POST", home + "/key", sent["body"], {"Host": info["address"], "Origin": "http://" + info["address"]})
    reply = c.getresponse()
    said = (reply.status, reply.read().decode())
    check(f"{step} key: saved", said == (200, "Saved"), said)
    say("sent-" + step)


class Turn:
    """One step of the app's side that asks: the server is told what to say, then the request is read."""

    def __init__(self, server, step, *script):
        hear("want-" + step)
        self.server, self.step = server, step
        server.set(*(script or (answer(step),)))
        say("go-" + step)

    def request(self):
        record = self.server.seen[0]
        head, _, body = record["request"].partition(b"\r\n\r\n")
        headers = dict(line.split(": ", 1) for line in head.decode().split("\r\n")[1:])
        return headers, json.loads(body)

    def answered(self, what, key, language, roles=("user",)):
        got = hear("got-" + self.step)
        check(f"{what}: the sheet shows what the server said", got["text"] == ANSWERS[self.step], got)
        headers, body = self.request()
        first = body["messages"][0]["content"]
        check(f"{what}: one request, with the saved key", len(self.server.seen) == 1 and headers["x-api-key"] == key)
        check(f"{what}: the words, the sentences around them, the title and the author",
              all(re.search(rf"<{tag}>\s*[^<]*{word}", first) for tag, word in
                  (("selection", "insular Tahiti"), ("before", r"\w"), ("after", r"\w"), ("title", "Moby"),
                   ("author", "Melville"))), first[:300])
        check(f"{what}: in {language}", language in body["system"], body["system"][-200:])
        check(f"{what}: the turns", [m["role"] for m in body["messages"]] == list(roles),
              [m["role"] for m in body["messages"]])
        return body


def bodies(server):
    return [json.loads(r["request"].partition(b"\r\n\r\n")[2]) for r in server.seen]


def flat(text):
    return re.sub(r"[\s\u00ad]+", "", text)


def strings(value):
    if isinstance(value, str):
        yield value
    elif isinstance(value, dict):
        for item in value.values():
            yield from strings(item)
    elif isinstance(value, list):
        for item in value:
            yield from strings(item)


def book_texts(body):
    """What a request quotes from the book around the selection and from its search."""
    found = []
    for message in body["messages"]:
        content = message["content"]
        if isinstance(content, str):
            found += [m[1] for m in re.findall(r"<(before|selection|after)>(.*?)</\1>", content, re.S)]
        elif message["role"] == "user":
            for result in content:
                if result.get("type") == "tool_result" and isinstance(result.get("content"), list):
                    found += [part["text"] for block in result["content"] if block["type"] == "search_result"
                              for part in block["content"]]
    return found


def nothing_beyond(what, server, book):
    """Nothing of any request body lies after what was on the screen."""
    read, unread = (flat((OUT / f"{side}-{book}").read_text()) for side in ("read", "unread"))
    sent = bodies(server)
    quoted = [t for body in sent for t in book_texts(body)]
    strange = [t for t in quoted if flat(t.replace("\u2039/", "</")) not in read]
    check(f"{what}: all {len(quoted)} pieces of the book in {len(sent)} requests were read", quoted and not strange,
          strange[:2])
    # And no run of unread text anywhere in a body, whatever the field.
    chunks = {unread[i:i + 40] for i in range(0, max(1, len(unread) - 40), 8)}
    chunks = [c for c in chunks if c and c not in read]
    everything = [flat(s) for body in sent for s in strings(body)]
    leaked = [c for c in chunks if any(c in s for s in everything)]
    check(f"{what}: no unread text in any request body ({len(chunks)} samples)", chunks and not leaked, leaked[:2])


def search_then_cite(server, step):
    """Asks for a search of the book, then answers citing the first two places it was given."""
    ask = service.asks(service.book_call("call-" + step, QUERY[step]))

    def answer_(conn):
        results = bodies(server)[-1]["messages"][-1]["content"]
        cites = [service.from_book(block["source"]) for r in results if isinstance(r.get("content"), list)
                 for block in r["content"] if block["type"] == "search_result"][:2]
        service.turn(service.said(ANSWERS[step], *cites))(conn)

    return ask, answer_


def searched(server, step, book):
    got = hear("got-" + step)
    check(f"{step}: the sheet shows what the server said", got["text"] == ANSWERS[step], got)
    sent = bodies(server)
    check(f"{step}: two requests, the book's search offered alone",
          len(sent) == 2 and [t.get("name") for t in sent[0]["tools"]] == ["search_book"],
          (len(sent), sent[0].get("tools")))
    results = sent[-1]["messages"][-1]["content"]
    blocks = results[0]["content"] if isinstance(results[0].get("content"), list) else []
    check(f"{step}: the search in the child answered with {len(blocks)} of the book's places",
          len(results) == 1 and not results[0].get("is_error") and len(blocks) >= (2 if step == "book" else 1)
          and all(b["type"] == "search_result" for b in blocks)
          and all(QUERY[step].lower() in b["content"][0]["text"].replace("\n", " ").lower() for b in blocks),
          results)
    nothing_beyond(step, server, book)


def app(server, port):
    Turn(server, "first", answer("first"))
    send_key("first", port)
    step = Turn.__new__(Turn)
    step.server, step.step = server, "first"
    step.answered("Explain, asked by itself after the key", KEYS["first"], "Answer in English")

    Turn(server, "translate").answered("Translate", KEYS["first"], "into Mongolian")

    body = Turn(server, "ask").answered("Ask", KEYS["first"], "Answer in English")
    check("Ask: the question last", body["messages"][-1]["content"].endswith(Q1))
    body = Turn(server, "more").answered("Ask more", KEYS["first"], "Answer in English", ("user", "assistant", "user"))
    check("Ask more: the earlier question and answer go with it",
          body["messages"][0]["content"].endswith(Q1) and body["messages"][1]["content"] == ANSWERS["ask"]
          and body["messages"][2]["content"] == Q2, body["messages"])

    Turn(server, "cancel", service.silent())
    check("cancel: the request arrived", wait(lambda: server.seen and server.seen[0]["request"], 20))
    check("cancel: asked by a child", wait(lambda: readers() == 2, 10), readers())
    say("asked-cancel")
    hear("cancelled")
    check("cancel: the connection is closed", server.seen[0]["done"].wait(5))
    check("cancel: no process left", wait(lambda: readers() == 1, 10), readers())
    say("checked-cancel")

    turn = Turn(server, "refused", service.status(401, "authentication_error"))
    hear("want-second")
    check("wrong key: asked once", len(turn.server.seen) == 1 and turn.request()[0]["x-api-key"] == KEYS["first"])
    Turn(server, "second")
    send_key("second", port)
    step.step = "second"
    step.answered("after Change key, asked again", KEYS["second"], "Answer in English")
    Turn(server, "book", *search_then_cite(server, "book"))
    searched(server, "book", "book")

    Turn(server, "web", service.turn(
        service.web_call("s1", "what right whales eat"), service.web_result("s1", *SOURCES),
        service.said(ANSWERS["web"], *[service.from_web(url, title) for title, url in SOURCES])))
    got = hear("got-web")
    check("web: the sheet shows what the server said", got["text"] == ANSWERS["web"], got)
    check("web: one request, with both searches offered",
          len(server.seen) == 1 and [t["name"] for t in bodies(server)[0]["tools"]] == ["search_book", "web_search"],
          bodies(server)[0].get("tools"))
    nothing_beyond("web", server, "book")

    Turn(server, "pdf", *search_then_cite(server, "pdf"))
    searched(server, "pdf", "pdf")

    hear("off")
    check("switched off: nothing sent", len(server.seen) == 2, len(server.seen))
    say("checked-off")

    send_key("third", port)
    hear("done")
    listing = subprocess.run(["docker", "exec", NAME, "/bin/sh", "-c",
                              "cat /proc/[0-9]*/cmdline /proc/[0-9]*/environ 2>/dev/null | tr '\\0' '\\n'; "
                              "grep -r -a -h -e sk-test- -e question -e answer -e Queeque[g] /tmp /var/tmp 2>/dev/null"],
                             capture_output=True, text=True, errors="replace").stdout
    found = [s for s in (*KEYS.values(), Q1, Q2, Q3, Q4, Q5, *ANSWERS.values(), "Queequeg") if s in listing]
    check("no key, question, search word or answer in an argument, the environment or a temporary file", not found,
          [listing[max(0, listing.find(s) - 80):listing.find(s) + 80] for s in found][:2])
    say("checked-done")


def leaks(log):
    """After the app is gone: its log and every file it could write."""
    held = {}
    for file in WORK.rglob("*"):
        if file.is_file() and not file.is_symlink() and file.stat().st_size < 8 << 20:
            data = file.read_bytes()
            for what in (*KEYS.values(), Q1, Q2, Q3, Q4, Q5, *ANSWERS.values(), *secrets):
                if what.encode() in data:
                    held.setdefault(what, []).append(str(file.relative_to(WORK)))
    check("no key or QR secret in any file", not any(s in held for s in (*KEYS.values(), *secrets)), held)
    noted = {Q2, ANSWERS["more"]}    # Save note
    check("the saved note is in the book's own data", all(s in held for s in noted), held)
    check("no other question or answer is kept",
          set(held) == noted and all(".sdr/" in f for files in held.values() for f in files), held)
    private = (*KEYS.values(), Q1, Q2, Q3, Q4, Q5, *ANSWERS.values(), *secrets, "insular Tahiti", "Queequeg",
               SOURCES[0][1])
    check("nothing private in the log", not any(s in log for s in private))
    check("no Lua error in the log", "stack traceback" not in log and "error in subprocess" not in log)


def main():
    run.fetch(None)
    if not (run.FIXTURES / "moby.epub").exists():
        sys.exit("no fixtures, run: dev/run.py fixtures")
    if not phone_.ENGINES:
        sys.exit("needs node or osascript to run the key page")
    shutil.rmtree(OUT, ignore_errors=True)
    OUT.mkdir(parents=True)
    home, config = run.make_home(WORK, "moby fieldnotes", "paper", True, {})
    service.WORK = phone_.WORK = WORK
    pki = service.certificates()
    shutil.copy(pki / "ca.pem", OUT / "ca.pem")
    server = service.Listener(pki, "good")
    shutil.rmtree(pki)
    say("port", str(server.port))
    say("questions", "".join(q + "\n" for q in (Q1, Q2, Q3, Q4, Q5)))
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        port = s.getsockname()[1]
    mounts = [(config, "/app", "rw"), (home, "/root", "rw"), (OUT, "/out", "rw"), (run.ROOT / "dev", "/dev-kandle", "ro"),
              (run.ROOT / "dev/ai_flow_host.lua", "/scenario.lua", "ro"),
              (run.PLUGIN, "/app/plugins/kandleos.koplugin", "ro"), (run.RUNTIME, "/ko", "ro")]
    env = {"HOME": "/root", "SDL_VIDEO_DRIVER": "offscreen", "EMULATE_READER_W": "1236", "EMULATE_READER_H": "1648",
           "EMULATE_READER_DPI": "300", "KANDLE_SCENARIO": "/scenario.lua"}
    command = ["docker", "run", "-d", "--pull=never", "--platform", "linux/arm64", "--name", NAME, "--user", "0",
               "--add-host", "api.test:host-gateway", "--add-host", "api.anthropic.com:127.0.0.1",
               "-p", f"127.0.0.1:{port}:{PORT}", "--entrypoint", "timeout"]
    for source, target, mode in mounts:
        command += ["-v", f"{source}:{target}:{mode}"]
    for key, value in env.items():
        command += ["-e", f"{key}={value}"]
    command += [run.image(), "420", "/bin/sh", "-c", "cd /app && LC_ALL=en_US.UTF-8 ./reader.lua"]
    log = ""
    try:
        subprocess.run(command, check=True, capture_output=True)
        app(server, port)
        wait(lambda: not running())
    except Exception as error:
        check("the test ran to its end", False, repr(error))
    finally:
        logs = subprocess.run(["docker", "logs", NAME], capture_output=True, text=True, errors="replace")
        log = logs.stdout + logs.stderr
        (OUT / "koreader.log").write_text(log)
        subprocess.run(["docker", "rm", "-f", NAME], capture_output=True)
    status = (OUT / "result.txt").read_text().strip() if (OUT / "result.txt").exists() else "no result"
    check("the app's side passes", status == "ok", status)
    for file in OUT.iterdir():    # what the halves told each other holds QR secrets, questions and answers
        if file.suffix not in (".png", ".log", ".txt"):
            file.unlink()
    leaks(log)
    shutil.rmtree(WORK, ignore_errors=True)
    if failures:
        print("\n".join(log.splitlines()[-30:]))
    print(f"{len(failures)} failed")
    print("out:", OUT)
    sys.exit(1 if failures else 0)


if __name__ == "__main__":
    main()
