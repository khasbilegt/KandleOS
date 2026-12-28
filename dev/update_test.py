#!/usr/bin/env python3
"""Software update from end to end. A temporary key and a temporary slot layout with a whole release; the real
Software update screen in the emulator (only Wi-Fi is stood in for); this computer sends packages with
dev/release.py; then system/'s hook and session.sh start the slots that came out, as dev/system_test.py does
(the Kindle's engine cannot run here, so a fake reader stands in for reader.lua in that last part).

Also prints how long checking and copying a release took and what the child used: emulator figures, on a
folder of this computer, not a Kindle's. Shots and the log land in .dev/shots/update_test/."""
import hashlib, os, shutil, socket, subprocess, sys, time, uuid
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
sys.dont_write_bytecode = True
import package, release, run, system_test

ID = uuid.uuid4().hex[:8]
NAME = "kandle-update-" + ID
WORK = run.DEV / "runs" / f"update-{ID}"
SLOTS = WORK / "slots"    # /slots in the container: one folder per layout, each with a/, b/ and state/
OUT = run.DEV / "shots/update_test"
OLD, NEW = ("0.1.0", 1900000000), ("0.2.0", 1900000100)
failures = []

# The Lua side: it runs what this file sends, one piece at a time. The test key goes in the only way there
# is, from Lua in the running process.
HOST = r'''
-- books: empty
return {
    run = function(h)
        local ffi = require("ffi")
        local lfs = require("libs/libkoreader-lfs")
        local NetworkMgr = require("ui/network/manager")
        local net = { on = false }
        NetworkMgr.isWifiOn = function() return net.on end
        NetworkMgr.isConnected = function() return net.on end
        NetworkMgr.restoreWifiAsync = function() net.on = true end
        NetworkMgr.disableWifi = function() net.on = false end
        local router = require("kandle/router")
        local update = require("kandle/update")
        local receive = require("kandle/receive")
        package.loaded["kandle/update_key"] = dofile("/keys/update_key.lua")
        ffi.cdef("int getpid(void); int setenv(const char *, const char *, int);")
        local T = { net = net, port = tonumber(os.getenv("PORT")), route = "update_computer" }
        local start = receive.start
        receive.start = function(o)
            o.ip, o.port, o.reserve = "127.0.0.1", T.port, T.reserve
            return start(o)
        end

        function T.screen() local s = router.current(); return s and s.kandle_screen == T.route and s or nil end
        function T.view() return T.screen() and T.screen().view end
        function T.wait_for(what, seconds, fn)
            for _ = 1, seconds * 50 do
                local v = fn()
                if v then return v end
                h.wait(0.02)
            end
            local s = T.screen()
            error("waited in vain: " .. what .. " (" .. tostring(s and s.view) .. " " .. tostring(s and s.reason) .. ")")
        end
        local function field(path, name)
            local f = io.open(path, "r")
            if not f then return end
            local text = f:read("*a") or ""
            f:close()
            return tonumber(text:match(name .. ":%s*(%d+)"))
        end
        function T.children()
            local out, me = {}, ffi.C.getpid()
            for entry in lfs.dir("/proc") do
                if entry:match("^%d+$") and field("/proc/" .. entry .. "/status", "PPid") == me then
                    out[#out + 1] = tonumber(entry)
                end
            end
            return out
        end
        function T.listening()
            local hex = (":%04X "):format(T.port)
            for line in io.lines("/proc/net/tcp") do
                if line:find(hex .. "%x+:%x+ 0A ") then return true end
            end
            return false
        end
        --- The screen with a fresh server, on the layout in `dir`: "address code url".
        function T.open(dir)
            update.configure{ slot = dir .. "/a", state = dir .. "/state" }
            T.dir = dir
            router.open(T.route)
            T.wait_for("waiting", 15, function() return T.view() == "waiting" end)
            T.server = T.children()[1]
            h.assert(T.server and T.listening(), "no server")
            local s = T.screen().server
            return s.address .. " " .. s.code .. " " .. s.url
        end
        function T.outcome(seconds)
            T.wait_for("an end", seconds or 120, function() return T.view() == "failed" or T.view() == "ready" end)
            return T.view() .. " " .. tostring(T.screen().reason or "")
        end
        function T.leave()
            -- A screen just redrawn has no places yet.
            T.wait_for("the Back key", 5, function() return h.find("back") end)
            h.tap("back")
            h.wait(0.5)
            h.assert(not T.screen(), "did not leave: " .. h.stack())
        end
        --- Nothing runs, nothing is left open and nothing half made. `keeps`: the other slot may be there.
        function T.quiet(what)
            T.wait_for(what .. ": no process", 10, function() return #T.children() == 0 end)
            h.assert(not T.listening(), what .. ": port open")
            h.assert(not require("pluginshare").pause_auto_suspend, what .. ": still kept awake")
            h.assert(not net.on, what .. ": Wi-Fi left on")
            h.assert(not lfs.attributes(T.dir .. "/b.new"), what .. ": half a slot left")
            local inbox = require("datastorage"):getDataDir() .. "/kandleos-update-inbox"
            if lfs.attributes(inbox) then
                for entry in lfs.dir(inbox) do
                    h.assert(entry == "." or entry == "..", what .. ": left in the inbox: " .. entry)
                end
            end
        end
        --- Watches the child that checks and copies, from the upload's end to its own.
        function T.measure()
            local socket = require("socket")
            local pid = T.wait_for("the child", 90, function()
                for _, p in ipairs(T.children()) do
                    if p ~= T.server then return p end
                end
            end)
            local began, writing, peak, own = socket.gettime(), nil, 0, 0
            local parent = field("/proc/" .. ffi.C.getpid() .. "/status", "VmRSS")
            while true do
                local hwm = field("/proc/" .. pid .. "/status", "VmHWM")
                if not hwm then break end
                peak = math.max(peak, hwm)
                own = math.max(own, field("/proc/" .. pid .. "/smaps_rollup", "Private_Dirty") or 0)
                if not writing and lfs.attributes(T.dir .. "/b.new") then writing = socket.gettime() end
                h.wait(0.02)
            end
            local done = socket.gettime()
            writing = writing or done
            return ("%.1f %.1f %.0f %.0f %.0f"):format(writing - began, done - writing, peak / 1024, own / 1024, parent / 1024)
        end

        ffi.C.setenv("KANDLEOS_SUPERVISED", "1", 1)
        h.idle(40)
        local function answer(n, text)
            local f = assert(io.open(h.out .. "/ans.tmp", "w"))
            f:write(text)
            f:close()
            os.rename(h.out .. "/ans.tmp", h.out .. "/ans" .. n)
        end
        local n = 1
        while true do
            local path = h.out .. "/cmd" .. n
            T.wait_for("command " .. n, 600, function() return lfs.attributes(path) end)
            local f = assert(io.open(path))
            local code = f:read("*a")
            f:close()
            if code == "restart" then
                answer(n, "ok ")
                return h.quits(function() h.tap("restart_now") end)
            end
            local chunk = assert(loadstring("local h, T = ...\n" .. code, "cmd" .. n))
            local ok, result = pcall(chunk, h, T)
            answer(n, (ok and "ok " or "error ") .. tostring(result or ""))
            n = n + 1
        end
    end,
}
'''


