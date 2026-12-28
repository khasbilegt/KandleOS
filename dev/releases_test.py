#!/usr/bin/env python3
"""Updates from GitHub from end to end: the real Software update and What's new screens in the emulator, and a
TLS stand-in for GitHub on this computer's loopback that lists releases, sends downloads on to another address
as GitHub does, and gets things wrong when told to. Packages, slots and the app's side are update_test.py's.
Shots and the log land in .dev/shots/releases_test/."""
import http.server, json, shutil, ssl, sys, threading, time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
sys.dont_write_bytecode = True
import ai_test, run
import update_test as base
from update_test import NEW, SLOTS, WORK, check, tree, whole

base.OUT = OUT = run.DEV / "shots/releases_test"
NOTES = """- A new candle on the lockscreen, and new icons everywhere.
- New versions come from GitHub over Wi-Fi.
- The AI key is stored **encrypted**. A computer that reads the Kindle's storage cannot open it, and neither
  can somebody who finds it.

See [the documentation](https://example.org/) for `more`."""


class GitHub:
    """`mode`: what goes wrong. `seen`: the paths asked for."""

    def __init__(self, pki, cert, made=None):
        hub = self
        self.mode, self.seen, self.files = None, [], {}

        class Handler(http.server.BaseHTTPRequestHandler):
            protocol_version = "HTTP/1.1"

            def log_message(self, *_args):
                pass

            def reply(self, status, body=b"", **headers):
                self.send_response(status)
                for name, value in headers.items():
                    self.send_header(name.replace("_", "-"), value)
                self.send_header("content-length", str(len(body)))
                self.end_headers()
                self.wfile.write(body)

            def do_GET(self):
                hub.seen.append((self.path, dict(self.headers)))
                name = self.path.rsplit("/", 1)[1]
                if self.path.startswith("/releases"):
                    if hub.mode == "down":
                        return self.reply(503, b"no")
                    if hub.mode == "odd":
                        return self.reply(200, b"<html>hello</html>")
                    return self.reply(200, json.dumps(hub.releases()).encode())
                if self.path.startswith("/download/"):
                    where = "https://elsewhere.test/" if hub.mode == "elsewhere" else hub.url("/files/")
                    return self.reply(302, location=where + name + "?token=a%2Fb&x=1")
                data = hub.files[name.split("?")[0]].read_bytes()
                if hub.mode == "short":
                    return self.reply(200, data[:-1000])
                self.send_response(200)
                self.send_header("content-length", str(len(data)))
                self.end_headers()
                try:
                    if hub.mode in ("cut", "slow"):
                        self.wfile.write(data[:len(data) // 2])
                        self.wfile.flush()
                        if hub.mode == "slow":
                            time.sleep(8)
                        self.close_connection = True
                        return
                    self.wfile.write(data)
                except OSError:
                    pass    # the Kindle left

        context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        context.load_cert_chain(pki / f"{cert}.pem", pki / f"{cert}.key")
        self.server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Handler)
        self.server.daemon_threads = True
        self.server.handle_error = lambda *_args: None    # a refused certificate ends the handshake
        self.server.socket = context.wrap_socket(self.server.socket, server_side=True)
        self.port = self.server.server_address[1]
        threading.Thread(target=self.server.serve_forever, daemon=True).start()

    def url(self, path):
        return f"https://api.test:{self.port}{path}"

    def offer(self, update, full=None):
        """The release on offer: file paths. The names are GitHub's, whatever the files are called here."""
        version, build = NEW
        self.files = {f"kandleos-{version}-{build}.kandle": update}
        if full:
            self.files[f"kandleos-{version}-{build}-full.kandle"] = full

    def releases(self):
        assets = [{"name": name, "size": file.stat().st_size, "browser_download_url": self.url("/download/" + name)}
                  for name, file in self.files.items()]
        assets.append({"name": "kandleos.zip", "size": 5, "browser_download_url": self.url("/download/kandleos.zip")})
        good = {"draft": False, "prerelease": False, "published_at": "2026-12-28T10:00:00Z", "body": NOTES,
                "name": None, "assets": assets}
        early = {**good, "prerelease": True, "assets": [{**assets[0], "name": f"kandleos-9.9.9-{NEW[1] + 999}.kandle"}]}
        return [early, good, {**good, "assets": []}]


def screens(app, hub, wrong, made):
    slot = SLOTS / "main"
    configure = ("require('kandle/releases').configure{ url = '%s', cafile = '/out/ca.pem', "
                 "hosts = { ['api.test:%d'] = true } }")
    app.do("T.route = 'software_update'; T.router = require('kandle/router'); T.releases = require('kandle/releases') "
           "require('kandle/update').configure{ slot = '/slots/main/a', state = '/slots/main/state' } "
           "T.dir = '/slots/main' " + configure % (hub.url("/releases?per_page=30"), hub.port))
    quiet = ("T.quiet = function(what) T.wait_for(what .. ': no process', 10, function() return #T.children() == 0 end) "
             "h.assert(not require('pluginshare').pause_auto_suspend, what .. ': still kept awake') "
             "h.assert(not T.net.on, what .. ': Wi-Fi left on') "
             "h.assert(not require('libs/libkoreader-lfs').attributes(T.dir .. '/b.new'), what .. ': half a slot') "
             "h.assert(not require('libs/libkoreader-lfs').attributes(require('datastorage'):getDataDir() "
             ".. '/kandleos-update-inbox/update.kandle'), what .. ': package left') end ")
    app.do(quiet)

    def view(what="home", seconds=30):
        return app.do(f"T.wait_for('{what}', {seconds}, function() return T.view() == '{what}' end) "
                      "return tostring(T.screen().reason)")

    # Nothing looked for yet, then each way it can fail, then the list.
    app.do("T.router.open('software_update') h.wait(0.5) h.assert(T.view() == 'home', T.view()) h.shot('1-home') "
           "h.assert(h.find('look') and not h.find('download') and not T.net.on and T.releases.due())")
    hub.offer(made["good"], made["full"])
    for what, mode, words, tapped in (("GitHub is down", "down", "no usable answer", "look"),
                                      ("not a list", "odd", "no usable answer", "retry")):
        hub.mode = mode
        app.do(f"h.tap('{tapped}') h.wait(0.2)")
        said = view("failed")
        check(f"{what}: said so", words in said, said)
        app.do(f"T.quiet('{what}')")
    app.do("h.shot('2-failed') " + configure % (wrong.url("/releases"), wrong.port) + " h.tap('retry') h.wait(0.2)")
    said = view("failed")
    check("another server's certificate: nothing is asked of it", "not safe" in said and not wrong.seen, (said, wrong.seen))
    check("a failed look leaves it due", app.do("return tostring(T.releases.due())") == "true")
    hub.mode = None
    app.do(configure % (hub.url("/releases?per_page=30"), hub.port) + " h.tap('retry')")
    view("home")
    app.do("h.shot('3-found') T.quiet('looked')")
    found = app.do("local r = T.releases.newer() return r.version .. ' ' .. r.build .. ' ' .. #r.notes .. ' ' "
                   ".. tostring(T.releases.due()) .. ' ' .. r.notes[3].text")
    check("the release, not the early one, with its notes as plain text",
          found.startswith(f"{NEW[0]} {NEW[1]} 4 false The AI key is stored encrypted. A computer") and
          "neither can somebody" in found, found)
    asked = hub.seen[-1][1]
    check("GitHub hears no more than it needs",
          {k.lower() for k in asked} == {"host", "user-agent", "accept", "accept-encoding", "connection"}
          and asked.get("user-agent") == "KandleOS", asked)

    # What's new, from the package's own list and GitHub's.
    app.do("h.tap('whats_new') h.wait(0.5) local s = T.router.current() h.assert(s.kandle_screen == 'whats_new' and "
           "s.count > 1, h.stack()) h.shot('4-news') s:onPage(1) h.wait(0.3) h.shot('5-news-2') h.assert(s.page == 2) "
           "s:onPage(99) h.assert(s.page == 2) h.tap('back') h.wait(0.5) h.assert(T.view() == 'home', h.stack())")
    app.do("h.tap('daily') h.wait(0.3) h.assert(not T.releases.daily() and not T.releases.due()) h.shot('6-daily-off') "
           "h.tap('daily') h.wait(0.3) h.assert(T.releases.daily())")
    app.do("T.leave() T.router.tab('settings') h.idle() h.shot('7-settings') T.router.open('software_update') h.wait(0.5) "
           "h.assert(T.view() == 'home' and h.find('download') and not T.net.on)")

    # The daily look: silent, only with Wi-Fi on already and only when it is due.
    count = len(hub.seen)
    app.do("local UIManager = require('ui/uimanager') local real = UIManager.scheduleIn "
           "UIManager.scheduleIn = function(_, _, f) T.daily = f end "
           "local ok, err = pcall(dofile, require('kandle/env').root .. '/features/update_check.lua') "
           "UIManager.scheduleIn = real h.assert(ok, err) "
           "T.check = function() UIManager.scheduleIn = function(self, s, f) if s < 60 then return real(self, s, f) end end "
           "local ok, err = pcall(T.daily) UIManager.scheduleIn = real h.assert(ok, err) h.wait(1.5) end "
           "local radio = require('kandle/wifi') T.available = radio.available "
           "radio.available = function() return true end "
           "T.net.on = true T.check()")
    check("the daily look: not when it is not due", len(hub.seen) == count)
    app.do("T.releases.looked = function() return os.time() - 90000 end T.net.on = false T.check()")
    check("the daily look: never turns Wi-Fi on", len(hub.seen) == count)
    app.do("h.assert(not T.net.on) T.net.on = true T.check() T.check()")
    check("the daily look: once when due", len(hub.seen) == count + 1, len(hub.seen) - count)
    app.do("T.net.on = false require('kandle/wifi').available = T.available")

    # Downloads that go wrong. Nothing is written, and the running slot is only read.
    before = tree(slot / "a")
    for mode, words, tapped in (("elsewhere", "no usable answer", "download"), ("short", "download stopped", "retry"),
                                ("cut", "download stopped", "retry")):
        hub.mode = mode
        app.do(f"h.tap('{tapped}') h.wait(0.2)")
        said = view("failed")
        check(f"download, {mode}: said so", words in said and not (slot / "b").exists(), said)
        app.do(f"T.quiet('{mode}')")
    hub.mode = None
    for name, words in (("stranger", "could not be trusted"), ("file byte", "damaged"), ("old", "newer one")):
        hub.offer(made[name])
        app.do("h.tap('back') h.wait(0.3) T.router.open('software_update') h.wait(0.3) h.tap('download') h.wait(0.2)")
        said = view("failed")
        check(f"download, {name}: refused", words in said and not (slot / "b").exists(), said)
        app.do(f"T.quiet('{name}')")

    def again(*files):
        hub.offer(*files)
        app.do("if T.screen() then T.leave() end T.router.open('software_update') h.wait(0.3)")

    # Between the look and the tap it was withdrawn, came back, and was followed by another one.
    again(made["good"])
    hub.files, files = {}, hub.files
    app.do("h.tap('download') h.wait(0.2) T.wait_for('home', 10, function() return T.view() == 'home' end) "
           "h.wait(0.3) h.assert(h.find('look') and not h.find('download')) T.quiet('withdrawn')")
    hub.files = files
    app.do("h.tap('look') h.wait(0.2)")
    view("home")
    hub.files = {f"kandleos-0.9.0-{NEW[1] + 7}.kandle": made["good"]}
    app.do("h.tap('download') h.wait(0.2) T.wait_for('home', 10, function() return T.view() == 'home' end) "
           "h.wait(0.3) h.assert(h.find('download') and T.releases.newer().version == '0.9.0') T.quiet('another')")
    check("only what was shown is downloaded", not (slot / "b").exists())
    hub.files = files
    app.do("T.releases.look(function() end) h.wait(1.5)")

    # Leaving and sleep while it downloads.
    hub.mode = "slow"
    for what, leave in (("left", "T.leave()"), ("asleep", "h.suspend() h.resume() h.wait(0.5) h.assert(not T.screen(), h.stack())")):
        again(made["full"])
        app.do("h.tap('download') T.wait_for('half', 20, function() local s = require('kandle/update').state() "
               f"return s.phase == 'downloading' and s.percent > 30 end) h.shot('8-{what}') {leave} T.quiet('{what}')")
        check(f"{what} while downloading", not (slot / "b").exists())
    hub.mode = None

    # An engine that is not the one the small package was made from: the full one is fetched by itself.
    engine = slot / "a/koreader/reader.lua"
    was = engine.read_bytes()
    engine.write_bytes(was[:-1] + bytes([was[-1] ^ 1]))
    again(made["good"])
    app.do("h.tap('download') h.wait(0.2)")
    said = view("failed", 90)
    check("another engine, no full package: said so", "full update" in said, said)
    again(made["good"], made["full"])
    hub.seen.clear()
    app.do("h.tap('download') h.wait(0.2)")
    view("ready", 120)
    asked = [path.split("?")[0].rsplit("/", 1)[1] for path, _ in hub.seen if path.startswith("/files/")]
    check("another engine: the small package, then the full one", asked == list(hub.files), asked)
    whole("full package", slot / "b", made["full"])
    engine.write_bytes(was)
    shutil.rmtree(slot / "b")

    again(made["good"], made["full"])
    hub.seen.clear()
    app.do("h.tap('download') h.wait(0.2)")
    view("ready", 120)
    app.do("h.shot('9-ready') T.quiet('ready') h.assert(not h.find('send_another'))")
    whole("the update", slot / "b", made["good"])
    check("the same engine: the small package alone", len([1 for p, _ in hub.seen if p.startswith("/files/")]) == 1)
    check("the running slot was only read", tree(slot / "a") == before)
    app.do("h.tap('later') h.wait(0.3) T.router.open('software_update') h.wait(0.3) h.assert(T.view() == 'ready')")
    app.start("restart")
    app.answer()


def main():
    begun = time.time()
    run.fetch(None)
    shutil.rmtree(OUT, ignore_errors=True)
    OUT.mkdir(parents=True)
    WORK.mkdir(parents=True, exist_ok=True)
    try:
        ai_test.WORK = WORK
        pki = ai_test.certificates()
        shutil.copy(pki / "ca.pem", OUT / "ca.pem")
        hub, wrong = GitHub(pki, "good"), GitHub(pki, "wrong")
        made = base.make_packages()
        base.emulator(lambda app: screens(app, hub, wrong, made), ["--add-host", "api.test:host-gateway"])
        log = (OUT / "koreader.log").read_text()
        check("no Lua error in the log", "stack traceback" not in log and "error in subprocess" not in log)
    finally:
        shutil.rmtree(WORK, ignore_errors=True)
    print(f"{len(base.failures)} failed in {time.time() - begun:.0f} s")
    print("out:", OUT)
    sys.exit(1 if base.failures else 0)


if __name__ == "__main__":
    main()
