#!/usr/bin/env python3
"""The real app under the real supervisor, at the Kindle's own paths, in throwaway containers.
Amazon's commands are stubs; KOReader is the Linux build with the plugin and dev/scenarios/mvp.lua,
or switch.lua: Settings > Start-up and a restart at once, both ways."""
import re, shutil, subprocess, sys, uuid
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
sys.dont_write_bytecode = True
import package, run

SETUP = r'''
U=/mnt/us/kandleos; V=/var/local/kandleos
mkdir -p $U/a $U/data/patches /mnt/us/documents /root /var/local/system /etc/upstart /var/tmp
cp -r /ko/lib/koreader $U/a/koreader
cp -r /plugin $U/a/koreader/plugins/kandleos.koplugin
cp /repo/system/session.sh /repo/system/picture.sh $U/a/; cp /repo/system/*.sh /repo/system/kandleos.conf $U/
cp /work/settings.reader.lua $U/data/; cp /repo/dev/harness.lua $U/data/patches/2-kandle-harness.lua
cp /fixtures/dune.* /mnt/us/documents/; ln -s /mnt/us/documents /root/books
for c in start stop lipc-set-prop lipc-send-event lipc-get-prop eips reboot poweroff status initctl usleep; do
    printf '#!/bin/sh\necho "%s $*" >> /out/calls\n' $c > /usr/sbin/$c; chmod 755 /usr/sbin/$c
done
printf '#!/bin/sh\necho active\n' > /usr/sbin/lipc-get-prop
command -v pidof >/dev/null || { printf '#!/bin/sh\npgrep -f "^[^ ]*luajit.*$1" || exit 1\n' > /usr/sbin/pidof; chmod 755 /usr/sbin/pidof; }
command -v killall >/dev/null || { printf '#!/bin/sh\nexit 0\n' > /usr/sbin/killall; chmod 755 /usr/sbin/killall; }
wait_end() { i=0; until grep -q "$1" /out/calls 2>/dev/null || [ $i -gt 90 ]; do sleep 1; i=$((i + 1)); done; sleep 1; }
finish() {
    echo "fails=$(cat $V/fails 2>/dev/null)"; echo "left=$(ls /var/tmp | grep -v try | tr '\n' ' ')"
    cp $U/data/crash.log /out/ 2>/dev/null; cp $U/data/try.log /out/ 2>/dev/null; true
}
'''
CASES = {
    "tapped in the library": "sh $U/try.sh; wait_end 'appmgrd start app://'; finish",
    "started by the hook": r'''mkdir -p $V; echo once > $V/mode; echo a > $V/slot
sed -n '/^script$/,/^end script$/p' $U/kandleos.conf | sed '1d;$d' > /hook.sh
KANDLE_TAP=1 sh -e /hook.sh; echo "hook=$? mode=$(cat $V/mode)"; finish''',
    # App mode, KandleOS chosen, restart: the hook opens it. Amazon's system chosen, restart: the hook leaves it be.
    "switched and restarted, both ways": r'''cp $U/tap.sh $U/KandleOS.sh; cp $U/kandleos.conf /etc/upstart/
sed -n '/^script$/,/^end script$/p' $U/kandleos.conf | sed '1d;$d' > /hook.sh
P=/fake-proc; mkdir -p $P/sys/kernel/random; ln -s /proc/uptime $P/uptime; export KANDLE_PROC=$P KANDLE_TAP=1
# As a real restart does: everything that runs is told to stop.
cat > /usr/sbin/reboot <<'E'
#!/bin/sh
echo reboot >> /out/calls
( sleep 1; pkill -f '^/bin/sh /var/tmp/kandleos-session.sh'; pkill -f '^sleep 1[02]' ) &
E
boot() { echo "== boot $1" >> /out/calls; echo "boot-$1" > $P/sys/kernel/random/boot_id; sh -e /hook.sh; echo "hook $1=$? mode=$(cat $V/mode)"; }
free() { i=0; while [ -n "$(ls -d /var/tmp/kandleos-try-*.lock 2>/dev/null)" ] && [ $i -lt 60 ]; do sleep 1; i=$((i + 1)); done; }
echo boot-1 > $P/sys/kernel/random/boot_id; sh $U/try.sh; free; echo "left 1 mode=$(cat $V/mode) slot=$(cat $V/slot)"
boot 2; ls /mnt/us/documents; boot 3; echo "== tapped" >> /out/calls; sh /mnt/us/documents/KandleOS.sh; free; finish''',
}