def check(what, ok, detail=""):
    print(("ok   " if ok else "FAIL ") + what + (f"  [{detail}]" if detail and not ok else ""), flush=True)
    if not ok:
        failures.append(what)


def running():
    found = subprocess.run(["docker", "inspect", "-f", "{{.State.Running}}", NAME], capture_output=True, text=True)
    return found.stdout.strip() == "true"


class App:
    """The screen in the emulator, told what to do."""
    n = 0

    def start(self, code):
        self.n += 1
        (WORK / "cmd.tmp").write_text(code)
        (WORK / "cmd.tmp").replace(OUT / f"cmd{self.n}")

    def answer(self, seconds=200):
        file, end = OUT / f"ans{self.n}", time.time() + seconds
        while not file.exists():
            if time.time() > end or not running():
                raise RuntimeError(f"no answer to command {self.n}" + ("" if running() else ": the app is gone"))
            time.sleep(0.05)
        status, _, text = file.read_text().partition(" ")
        if status != "ok":
            raise RuntimeError(text)
        return text

    def do(self, code, seconds=200):
        self.start(code)
        return self.answer(seconds)

    def open(self, layout):
        address, code, url = self.do(f"return T.open('/slots/{layout}')").split()
        return address, code, url


def pushed(address, code, file, progress=lambda percent: None):
    try:
        release.push(address, code, file, progress)
        return "sent"
    except release.Refused as error:
        return str(error)