def one(item):
    name, body = item
    slug = name.split()[0]
    out = run.DEV / "shots" / f"session-{slug}"
    shutil.rmtree(out, ignore_errors=True)
    out.mkdir(parents=True)
    work = run.DEV / "runs" / f"session-{uuid.uuid4().hex[:6]}"
    work.mkdir(parents=True)
    (work / "settings.reader.lua").write_text(package.SETTINGS)
    env = {"HOME": "/root", "SDL_VIDEO_DRIVER": "offscreen", "EMULATE_READER_W": "1236", "EMULATE_READER_H": "1648",
           "EMULATE_READER_DPI": "300", "KANDLEOS_RUN_DIR": "/var/tmp", "KANDLE_SCENARIO": f"/repo/dev/scenarios/{'switch' if slug == 'switched' else 'mvp'}.lua"}
    mounts = [(out, "/out", "rw"), (run.ROOT, "/repo", "ro"), (run.PLUGIN, "/plugin", "ro"),
              (run.FIXTURES, "/fixtures", "ro"), (work, "/work", "ro")]
    try:
        result = run.docker(mounts, env, ["/bin/sh", "-c", SETUP + body], 150)
    finally:
        shutil.rmtree(work, ignore_errors=True)
    calls = (out / "calls").read_text() if (out / "calls").exists() else ""
    said = result.stdout + result.stderr
    wrong = []
    if not (out / "result.txt").exists() or (out / "result.txt").read_text().strip() != "ok":
        wrong.append("scenario: " + ((out / "result.txt").read_text().strip() if (out / "result.txt").exists() else "no result"))
    if "fails=0" not in said: wrong.append("the start was not counted as good")
    if slug == "switched":
        return report(name, wrong + switched(out, said, calls), said, calls)
    back = ("disableEnablePillow enable", "appmgrd start app://") if slug == "tapped" else ("boot/amazon.png", "blanket load screensaver")
    if not all(b in calls for b in back): wrong.append("did not hand back to Amazon's system")
    if slug == "tapped" and ("lab126_gui" in calls or "reboot" in calls): wrong.append("Amazon's interface was stopped")
    if "crashed" in calls or "kept restarting" in calls: wrong.append("the supervisor saw a crash")
    if slug == "started" and "hook=0 mode=off" not in said: wrong.append("hook did not end cleanly")
    return report(name, wrong, said, calls)


def switched(out, said, calls):
    wrong = []
    results = (out / "results").read_text() if (out / "results").exists() else ""
    if results != "".join(f"{n} code 0 ok\n" for n in (1, 2, 3)): wrong.append("runs: " + results)
    for text in ("left 1 mode=on slot=a", "hook 2=0 mode=off", "hook 3=0 mode=off", "KandleOS.sh"):
        if text not in said: wrong.append("lacks: " + text)
    first, second, third, tapped = re.split(r"== .*\n", calls) if calls.count("== ") == 3 else [""] * 4
    for part, boots in ((first, 1), (second, 1), (third, 0), (tapped, 0)):
        if len(re.findall("^reboot", part, re.M)) != boots: wrong.append("restarts are not 1, 1, 0, 0")
    if third.strip(): wrong.append("the hook did something in Amazon's start: " + third)
    if not 0 < first.find("\nreboot") < first.find("disableEnablePillow enable"): wrong.append("Amazon's interface was woken before the restart")
    if "appmgrd start app://" in first or "appmgrd start app://" not in tapped: wrong.append("the library, when it should not or not when it should")
    return wrong


def report(name, wrong, said, calls):
    print(("ok      " if not wrong else "not ok  ") + name)
    if wrong: print("  " + "\n  ".join(wrong) + "\n" + said[-1500:] + calls[-1500:])
    return not wrong


if __name__ == "__main__":
    run.fetch(None)
    if not list(run.FIXTURES.glob("dune.*")):
        sys.exit("no fixtures, run: dev/run.py fixtures")
    with ThreadPoolExecutor() as pool:
        sys.exit(0 if all(list(pool.map(one, CASES.items()))) else 1)