def half(address, url, file):
    """An upload of half the file that stays open."""
    host, port = address.rsplit(":", 1)
    data = file.read_bytes()
    s = socket.create_connection((host, int(port)), timeout=30)
    s.sendall(f"POST /{url.rsplit('/', 1)[1]}/upload?name={file.name} HTTP/1.1\r\nHost: {address}\r\n"
              f"Content-Length: {len(data)}\r\n\r\n".encode() + data[:len(data) // 2])
    return s


def tree(folder):
    """What is in a folder, as one value."""
    seen = hashlib.sha256()
    for file in sorted(folder.rglob("*")):
        if file.is_file():
            seen.update(f"{file.relative_to(folder)}\0{hashlib.sha256(file.read_bytes()).hexdigest()}\n".encode())
    return seen.hexdigest()


def layout(name, files):
    for path, data, mode, _ in files:
        target = SLOTS / name / "a" / path
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(data)
        target.chmod(mode)
    (SLOTS / name / "state").mkdir()
    (SLOTS / name / "state/slot").write_text("a\n")


def make_packages():
    """The key, the running release and everything that will be sent."""
    keys, dist = WORK / "keys", WORK / "dist"
    keys.mkdir(parents=True)
    key, public = WORK / "private/key.pem", keys / "update_key.lua"
    other, other_public = WORK / "stranger/key.pem", WORK / "stranger/update_key.lua"
    system_test.quietly(release.keygen, key, public)
    system_test.quietly(release.keygen, other, other_public)
    files = package.release_files(*OLD)
    for name in ("main", "broken", "full"):
        layout(name, files)

    def pack(build=NEW[1], version=NEW[0], signer=(key, public), full=False, folder=dist):
        return system_test.quietly(release.pack, version=version, full=full, dist=folder, key=signer[0],
                                   public=signer[1], build=build)[0]

    made = {"good": pack(), "full": pack(full=True, folder=WORK / "full"),
            "old": pack(build=OLD[1], version=OLD[0], folder=WORK / "old"),
            "stranger": pack(signer=(other, other_public), folder=WORK / "stranger")}
    # A release whose supervisor cannot start anything.
    original = package.release_files
    package.release_files = lambda v, b: [(p, b"#!/bin/sh\nexit 1\n" if p == "session.sh" else d, m, e)
                                          for p, d, m, e in original(v, b)]
    try:
        made["broken"] = pack(version="0.3.0", build=NEW[1] + 100, folder=WORK / "broken")
    finally:
        package.release_files = original

    good = made["good"].read_bytes()
    head = good.index(b"build %d" % NEW[1])
    changed = good[:head] + b"build %d" % (NEW[1] + 1) + good[head + len(b"build %d" % NEW[1]):]
    magic, signature, length, _ = good.split(b"\n", 3)
    start = len(magic) + len(signature) + len(length) + 3 + int(length)
    flipped = bytearray(good)
    flipped[(start + len(good)) // 2] ^= 1
    for name, data in (("manifest byte", changed), ("file byte", bytes(flipped))):
        made[name] = WORK / f"{name.replace(' ', '-')}.kandle"
        made[name].write_bytes(data)
    return made


def the_screen(app, made):
    base = SLOTS / "main"
    before = tree(base / "a")

    def refused(what, file, words, layout_name="main"):
        address, code, _ = app.open(layout_name)
        sent = pushed(address, code, file)
        said = app.do("return T.outcome()")
        check(f"{what}: refused with its reason", said.startswith("failed ") and words in said, f"{sent}; {said}")
        app.do(f"T.quiet('{what}'); T.leave()")
        check(f"{what}: nothing written", not (SLOTS / layout_name / "b").exists()
              and not (SLOTS / layout_name / "b.new").exists())

    refused("signed by another key", made["stranger"], "could not be trusted")
    refused("a changed byte in the manifest", made["manifest byte"], "could not be trusted")
    refused("a changed byte in a file", made["file byte"], "damaged")
    refused("an older build", made["old"], "newer one")

    engine = base / "a/koreader/reader.lua"
    was = engine.read_bytes()
    engine.write_bytes(was[:-1] + bytes([was[-1] ^ 1]))
    refused("an engine file changed", made["good"], "full update")
    engine.write_bytes(was)
    engine.rename(engine.with_suffix(".away"))
    refused("an engine file missing", made["good"], "full update")
    engine.with_suffix(".away").rename(engine)

    app.do("T.reserve = 1e15")
    address, code, _ = app.open("main")
    sent = pushed(address, code, made["good"])
    said = app.do("return T.outcome()")
    check("no room for the package: the sender and the screen say so",
          "not enough space" in sent and "not enough space" in said, f"{sent}; {said}")
    app.do("T.quiet('space'); T.leave(); T.reserve = nil")
    # A small filesystem for the slots, so that the installer's own look at the free space refuses.
    app.do("os.execute('mkdir -p /small/a /small/state && echo a > /small/state/slot && "
           "printf \"0.1.0\\n%d\\n\" > /small/a/release')" % OLD[1])
    address, code, _ = app.do("return T.open('/small')").split()
    sent = pushed(address, code, made["good"])
    said = app.do("return T.outcome()")
    check("no room for the release: refused", sent == "sent" and "not enough space" in said, f"{sent}; {said}")
    app.do("T.quiet('small storage'); h.assert(not require('libs/libkoreader-lfs').attributes('/small/b')); T.leave()")

    address, code, url = app.open("main")
    half(address, url, made["good"]).close()
    said = app.do("return T.outcome()")
    check("a cut upload: said so", "connection was lost" in said, said)
    app.do("T.quiet('cut upload'); T.leave()")

    # Leaving, or sleep, in each phase.
    app.open("main")
    app.do("T.leave(); T.quiet('left while waiting')")
    check("left while waiting", True)
    address, code, url = app.open("main")
    s = half(address, url, made["full"])
    app.do("T.wait_for('receiving', 30, function() return T.view() == 'progress' end) T.leave(); "
           "T.quiet('left while receiving')")
    s.close()
    check("left while receiving", True)
    for phase, leave in (("checking", "T.leave()"), ("copying", "T.leave()"),
                         ("copying", "h.suspend(); h.resume(); h.wait(0.5); h.assert(not T.screen(), h.stack())")):
        what = ("asleep" if "suspend" in leave else "left") + f" while {phase}"
        address, code, _ = app.open("main")
        half_made = "require('libs/libkoreader-lfs').attributes(T.dir .. '/b.new')"
        if phase == "checking":
            app.start("T.wait_for('the child', 90, function() for _, p in ipairs(T.children()) do "
                      f"if p ~= T.server then return true end end end) h.assert(not {half_made}, 'past checking') "
                      f"{leave} T.quiet('{what}')")
        else:
            app.start(f"T.wait_for('copying', 90, function() return {half_made} end) {leave} T.quiet('{what}')")
        sent = pushed(address, code, made["full"])
        app.answer()
        check(what, sent == "sent" and not (base / "b").exists(), sent)
    check("the running slot is as it was", tree(base / "a") == before)


def install(app, made, name, file, command=None):
    """Sends `file` to the layout `name` and waits until it is ready; returns the measurement."""
    address, code, _ = app.open(name)
    app.start("return T.measure()")
    if command:
        sent = subprocess.run([*command, address, code, str(file)], capture_output=True, text=True)
        sent = "sent" if sent.returncode == 0 else sent.stdout + sent.stderr
    else:
        sent = pushed(address, code, file)
    measured = app.answer()
    said = app.do("return T.outcome()")
    check(f"{name}: installed", sent == "sent" and said.startswith("ready"), f"{sent}; {said}")
    checking, copying, peak, own, parent = measured.split()
    print(f"     {file.stat().st_size / 1e6:.1f} MB package: checking {checking} s, copying {copying} s; child peak "
          f"{peak} MB resident, {own} MB of its own; KOReader itself {parent} MB")


def whole(what, slot, file):
    """The slot holds exactly the release of the package."""
    signature, manifest, files = system_test.parse(file.read_bytes())
    wrong = [p for _, p, sha, _, _ in files
             if not (slot / p).is_file() or hashlib.sha256((slot / p).read_bytes()).hexdigest() != sha]
    extra = {p.relative_to(slot).as_posix() for p in slot.rglob("*") if p.is_file()} - {f[1] for f in files}
    check(f"{what}: every file is the package's", not wrong and extra == {"ready"}, (wrong[:5], sorted(extra)[:5]))
    check(f"{what}: ready holds the manifest's checksum",
          (slot / "ready").read_text() == hashlib.sha256(manifest).hexdigest() + "\n")
    check(f"{what}: the reader can be run", os.access(slot / "koreader/reader.lua", os.X_OK))


def emulator(work, options=()):
    """Runs the app in a container and work(app) with it. `options`: more for docker run."""
    home, config = run.make_home(WORK, "empty", "paper", True, {})
    (WORK / "host.lua").write_text(HOST)
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        port = s.getsockname()[1]
    mounts = [(config, "/app", "rw"), (home, "/root", "rw"), (OUT, "/out", "rw"), (SLOTS, "/slots", "rw"),
              (WORK / "keys", "/keys", "ro"), (run.ROOT / "dev", "/dev-kandle", "ro"), (WORK / "host.lua", "/scenario.lua", "ro"),
              (run.PLUGIN, "/app/plugins/kandleos.koplugin", "ro"), (run.RUNTIME, "/ko", "ro")]
    env = {"HOME": "/root", "SDL_VIDEO_DRIVER": "offscreen", "EMULATE_READER_W": "1236", "EMULATE_READER_H": "1648",
           "EMULATE_READER_DPI": "300", "KANDLE_SCENARIO": "/scenario.lua", "PORT": str(port),
           "KANDLEOS_RUN_DIR": "/out"}
    command = ["docker", "run", "-d", "--pull=never", "--platform", "linux/arm64", "--name", NAME, "--user", "0",
               "-p", f"127.0.0.1:{port}:{port}", "--tmpfs", "/small:size=30m", *options, "--entrypoint", "timeout"]
    for source, target, mode in mounts:
        command += ["-v", f"{source}:{target}:{mode}"]
    for key, value in env.items():
        command += ["-e", f"{key}={value}"]
    command += [run.image(), "900", "/bin/sh", "-c", "cd /app && LC_ALL=en_US.UTF-8 ./reader.lua"]
    app = App()
    try:
        subprocess.run(command, check=True, capture_output=True)
        work(app)
    except Exception as error:
        check("the screen's part ran to its end", False, repr(error))
    finally:
        logs = subprocess.run(["docker", "logs", NAME], capture_output=True, text=True, errors="replace")
        (OUT / "koreader.log").write_text(logs.stdout + logs.stderr)
        subprocess.run(["docker", "rm", "-f", NAME], capture_output=True)
        for file in [*OUT.glob("cmd*"), *OUT.glob("ans*")]:
            file.unlink()


def sent_from_here(made):
    def work(app):
        the_screen(app, made)
        install(app, made, "full", made["full"])
        app.do("T.leave(); T.quiet('full')")
        whole("full package", SLOTS / "full/b", made["full"])
        install(app, made, "broken", made["broken"])
        app.do("T.leave(); T.quiet('broken')")

        # The default package, sent as a person would; then ready, Later, ready again, Restart now.
        # KOReader may have removed its marker from the running release: the package brings it.
        (SLOTS / "main/a/koreader/update_once.marker").unlink()
        before = tree(SLOTS / "main/a")
        install(app, made, "main", made["good"],
                [sys.executable, "-B", str(run.ROOT / "dev/release.py"), "push"])
        app.do("h.shot('ready'); T.quiet('ready'); h.tap('later'); h.wait(0.5); h.assert(not T.screen(), h.stack())")
        check("the running slot was only read", tree(SLOTS / "main/a") == before)
        whole("default package", SLOTS / "main/b", made["good"])
        app.do("require('kandle/router').open('update_computer') h.wait(0.5) "
               "h.assert(T.view() == 'ready' and not T.net.on and #T.children() == 0, tostring(T.view()))")
        check("ready is offered again, without Wi-Fi", True)
        app.start("restart")
        app.answer()
        end = time.time() + 40
        while running() and time.time() < end:
            time.sleep(0.2)
        check("Restart now ends KOReader", not running())

    emulator(work)
    action = OUT / "kandleos.action"
    check("the app wrote the action for session.sh", action.is_file() and action.read_text() == "update\n")


# The hook and session.sh over the slots the app made. Only reader.lua is replaced, and keeps its mode.
TAKE = r'''
rm -rf $U/a $U/b
cp -a /slots/$LAYOUT/a $U/a; cp -a /slots/$LAYOUT/b $U/b
[ -x $U/b/koreader/reader.lua ] || die "the installed reader cannot be run"
cp $R/reader /tmp/fake.$$; sed -i 's/^case \$1 in/case $1 in app) : > $T.touched; beat 8; cp \/out\/kandleos.action $T.action ;;/' /tmp/fake.$$
for s in a b; do cat /tmp/fake.$$ > $U/$s/koreader/reader.lua; done
cp $U/b/session.sh /tmp/installed.$$
plan app "action stock"
hook; launches 1; reboots 1; state slot b; state trial a; state fails 0; ran a
'''

STARTS = {
    "the new slot starts": ("main", r'''
reboot_ 2; hook; launches 2; ran b; state slot b; state fails 0; no_trial
cmp -s /tmp/installed.$$ $R/var/tmp/kandleos-session.sh || die "not the new release's supervisor"
reboot_ 3; plan "action stock"; hook; launches 3; ran b'''),
    "a new reader that crashes falls back": ("main", r'''
broken b
reboot_ 2; hook; launches 4; called "crashed three times"; state slot b; state trial a; state fails 1
reboot_ 3; plan "action stock"; hook; launches 5; ran a; state slot a; state fails 0; no_trial'''),
    "a release with a broken supervisor falls back": ("broken", r'''
reboot_ 2; hook; launches 1; state slot b; state trial a; state fails 1
reboot_ 3; hook; launches 2; ran a; state slot a; state fails 0; no_trial
reboot_ 4; plan "action stock"; hook; launches 3; ran a'''),
}


def starts():
    folder = WORK / "starts"
    folder.mkdir()
    for number, (where, body) in enumerate(STARTS.values()):
        (folder / f"{number}.sh").write_text(f"{system_test.LIB}\nLAYOUT={where}\n{TAKE}{body}\n")
    name = "kandle-update-starts-" + ID
    script = "for f in /work/*.sh; do b=${f%.sh}; timeout 90 dash $f > $b.out 2>&1; echo $? > $b.rc; done"
    command = ["docker", "run", "--rm", "--pull=never", "--network", "none", "--name", name, "--user", "0",
               "--entrypoint", "timeout", "-v", f"{run.ROOT / 'system'}:/repo/system:ro", "-v", f"{folder}:/work",
               "-v", f"{SLOTS}:/slots:ro", "-v", f"{OUT}:/out:ro", run.image(), "300", "/bin/sh", "-c", script]
    try:
        subprocess.run(command, capture_output=True, timeout=320)
    finally:
        subprocess.run(["docker", "rm", "-f", name], capture_output=True)
    for number, what in enumerate(STARTS):
        rc, out = folder / f"{number}.rc", folder / f"{number}.out"
        ok = rc.is_file() and rc.read_text().strip() == "0"
        check(what, ok, out.read_text()[-2000:] if out.is_file() else "did not run")


def main():
    begun = time.time()
    run.fetch(None)
    real = release.PUBLIC.read_bytes()
    shutil.rmtree(OUT, ignore_errors=True)
    OUT.mkdir(parents=True)
    try:
        sent_from_here(make_packages())
        if not failures:
            starts()
        else:
            print("     the starts from the new slots are not tried after a failure")
        check("the repo's public key is untouched", release.PUBLIC.read_bytes() == real)
    finally:
        shutil.rmtree(WORK, ignore_errors=True)
    print(f"{len(failures)} failed in {time.time() - begun:.0f} s")
    print("out:", OUT)
    sys.exit(1 if failures else 0)


if __name__ == "__main__":
    main()
