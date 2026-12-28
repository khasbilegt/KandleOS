#!/usr/bin/env python3
"""Tests system/ in one throwaway container: each case gets its own fake root, stub commands and a fake reader.
Nothing from system/ ever runs on this computer."""
import base64, contextlib, hashlib, http.server, io, shutil, subprocess, sys, tempfile, threading, time, uuid, zipfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
sys.dont_write_bytecode = True
import package, release, run

ROOT = Path(__file__).resolve().parent.parent

LIB = r'''
R=$(mktemp -d /tmp/root.XXXXXX)
export KANDLE_ROOT=$R KANDLE_PATH=$R/bin:/usr/sbin:/usr/bin:/sbin:/bin KANDLE_PROC=$R/proc
export KANDLE_TICK=0.1 KANDLE_HANG=30 KANDLE_BEATS=3 KANDLE_KILL_WAIT=2 KANDLE_HOLD=1 KANDLE_WAKE=0 KANDLE_READ=0 KANDLE_PAUSE=0
export KANDLE_TAP=1 KANDLE_STORAGE_WAIT=1 KANDLE_SETTLE=0
V=$R/var/local/kandleos; U=$R/mnt/us/kandleos; FLAG=$R/var/local/system/userpasswdenabled
HOOK=$R/etc/upstart/kandleos.conf

stub() { { echo '#!/bin/sh'; echo "echo \"$1 \$*\" >> \$KANDLE_ROOT/calls"; cat; } > $R/bin/$1; chmod 755 $R/bin/$1; }
release() {    # release a|b: a supervisor and a fake reader
    mkdir -p $U/$1/koreader/plugins/kandleos.koplugin
    cp /repo/system/session.sh /repo/system/picture.sh $U/$1/
    cp $R/reader $U/$1/koreader/reader.lua; chmod 755 $U/$1/koreader/reader.lua
    : > $U/$1/koreader/plugins/kandleos.koplugin/main.lua
    echo startup > $U/$1/koreader/koreader.sh
}

unpacked() {    # unpacked a|b: a slot as the app leaves it after an update
    release $1; printf '0.2.0\n1800000000\n' > $U/$1/release; echo manifest-sum > $U/$1/ready
}
usb() {    # usb BUILD: what a USB package leaves in a/
    release a; printf '0.3.0\n%s\n' $1 > $U/a/release; : > $U/a/usb
}
broken() { printf '#!/bin/sh\necho "reader broken" >> $KANDLE_ROOT/calls\nexit 1\n' > $U/$1/koreader/reader.lua; }
ran() { grep -qx "KOREADER_DIR=$U/$1/koreader" $R/reader.env || die "did not run release $1"; }
no_trial() { [ ! -e $V/trial ] || die "still on trial: $(cat $V/trial)"; }
reboots() { is "restarts" "$(grep -c '^reboot' $R/calls)" $1; }

mkdir -p $R/bin $V $R/var/local/system $R/var/tmp $R/etc/upstart $R/usr/bin $R/lib $R/dev/input \
    $R/proc/sys/kernel/random $U/data
: > $R/calls
for c in start stop eips reboot poweroff; do stub $c </dev/null; done
echo 'case $1 in statusbar|scanner) echo "$1 start/running, process 9" ;; *) echo "$1 stop/waiting" ;; esac' | stub status
echo 'exit 0' | stub initctl
echo active > $R/powerd
echo 'cat $KANDLE_ROOT/powerd' | stub lipc-get-prop
stub lipc-set-prop <<'E'
case "$*" in
    *"powerButton 1") grep -qx active $KANDLE_ROOT/powerd && s=screenSaver || s=active; echo $s > $KANDLE_ROOT/powerd ;;
    *"blanket load screensaver") [ ! -e $KANDLE_ROOT/blanket-sleeps ] || echo screenSaver > $KANDLE_ROOT/powerd ;;
esac
E
echo '[ -e $KANDLE_ROOT/cleanup-sleeps ] && echo screenSaver > $KANDLE_ROOT/powerd; exit 0' | stub lipc-send-event
echo 'exec sleep 0.01' | stub usleep
stub mntroot <<'E'
echo "/dev/root / ext4 $1,relatime 0 0" >> $KANDLE_ROOT/proc/mounts
E
# Only processes of this case: the reader runs with its directory inside the fake root.
stub pidof <<'E'
found=1
for p in /proc/[0-9]*; do
    case "$(readlink $p/cwd 2>/dev/null)" in $KANDLE_ROOT/*) ;; *) continue ;; esac
    case " $(tr '\0' ' ' < $p/cmdline 2>/dev/null)" in *" ./$1 "*) echo ${p#/proc/}; found=0 ;; esac
done
exit $found
E
stub killall <<'E'
sig=TERM; case "$1" in -*) sig=${1#-}; shift ;; esac
[ "$1" = reader.lua ] || exit 0
pids=$(pidof reader.lua) || exit 1
kill -$sig $pids
E
# The fake reader does what the next line of $R/plan says; the last line repeats.
cat > $R/reader <<'E'
#!/bin/sh
T=$KANDLE_ROOT/var/tmp/kandleos
line=$(head -n 1 $KANDLE_ROOT/plan)
[ $(wc -l < $KANDLE_ROOT/plan) -gt 1 ] && sed -i 1d $KANDLE_ROOT/plan
echo "reader $line" >> $KANDLE_ROOT/calls
env > $KANDLE_ROOT/reader.env
cmp -s koreader.sh $KANDLE_ROOT/var/tmp/koreader.sh || echo stale-script >> $KANDLE_ROOT/calls
[ -e $KANDLE_ROOT/var/local/system/userpasswdenabled ] && : > $KANDLE_ROOT/reader.saw-passcode
beat() { i=0; while [ $i -lt $1 ]; do i=$((i + 1)); echo "$$ $i" > $T.beat; sleep 0.1; done; }
set -- $line
case $1 in
    action) : > $T.touched; beat 8; echo $2 > $T.action ;;
    sleepy) : > $T.touched; beat 8; echo screenSaver > $KANDLE_ROOT/powerd; echo $2 > $T.action ;;
    restart) beat 5; exit 85 ;;
    good-restart) : > $T.touched; beat 8; exit 85 ;;
    odd-restart) beat 5; echo later > $T.action; exit 85 ;;
    exit) exit $2 ;;
    run) : > $T.touched; while :; do beat 20; done ;;
    untouched) beat 8; echo stock > $T.action ;;
    early) echo update > $T.action; exit 0 ;;
    hang) trap '' TERM; beat 3; while :; do sleep 1; done ;;
esac
E
release a
echo boot-1 > $R/proc/sys/kernel/random/boot_id
echo "100.00 50.00" > $R/proc/uptime
printf 'rootfs / rootfs rw 0 0\n/dev/root / ext4 ro,relatime 0 0\n' > $R/proc/mounts
echo "console=ttymxc0" > $R/proc/cmdline
echo "start on n_ready and langpicker_ready and ekart_ready" > $R/etc/upstart/lab126_gui.conf
printf 'f_emit() {\n  initctl emit --no-wait $@\n}\n' > $R/etc/upstart/functions
: > $R/lib/ld-linux-armhf.so.3
: > $R/dev/input/event0
cp /repo/system/kandleos.conf /repo/system/install.sh /repo/system/uninstall.sh /repo/system/try.sh /repo/system/boot-tap.sh $U/
: > $U/data/settings.reader.lua
echo 'return { "default" }' > $U/settings.default.lua
sed -n '/^script$/,/^end script$/p' /repo/system/kandleos.conf | sed '1d;$d' > $R/hook.sh

echo on > $V/mode; echo a > $V/slot
plan() { printf '%s\n' "$@" > $R/plan; }
plan "action stock"
hook() { sh -e $R/hook.sh; rc=$?; sleep 0.2; is "hook status" $rc 0; }    # upstart runs scripts with sh -e
reboot_() { echo "boot-$1" > $R/proc/sys/kernel/random/boot_id; }

die() { echo "FAIL: $*"; echo "--- calls"; cat $R/calls; echo "--- state"; grep -r . $V 2>/dev/null; exit 1; }
is() { [ "$2" = "$3" ] || die "$1: got '$2', want '$3'"; }
state() { is "$1" "$(cat $V/$1 2>/dev/null)" "$2"; }
called() { grep -q -e "$1" $R/calls || die "never called: $1"; }
quiet() { ! grep -q -e "$1" $R/calls || die "should not have called: $1"; }
launches() { is "reader launches" "$(grep -c '^reader ' $R/calls)" $1; }
presses() { is "wake presses" "$(grep -c 'powerButton 1' $R/calls)" $1; }
logged() { grep -q -e "session: powerd: $1 ($2)" $U/data/try.log || die "log lacks '$1 ($2)': $(cat $U/data/try.log)"; }
running() { PATH=$KANDLE_PATH pidof reader.lua >/dev/null; }
until_() { i=0; while ! eval "$1"; do i=$((i + 1)); [ $i -lt 100 ] || die "never true: $1"; sleep 0.1; done; }
HOME_='^lipc-set-prop com.lab126.appmgrd start app://com.lab126.booklet.home'
free() { until_ '[ -z "$(ls -d $R/var/tmp/*.lock 2>/dev/null)" ]'; }
untouched() { quiet lab126_gui; quiet '^reboot'; quiet mntroot; quiet 'com.lab126.blanket'; }    # Amazon's interface only waited
gone() { ! running || die "a reader is still running"; }
'''

CASES = {
    "normal start": r'''
hook
launches 1; state mode on; state fails 0; state last-boot boot-1
called 'killall -STOP volumd awesome'; called 'killall -CONT volumd awesome'
called 'lipc-set-prop com.lab126.blanket unload screensaver'; called 'lipc-set-prop com.lab126.blanket load screensaver'
called 'stop statusbar'; quiet wirelessEnable; quiet stale-script
[ ! -e $R/var/tmp/koreader.sh ] || die "startup script copy left"
for v in KANDLEOS_SUPERVISED=1 STOP_FRAMEWORK=yes KO_HOME=$U/data KOREADER_DIR=$U/a/koreader; do
    grep -qx "$v" $R/reader.env || die "reader environment lacks $v"
done''',
    "once per boot": r'''
hook; hook; launches 1
reboot_ 2; hook; launches 2''',
    "tap to skip": r'''
echo "0123456789abcdef" > $R/dev/input/event0
hook; launches 0; state fails 0; called "eips 1 1 Starting Amazon"''',
    "off": r'''
echo off > $V/mode; hook; launches 0; quiet eips
reboot_ 2; rm -r $V; hook; launches 0''',
    "once": r'''
echo once > $V/mode; hook; launches 1; state mode off
reboot_ 2; hook; launches 1''',
    "two failures": r'''
plan "exit 1"
hook; launches 3; state fails 1
reboot_ 2; hook; launches 6; state fails 2
reboot_ 3; hook; launches 6; called "did not start twice"''',
    "what makes a start good": r'''
plan untouched; hook; state fails 0
# the menu request proves a working screen; beats alone do not
reboot_ 2; plan "restart" "exit 1" "exit 1" "exit 1"; hook; state fails 1''',
    "hang before the supervisor": r'''
# a storage check, a state file and the copy that never return
export KANDLE_LIMIT=2 KANDLE_USB=60
for what in cat cp mv; do
    printf '#!/bin/sh\nexec sleep 30\n' > $R/bin/$what; chmod 755 $R/bin/$what
    t=$(date +%s); sh -e $R/hook.sh; rc=$?; t=$(($(date +%s) - t))
    rm $R/bin/$what
    is "killed ($what)" $rc 137; [ $t -lt 6 ] || die "$what held the start for $t s"
    reboot_ hang-$what
done
launches 0; called "took too long"''',
    "time limit ends with the early steps": r'''
export KANDLE_LIMIT=2; plan run
sh -e $R/hook.sh & job=$!
until_ running; sleep 4; running || die "the limit stopped a running KandleOS"; quiet "took too long"
kill $(pgrep -f "^/bin/sh $R/var/tmp/kandleos-session.sh a"); wait $job; gone
# and leaves nothing behind when the hook ends early
reboot_ 2; echo off > $V/mode; hook; sleep 3; quiet "took too long"''',
    "usb test": r'''
echo usb > $V/mode; export KANDLE_USB=2; hook
launches 0; state mode off; called "connect the USB cable"; called "Test finished"; [ ! -e $V/fails ] || die "counted"
reboot_ 2; hook; launches 0''',
    "SAFE": r'''
: > $U/SAFE; hook; launches 0; state fails 0; called "SAFE file found"; [ -e $U/SAFE ] || die "SAFE removed"''',
    "RETRY": r'''
echo 2 > $V/fails; : > $U/RETRY; hook; launches 1; state fails 0; [ ! -e $U/RETRY ] || die "RETRY kept"''',
    "RETRY that cannot be removed": r'''
echo 2 > $V/fails; mkdir $U/RETRY; hook; launches 0; called "did not start twice"''',
    "damaged fail count": r'''
n=1
for bad in "" garbage 08 99999999999999999999 "1 1"; do
    n=$((n + 1)); reboot_ $n; echo "$bad" > $V/fails; hook
done
launches 0
: > $V/fails; reboot_ 20; hook; launches 0
rm $V/fails; reboot_ 21; hook; launches 1''',
    "damaged mode, slot and trial": r'''
echo onn > $V/mode; hook; launches 0; quiet eips
reboot_ 2; echo on > $V/mode; echo c > $V/slot; hook; launches 0; called "state is damaged"
reboot_ 3; echo a > $V/slot; echo 1 > $V/fails; echo zz > $V/trial; hook; launches 1; state slot a
[ ! -e $V/trial ] || die "bad trial kept"''',
    "incomplete release": r'''
rm $U/a/koreader/reader.lua; hook; launches 0; called "KandleOS is incomplete"''',
    "new release fails once": r'''
release b; echo b > $V/slot; echo a > $V/trial; echo 1 > $V/fails
hook; launches 1; state slot a; state fails 0; grep -qx "KOREADER_DIR=$U/a/koreader" $R/reader.env || die "wrong release"''',
    "new release works": r'''
release b; echo b > $V/slot; echo a > $V/trial
hook; state slot b; [ ! -e $V/trial ] || die "trial kept"''',
    "missing storage": r'''
mv $U $R/elsewhere; hook; launches 0; state fails 0; called "files not found"''',
    "passcode set": r'''
: > $FLAG; hook; launches 0; [ -e $FLAG ] || die "passcode removed"; called "Passcode is on"''',
    "passcode with PIN": r'''
: > $FLAG; : > $V/pin-ok; hook; launches 1
[ ! -e $R/reader.saw-passcode ] || die "Amazon's flag was set while KandleOS ran"
[ -e $FLAG ] || die "passcode not put back"; [ ! -e $V/passcode ] || die "marker left"''',
    "passcode put back after power loss": r'''
: > $V/passcode; echo off > $V/mode; hook; [ -e $FLAG ] || die "passcode not put back"''',
    "crash three times": r'''
plan "exit 1"; hook; launches 3; called "crashed three times"; gone''',
    "crashes far apart": r'''
# move the clock on before each crash: never three within ten minutes
plan "exit 1" "exit 1" "exit 1" "action stock"
sed -i 's/^beat() {/t=$(cut -d. -f1 $KANDLE_ROOT\/proc\/uptime); echo "$((t + 700)).0 0" > $KANDLE_ROOT\/proc\/uptime\nbeat() {/' $R/reader
release a; hook; launches 4; quiet "crashed three"''',
    "hang": r'''
plan hang "action stock"; hook; launches 2; gone; quiet "crashed three"''',
    "never beats": r'''
plan silent; sed -i 's/^case \$1 in/case $1 in silent) exec sleep 60 ;;/' $R/reader; release a
export KANDLE_HANG=10; hook; launches 3; called "crashed three times"''',
    "action stock": r'''
plan "action stock"; hook; launches 1; called "Starting Amazon"; quiet '^reboot'; quiet '^poweroff'; gone''',
    "action reboot": r'''
: > $FLAG; : > $V/pin-ok; plan "action reboot"; hook; launches 1; called '^reboot'; quiet '^poweroff'
[ -e $FLAG ] || die "passcode not put back before restarting"''',
    "action off": r'''
plan "action off"; hook; launches 1; called '^poweroff'; quiet '^reboot'; state fails 0''',
    "exit 85": r'''
plan restart restart restart "action stock"; hook; launches 4; quiet "crashed three"''',
    "exit 85 forever": r'''
plan restart; hook; launches 6; called "kept restarting"; gone; state fails 1
# an action the supervisor does not know must not reset the count
reboot_ 2; plan odd-restart; hook; launches 12''',
    "exit 85 after good starts": r'''
# restarts the person asked for from a working screen do not add up
plan good-restart good-restart good-restart good-restart good-restart good-restart good-restart "action stock"
hook; launches 8; quiet "kept restarting"''',
    "exit 85 without a screen": r'''
plan "exit 85"; hook; launches 3; called "crashed three times"''',
    "killed supervisor": r'''
: > $FLAG; : > $V/pin-ok; plan run
sh -e $R/hook.sh & job=$!
until_ running
kill -9 $(pgrep -f "^/bin/sh $R/var/tmp/kandleos-session.sh a")
wait $job; is "hook status" $? 0
gone; [ -e $FLAG ] || die "passcode not put back"
is "resumes" "$(grep -c 'killall -CONT' $R/calls)" 1''',
    "shutdown while running": r'''
: > $FLAG; : > $V/pin-ok; plan run
setsid sh -e $R/hook.sh & job=$!
until_ '[ "$(cat $V/fails)" = 0 ]'    # a good start
kill -TERM -$job; wait $job
until_ '! running'; [ -e $FLAG ] || die "passcode not put back"; called 'killall -CONT'
# before a good start it counts against KandleOS
reboot_ 2; plan hang; setsid sh -e $R/hook.sh & job=$!
until_ running; kill -TERM -$job; wait $job; until_ '! running'; state fails 1''',
    "second TERM during cleanup": r'''
: > $FLAG; : > $V/pin-ok; plan hang    # ignores TERM, so the cleanup takes KANDLE_KILL_WAIT
sh -e $R/hook.sh & job=$!
until_ running
super=$(pgrep -f "^/bin/sh $R/var/tmp/kandleos-session.sh a")
kill -TERM $super; sleep 0.7; running || die "cleanup was already over"; kill -TERM $super
wait $job; is "hook status" $? 0
gone; [ -e $FLAG ] || die "passcode not put back"
is "resumes" "$(grep -c 'killall -CONT' $R/calls)" 1''',
    "another reader running": r'''
plan run; (cd $U/a/koreader && exec ./reader.lua) & other=$!
until_ running
hook; launches 1; quiet 'killall'; quiet 'lipc-set-prop'; running || die "other reader stopped"; kill $other''',
    "updates not blocked": r'''
: > $R/usr/bin/otaupd; hook; called 'wirelessEnable 0'; called 'stop otaupd'
''',
    "install refusals": r'''
rm $V/mode $V/slot
refused() {    # refused <words in the reason> [mode]
    out=$(sh $U/install.sh ${2:-on} 2>&1) && die "installed despite: $1"
    case "$out" in *"$1"*) ;; *) die "reason for '$1' was: $out" ;; esac
    [ ! -e $HOOK ] || die "hook written despite: $1"
    quiet mntroot
}
refused "sh install.sh once" maybe
echo "x androidboot.veritymode=enforcing" > $R/proc/cmdline; refused "checks its system partition"; echo > $R/proc/cmdline
echo "start on started x" > $R/etc/upstart/lab126_gui.conf; refused "started x"
echo "start on n_ready and langpicker_ready and ekart_ready" > $R/etc/upstart/lab126_gui.conf
echo '  initctl emit $@' >> $R/etc/upstart/functions; refused "may stall"
echo '  initctl emit --no-wait $@' > $R/etc/upstart/functions
: > $R/usr/bin/otav3; refused "updates are not blocked"; rm $R/usr/bin/otav3
rm $R/lib/ld-linux-armhf.so.3; refused "hard float"; : > $R/lib/ld-linux-armhf.so.3
rm $U/settings.default.lua; refused "file is missing"; : > $U/settings.default.lua
: > $FLAG; refused "passcode is on"''',
    "install cannot write": r'''
echo 'exit 0' | stub mntroot
out=$(sh $U/install.sh on) && die "installed on a read-only partition"
case "$out" in *"writable"*) ;; *) die "$out" ;; esac
[ ! -e $HOOK ] || die "hook written"; state mode off''',
    "partition stays writable": r'''
echo '[ $1 = ro ] || echo "/dev/root / ext4 rw 0 0" >> $KANDLE_ROOT/proc/mounts' | stub mntroot
out=$(sh $U/install.sh on) && die "reported success"
case "$out" in *"still writable"*) ;; *) die "$out" ;; esac
state mode off; reboot_ 2; hook; launches 0''',
    "install once, then on": r'''
sh $U/install.sh once > $R/out || die "$(cat $R/out)"
cmp -s $U/kandleos.conf $HOOK || die "hook differs"; [ ! -e $HOOK.new ] || die "temporary left"
state mode once; state slot a; called 'mntroot rw'; called 'mntroot ro'; called 'initctl reload-configuration'
is "last mount" "$(tail -n 1 $R/proc/mounts | grep -c ' ro,')" 1
hook; launches 0    # not before the next start
reboot_ 2; hook; launches 1; state mode off
: > $R/calls; sh $U/install.sh on >/dev/null || die "second install"; state mode on; quiet mntroot''',
    "uninstall leaves nothing": r'''
all() { find $R/etc $R/var $R/mnt | sort; }
D=$R/mnt/us/documents; mkdir -p $D; : > "$D/KandleOS notes.epub"; : > "$D/other.sh"
before=$(all | grep -v -e $U -e $V)
cp /repo/system/tap.sh "$D/Try KandleOS.sh"; cp /repo/system/tap.sh $D/KandleOS.sh; cp /repo/system/taps/* $D/
sh $U/install.sh on >/dev/null; reboot_ 2; hook
: > $V/passcode; : > $HOOK.new
out=$(KANDLEOS_SUPERVISED=1 sh $U/uninstall.sh) && die "removed from inside KandleOS"
[ -e $HOOK ] || die "hook removed"
sh $U/uninstall.sh > $R/out || die "$(cat $R/out)"
[ -e $FLAG ] || die "passcode not put back"; rm $FLAG
is "files left" "$(all)" "$before"
is "last mount" "$(tail -n 1 $R/proc/mounts | grep -c ' ro,')" 1''',
    "tapped install, then off": r'''
export KANDLE_SHOW=0
sh $U/boot-tap.sh usb >/dev/null || die "$(cat $U/data/install.log)"; state mode usb; called 'ready for the USB test'
sh $U/boot-tap.sh once >/dev/null || die "$(cat $U/data/install.log)"; state mode once
sh $U/boot-tap.sh on >/dev/null || die "$(cat $U/data/install.log)"; state mode on; called 'opens at every start'
sh $U/boot-tap.sh off >/dev/null || die failed; state mode off; reboot_ 2; hook; launches 0
touch $FLAG; : > $R/calls; sh $U/boot-tap.sh once >/dev/null && die "installed with a passcode"
called 'NOT ready'; quiet mntroot; grep -q passcode $U/data/install.log || die "no reason in the log"; state mode off
[ -z "$(ls -d $R/var/tmp/*.lock 2>/dev/null)" ] || die "lock left"''',
    "a refusal disarms an earlier test": r'''
sh $U/install.sh once >/dev/null || die install; state mode once
rm $U/a/koreader/reader.lua; sh $U/install.sh usb >/dev/null && die "installed without the reader"; state mode off''',
    "an incomplete hook is refused": r'''
: > $U/kandleos.conf; sh $U/install.sh once >/dev/null && die "installed an empty hook"; quiet mntroot; [ ! -e $HOOK ] || die written''',
    "a second tap does nothing": r'''
export KANDLE_SHOW=0; mkdir $R/var/tmp/kandleos-tap-$(cat $R/proc/sys/kernel/random/boot_id).lock
sh $U/boot-tap.sh once >/dev/null; [ ! -e $HOOK ] || die "installed twice"; called 'already working' ''',
    "uninstall after try only": r'''
sh $U/uninstall.sh >/dev/null || die failed; [ ! -e $U ] && [ ! -e $V ] || die "left behind"; quiet mntroot''',
    "app mode": r'''
plan "action stock"; : > $V/mode
sh $U/try.sh > $R/out || die "$(cat $R/out)"
free; launches 1; [ ! -e $HOOK ] || die "system written"; untouched
is order "$(grep -E '^(stop|start|reader|killall|lipc-set-prop)' $R/calls | grep -v wireless | sed 's/com.lab126.//' | tr '\n' ,)" \
    "lipc-set-prop pillow disableEnablePillow disable,killall -STOP awesome,stop statusbar,stop scanner,killall -STOP volumd awesome,reader action stock,killall -CONT volumd awesome,start statusbar,start scanner,lipc-set-prop pillow disableEnablePillow enable,lipc-set-prop appmgrd start app://com.lab126.booklet.home,"
for v in KANDLEOS_SUPERVISED=1 KANDLEOS_APP=1 STOP_FRAMEWORK=no AWESOME_STOPPED=yes; do
    grep -qx "$v" $R/reader.env || die "reader environment lacks $v"
done
[ ! -e $R/var/tmp/kandleos.jobs ] || die "list of jobs left"
# the opening picture (here its words) once, and only when Amazon's parts are quiet
until_ "grep -q '^eips 1 1 Starting KandleOS' $R/calls"; is "opening pictures" "$(grep -c '^eips 1 1 Starting KandleOS' $R/calls)" 1
[ "$(grep -n '^eips 1 1 Starting KandleOS' $R/calls | cut -d: -f1)" -gt "$(grep -n '^stop scanner' $R/calls | cut -d: -f1)" ] || die "drawn before Amazon's parts were quiet"
for s in "user 0" "reader started" "action stock" "done"; do grep -q "$s" $U/data/try.log || die "log lacks $s: $(cat $U/data/try.log)"; done''',
    "app mode: our last page is wiped before Amazon's interface wakes": r'''
wiped() { [ "$(grep -n "$1" $R/calls | head -n 1 | cut -d: -f1)" -lt "$(grep -n '^killall -CONT' $R/calls | head -n 1 | cut -d: -f1)" ] || die "not wiped first"; }
plan "action stock"; sh $U/try.sh >/dev/null || die failed; free; wiped '^eips -c'
# the engine's own tool comes first; one that hangs holds nothing up
printf '#!/bin/sh\necho "fbink $*" >> $KANDLE_ROOT/calls\n' > $U/a/koreader/fbink; : > $R/calls
sh $U/try.sh >/dev/null || die failed; free; wiped '^fbink -q -f -k'; quiet '^eips -c'
printf '#!/bin/sh\nsleep 30\n' > $U/a/koreader/fbink; : > $R/calls; t=$(date +%s)
sh $U/try.sh >/dev/null || die failed; free; called "$HOME_"; [ $(($(date +%s) - t)) -lt 15 ] || die "waited for a drawing"''',
    "app mode: crashes lead to the library": r'''
plan "exit 1"; sh $U/try.sh >/dev/null || die failed; free; launches 3; called "crashed three times"; called "$HOME_"; untouched; gone''',
    "app mode: shutdown while running": r'''
plan run; sh $U/try.sh >/dev/null || die failed; until_ running
kill -TERM $(pgrep -f "^/bin/sh $R/var/tmp/kandleos-session.sh a"); free; gone
called 'killall -CONT'; quiet "$HOME_"''',
    "app mode: an older release": r'''
export KANDLE_SHOW=0; echo 'exit 0' > $U/a/session.sh; out=$(sh $U/try.sh) && die started
case "$out" in *"as an app"*) ;; *) die "$out" ;; esac
[ -z "$(ls -d $R/var/tmp/*.lock 2>/dev/null)" ] || die "lock left"''',
    "started by the starter from before 1.0.0": r'''
cd /; plan "action stock"; sh $U/a/session.sh a hand; launches 1
called 'blanket load screensaver'; quiet pillow; quiet "$HOME_"; quiet bootSplashCleanup; grep -qx STOP_FRAMEWORK=yes $R/reader.env || die env
release b; echo b > $V/slot; echo a > $V/trial; broken b; sh $U/b/session.sh b hand; state slot a; no_trial
unpacked b; plan "action update"; sh $U/a/session.sh a hand; reboots 1; state slot b''',
    "the scripts beside the slots follow a good release": r'''
D=$R/mnt/us/documents; mkdir -p $U/a/top "$D"; : > "$D/Try KandleOS.sh"; echo mine > "$D/book.epub"
echo new > $U/a/top/try.sh; echo tile > $U/a/top/KandleOS.sh; cp $U/install.sh $U/a/top/
plan "exit 1"; hook; ! grep -qx new $U/try.sh || die "replaced by a release that never worked"
reboot_ 2; echo 0 > $V/fails; plan "action stock"; hook
is try.sh "$(cat $U/try.sh)" new; is tile "$(cat $D/KandleOS.sh)" tile
is documents "$(ls $D | tr '\n' ,)" "KandleOS.sh,book.epub,"; [ ! -e $U/try.sh.new ] || die "half file left"''',
    "pictures": r'''
art=$U/a/koreader/plugins/kandleos.koplugin/art/boot; mkdir -p $art; for n in tap opening amazon; do echo x > $art/$n.png; done
printf '#!/bin/sh\necho "fbink $*" >> %s\n' $R/calls > $U/a/koreader/fbink; chmod +x $U/a/koreader/fbink
plan "action stock"; hook; until_ "grep -q 'fbink.*amazon.png' $R/calls"
is pictures "$(grep -o '[a-z]*\.png' $R/calls | uniq | tr '\n' ,)" "tap.png,opening.png,amazon.png,"; quiet '^eips'
# an fbink without images, as the engine ships it: eips draws, and writes no words over the picture
printf '#!/bin/sh\nexit 1\n' > $U/a/koreader/fbink; reboot_ 9; : > $R/calls; plan "action stock"; hook
until_ "grep -q '^eips -f -g .*amazon.png' $R/calls"; sleep 1; quiet '^eips 1 1'
grep -q '^eips -f -g .*tap.png' $R/calls && grep -q '^eips -g .*opening.png' $R/calls || die "not drawn by eips"
# no picture, or an empty one: the words, over all of the row
rm $art/tap.png; : > $art/opening.png; reboot_ 10; : > $R/calls; plan "action stock"; hook
until_ "grep -q '^eips 1 1 Starting KandleOS' $R/calls"; grep -q '^eips 1 1 KandleOS. Tap for Amazon' $R/calls || die "no words"
is "row width" "$(grep -m1 '^eips 1 1 ' $R/calls | cut -c10- | awk '{ print length($0) }')" 64
# a drawing that hangs holds nothing up
printf '#!/bin/sh\nsleep 30\n' > $U/a/koreader/fbink; reboot_ 2; : > $R/calls; plan "action stock"
t=$(date +%s); hook; [ $(($(date +%s) - t)) -lt 15 ] || die "waited for a drawing"; launches 1''',
    "app mode beside the hook": r'''
sh $U/install.sh on >/dev/null || die install; : > $R/calls; plan "action stock"
sh $U/try.sh >/dev/null || die failed; free; launches 1; called "$HOME_"; untouched; state mode on
# and the next start is the hook's
reboot_ 2; hook; launches 2''',
    "app mode without a saved slot, then the hook": r'''
rm $V/slot; : > $V/mode; plan "action reboot" "action stock"; sh $U/try.sh >/dev/null || die failed; free; reboots 1
echo on > $V/mode; reboot_ 2; hook; launches 2; state slot a''',
    "switched to the hook after two failures": r'''
echo 2 > $V/fails; hook; launches 0; called "did not start twice"
plan "action reboot" "action stock"; sh $U/try.sh >/dev/null || die failed; free; reboots 1; state fails 0
reboot_ 2; hook; launches 2''',
    "power off from app mode": r'''
# Amazon's interface is woken only after the stop has begun
order() { grep -E "^$1|enable\$|^killall -CONT|^start |appmgrd start" $R/calls | sed 's/com.lab126.//' | tr '\n' ,; }
stub poweroff <<'E'
( sleep 0.3; kill $(pgrep -f "^/bin/sh $KANDLE_ROOT/var/tmp/kandleos-session.sh a") ) &
E
export KANDLE_PAUSE=2; plan "action off"; sh $U/try.sh >/dev/null || die failed; until_ "grep -q '^poweroff' $R/calls"; free; quiet '^reboot'
is "order" "$(order poweroff)" "killall -CONT volumd,poweroff ,killall -CONT volumd awesome,start statusbar,start scanner,lipc-set-prop pillow disableEnablePillow enable,"
# a restart that never comes: back to the library
: > $R/calls; export KANDLE_PAUSE=0; plan "action reboot"; sh $U/try.sh >/dev/null || die failed; until_ "grep -q '^reboot' $R/calls"; free
is "order" "$(order reboot)" "killall -CONT volumd,reboot ,killall -CONT awesome,killall -CONT volumd awesome,start statusbar,start scanner,lipc-set-prop pillow disableEnablePillow enable,lipc-set-prop appmgrd start app://com.lab126.booklet.home,"''',
    "wakes a sleeping powerd": r'''
echo screenSaver > $R/powerd; hook; launches 1; is "wake presses" "$(grep -c 'powerButton 1' $R/calls)" 1
# the boot signal itself puts it to sleep
reboot_ 2; : > $R/calls; : > $R/cleanup-sleeps; hook; is "wake presses" "$(grep -c 'powerButton 1' $R/calls)" 1
is "powerd at the end" "$(cat $R/powerd)" active
# never pressed while awake: that would put it to sleep
reboot_ 3; rm $R/cleanup-sleeps; : > $R/calls; hook; quiet powerButton''',
    "app mode sends no boot signals": r'''
: > $R/cleanup-sleeps; sh $U/try.sh >/dev/null || die failed
until_ "grep -q 'done$' $U/data/try.log"; launches 1; quiet bootSplashCleanup; quiet bootactions; quiet powerButton
grep -q "powerd: active" $U/data/try.log || die "state not logged"''',
    "asleep at hand-back": r'''
plan "sleepy stock"; sh $U/try.sh >/dev/null || die failed; free
presses 1; is "powerd at the end" "$(cat $R/powerd)" active; called "$HOME_"
logged screenSaver "before give_back"; logged screenSaver "after give_back"; logged active "handing back"''',
    "active at hand-back": r'''
sh $U/try.sh >/dev/null || die failed; free
presses 0; logged active "before give_back"; logged active "after give_back"; logged active "handing back"''',
    "asleep from the hand-back itself": r'''
: > $R/blanket-sleeps; hook; presses 1; is "powerd at the end" "$(cat $R/powerd)" active
logged active "before give_back"; logged screenSaver "after give_back"''',
    "asleep at hand-back from the hook": r'''
plan "sleepy stock"; hook; presses 1; logged screenSaver "before give_back"; logged active "handing back"''',
    "wakes without a log": r'''
mkdir $U/data/try.log; plan "sleepy stock"; hook
presses 1; is "powerd at the end" "$(cat $R/powerd)" active''',
    # someone wakes the device while the log is being synced: a press after that would put it to sleep
    "press does not wait for the log": r'''
stub sync <<'E'
if tail -n 1 $KANDLE_ROOT/mnt/us/kandleos/data/try.log 2>/dev/null | grep -q "waking it"; then
    echo active > $KANDLE_ROOT/powerd
fi
E
plan "sleepy stock"; hook; presses 1
is "powerd at the end" "$(cat $R/powerd)" active''',
    "no press on restart or power off": r'''
plan "sleepy reboot"; hook; called '^reboot'; presses 0
reboot_ 2; echo active > $R/powerd; plan "sleepy off"; hook; called '^poweroff'; presses 0''',
    "no press on a kill signal": r'''
plan run; sh -e $R/hook.sh & job=$!
until_ running
echo screenSaver > $R/powerd; kill $(pgrep -f "^/bin/sh $R/var/tmp/kandleos-session.sh a"); wait $job; gone; presses 0''',
    "killed supervisor closes Add books": r'''
stub iptables </dev/null
mkdir -p $U/data/cache $R/books; : > $R/books/.kandle-upload-ab-1.part; : > $R/books/kept.epub
printf '8781\n%s\n' $R/books > $U/data/cache/kandleos-receive
sh $U/a/session.sh restore
called '^iptables -D INPUT -p tcp --dport 8781 '; called '^iptables -D OUTPUT -p tcp --sport 8781 '
[ ! -e $R/books/.kandle-upload-ab-1.part ] && [ -e $R/books/kept.epub ] || die "half file left or a book gone"
[ ! -e $U/data/cache/kandleos-receive ] || die "note left"''',
    "killed supervisor wakes too": r'''
plan run; sh -e $R/hook.sh & job=$!
until_ running
echo screenSaver > $R/powerd; kill -9 $(pgrep -f "^/bin/sh $R/var/tmp/kandleos-session.sh a"); wait $job; presses 1''',
    "try survives a dropped connection": r'''
plan run; sh $U/try.sh >/dev/null || die failed
until_ running
super=$(pgrep -f "^/bin/sh $R/var/tmp/kandleos-session.sh a")
kill -HUP $super; sleep 0.5; running || die "stopped by HUP"
sh $U/uninstall.sh >/dev/null && die "removed while running"; [ -e $U/a/session.sh ] || die "release deleted"
kill -9 $super
until_ "grep -q '$HOME_' $R/calls"; free; gone; called 'killall -CONT'; called 'start statusbar'; untouched
''',
    "try twice": r'''
plan run; export KANDLE_SETTLE=1
sh $U/try.sh >/dev/null || die failed
sh $U/try.sh >/dev/null && die "second start accepted"    # no reader exists yet
until_ running; sleep 0.5; launches 1; quiet "$HOME_"
kill -9 $(pgrep -f "^/bin/sh $R/var/tmp/kandleos-session.sh a")
until_ "grep -q '$HOME_' $R/calls"; gone
# once it has ended, it can be started again
plan "action stock"; export KANDLE_SETTLE=0
until_ 'sh $U/try.sh >/dev/null'
until_ '[ $(grep -c "$HOME_" $R/calls) = 2 ]'; launches 2''',
    "try refusals": r'''
export KANDLE_SHOW=0
: > $FLAG; sh $U/try.sh >/dev/null && die "started with passcode"; rm $FLAG
called '^eips 1 1 KandleOS: not started'; called '^eips 1 2 Turn off the passcode'; grep -q passcode $U/data/try.log || die "not in the log"
plan run; (cd $U/a/koreader && exec ./reader.lua) & other=$!
until_ running
sh $U/try.sh >/dev/null && die "started beside KOReader"
quiet '^stop'; kill $other
[ -z "$(ls -d $R/var/tmp/*.lock 2>/dev/null)" ] || die "a refusal left the lock"''',
    "update switches slots": r'''
unpacked b; : > $FLAG; : > $V/pin-ok; echo 1 > $V/fails; plan "action update" "action stock"
hook; launches 1; reboots 1; quiet '^poweroff'; state slot b; state trial a; state fails 0; ran a; gone
[ -e $U/b/switched ] || die "not marked as switched to"
[ -e $FLAG ] || die "passcode not put back before restarting"; is action "$(cat $R/var/tmp/kandleos.action)" reboot
reboot_ 2; hook; launches 2; ran b; state slot b; state fails 0; no_trial''',
    "update from b to a": r'''
release b; echo b > $V/slot; unpacked a; plan "action update" "action stock"
hook; ran b; state slot a; state trial b; state fails 0; reboots 1
reboot_ 2; hook; ran a; no_trial''',
    "update: a release that fails its first start goes back and stays back": r'''
unpacked b; broken b; plan "action update" "action stock"
hook; state slot b
reboot_ 2; hook; launches 4; called "crashed three times"; state slot b; state trial a; state fails 1
reboot_ 3; hook; launches 5; ran a; state slot a; state fails 0; no_trial
reboot_ 4; hook; launches 6; ran a; state slot a''',
    "update: a release that hangs before the supervisor goes back": r'''
unpacked b; plan "action update" "action stock"; hook
rm $U/b/koreader/reader.lua
reboot_ 2; hook; called "KandleOS is incomplete"; launches 1
reboot_ 3; hook; launches 2; ran a; state slot a; no_trial''',
    "update: the other slot is not complete": r'''
n=1
for part in ready release session.sh koreader/reader.lua; do
    n=$((n + 1)); reboot_ $n; rm -rf $U/b; unpacked b; rm $U/b/$part; : > $R/calls; plan "action update" "action stock"
    hook; launches 2; reboots 0; ran a; state slot a; state fails 0; no_trial
    [ ! -e $U/b/switched ] || die "marked without a switch"
done
# no other slot at all
rm -rf $U/b; reboot_ 9; : > $R/calls; plan "action update" "action stock"; hook; launches 2; reboots 0; state slot a''',
    "update without a working screen is a crash": r'''
unpacked b; plan early; hook; launches 3; reboots 0; state slot a; no_trial; called "crashed three times"''',
    "update with the hook not set to stay": r'''
unpacked b; echo once > $V/mode; plan "action update" "action stock"
hook; reboots 1; state slot b; state trial a; state mode off
# the start after it is Amazon's, and so is every one with the hook off or testing USB
reboot_ 2; hook; launches 1; state trial a
reboot_ 3; echo usb > $V/mode; export KANDLE_USB=1; hook; launches 1; state slot b; state trial a
sh $U/try.sh >/dev/null || die failed; until_ "grep -q 'done$' $U/data/try.log"; launches 2; ran b; no_trial''',
    "update in app mode": r'''
unpacked b; printf '0.2.0\n1800000000\n' > $V/tried-hand; : > $V/mode; plan "action update" "action stock"
sh $U/try.sh >/dev/null || die failed; until_ '[ $(grep -c "^reader " $R/calls) = 2 ]'; free
# the new release opens by itself, and has its start although it was tried once before
untouched; ran b; state slot b; no_trial; [ -e $U/b/switched ] || die "not marked"''',
    "update in app mode: a release that works stays": r'''
unpacked b; echo b > $V/slot; echo a > $V/trial; plan "action stock"
sh $U/try.sh >/dev/null || die failed; until_ "grep -q 'done$' $U/data/try.log"; ran b; state slot b; no_trial''',
    "update in app mode: a release that fails is undone": r'''
unpacked b; broken b; echo b > $V/slot; echo a > $V/trial
sh $U/try.sh >/dev/null || die failed; until_ "grep -q 'done$' $U/data/try.log"
launches 3; state slot a; no_trial; grep -q "back to a" $U/data/try.log || die "not logged"''',
    # its supervisor cannot run at all, so it cannot undo itself
    "update in app mode: a release with a broken supervisor has one start": r'''
unpacked b; echo 'if' > $U/b/session.sh; echo b > $V/slot; echo a > $V/trial
sh $U/try.sh >/dev/null || die failed; free; launches 0; state slot b; state trial a
sh $U/try.sh >/dev/null || die failed; free; launches 1; ran a; state slot a; no_trial
grep -q "back to a" $U/data/try.log || die "not logged"''',
    "update in app mode: a release that lost a file is undone": r'''
unpacked b; rm $U/b/koreader/reader.lua; echo b > $V/slot; echo a > $V/trial
sh $U/try.sh >/dev/null || die failed; until_ "grep -q 'done$' $U/data/try.log"; launches 1; ran a; state slot a; no_trial''',
    "update in app mode: a second tap does not end the trial": r'''
unpacked b; echo b > $V/slot; echo a > $V/trial; plan run
sh $U/try.sh >/dev/null || die failed
sh $U/try.sh >/dev/null && die "second start accepted"
state slot b; state trial a; until_ running
kill -9 $(pgrep -f "^/bin/sh $R/var/tmp/kandleos-session.sh b"); until_ "grep -q '$HOME_' $R/calls"''',
    "install keeps the way back of a release on trial": r'''
unpacked b; broken b; echo b > $V/slot; echo a > $V/trial; echo 0 > $V/fails
sh $U/install.sh once >/dev/null || die install; state trial a; state slot b; state fails 0
reboot_ 2; hook; launches 3; state slot b; state trial a
sh $U/install.sh once >/dev/null || die "second install"; state trial a; state fails 1
reboot_ 3; plan "action stock"; hook; launches 4; ran a; state slot a; no_trial''',
    # DEVELOPING.md: after a USB package, delete the other slot and install again
    "install after the new slot was deleted": r'''
echo b > $V/slot; echo a > $V/trial; echo 2 > $V/fails
sh $U/install.sh once >/dev/null || die install; state slot a; state fails 0; no_trial''',
    "install goes back from a release on trial that lost a file": r'''
unpacked b; rm $U/b/koreader/reader.lua; echo b > $V/slot; echo a > $V/trial
sh $U/install.sh once >/dev/null || die install; state slot a; no_trial; reboot_ 2; hook; launches 1; ran a''',

    "install takes a newer USB package over the update": r'''
unpacked b; broken b; echo b > $V/slot; usb 1900000000
sh $U/install.sh once >/dev/null || die install; state slot a; reboot_ 2; hook; launches 1; ran a''',
    "try takes a newer USB package over the update": r'''
unpacked b; broken b; echo b > $V/slot; usb 1900000000
sh $U/try.sh >/dev/null || die failed; until_ "grep -q 'done$' $U/data/try.log"; launches 1; ran a; state slot a''',
    "install keeps an update that is not older": r'''
# the package the update was made from is still in a/
unpacked b; echo b > $V/slot; usb 1700000000
sh $U/install.sh once >/dev/null || die install; state slot b
# an update that was unpacked into a/ and gave way: newer, but not from USB
rm $U/a/usb; printf '0.3.0\n1900000000\n' > $U/a/release
sh $U/install.sh once >/dev/null || die install; state slot b
# and one still waiting to be switched to
unpacked b; echo a > $V/slot; rm $U/a/release; sh $U/install.sh once >/dev/null || die install; state slot a''',
    "an incomplete release is not selected": r'''
for file in koreader/reader.lua session.sh; do
    release b; rm $U/b/$file; echo b > $V/slot
    sh $U/install.sh once >/dev/null || die install; state slot a
done
release b; rm $U/b/koreader/reader.lua; echo b > $V/slot
sh $U/try.sh >/dev/null || die failed; until_ "grep -q 'done$' $U/data/try.log"; launches 1; ran a; state slot a''',
    "install needs only the release it selects": r'''
# a power cut during an update from b: a/ is gone
unpacked b; echo b > $V/slot; rm -r $U/a
sh $U/install.sh on >/dev/null || die "refused"; state slot b; state mode on; reboot_ 2; hook; launches 1; ran b''',
    "no way back to a release that lost a file": r'''
unpacked b; rm $U/a/koreader/reader.lua; echo b > $V/slot; echo a > $V/trial; echo 1 > $V/fails
hook; launches 1; ran b; state slot b; no_trial    # its second chance, and it worked''',
    "no way back to a lost release: two failures": r'''
unpacked b; broken b; rm $U/a/session.sh; echo b > $V/slot; echo a > $V/trial; echo 1 > $V/fails
hook; launches 3; state slot b; state trial a; state fails 2
reboot_ 2; hook; launches 3; called "did not start twice"''',
    "update in app mode: no way back to a release that lost a file": r'''
unpacked b; broken b; rm $U/a/koreader/reader.lua; echo b > $V/slot; echo a > $V/trial
sh $U/try.sh >/dev/null || die failed; until_ "grep -q 'done$' $U/data/try.log"; launches 3; state slot b; state trial a''',
    "a tapped install that was cut off": r'''
export KANDLE_SHOW=0
cut() { head -n $1 /repo/system/install.sh > $U/install.sh; }
failed() {
    : > $R/calls; sh $U/boot-tap.sh $1 >/dev/null && die "reported success ($1)"
    called 'NOT done'; quiet 'opens at every'; quiet 'ready '
}
cut 5; failed on; failed once; failed usb
echo on > $V/mode; failed off
# the mode is what was asked for, but the hook is not there
failed on
rm -r $V; sh $U/boot-tap.sh off >/dev/null || die "off without state"''',
    "default settings on a first start only": r'''
rm $U/data/settings.reader.lua; hook; cmp -s $U/settings.default.lua $U/data/settings.reader.lua || die "not seeded"
echo mine > $U/data/settings.reader.lua; reboot_ 2; plan "action stock"; hook
is settings "$(cat $U/data/settings.reader.lua)" mine
# an empty file, left by a power cut, with no backup: the defaults again, not KOReader's quickstart guide
: > $U/data/settings.reader.lua; rm -f $U/data/settings.reader.lua.old; reboot_ 9; plan "action stock"; hook
cmp -s $U/settings.default.lua $U/data/settings.reader.lua || die "an empty settings file stayed"
echo mine > $U/data/settings.reader.lua
# KOReader can restore its own backup: left to it
mv $U/data/settings.reader.lua $U/data/settings.reader.lua.old; reboot_ 3; hook
[ ! -e $U/data/settings.reader.lua ] || die "replaced the backup with the defaults"''',
    "time zone": r'''
hook; ! grep -q '^TZ=' $R/reader.env || die "TZ without a zone file"
: > $R/var/local/system/tz; reboot_ 2; plan "action stock"; hook; ! grep -q '^TZ=' $R/reader.env || die "empty zone file"
echo TZif > $R/var/local/system/tz; reboot_ 3; plan "action stock"; hook
grep -qx "TZ=:$R/var/local/system/tz" $R/reader.env || die "no TZ"''',
    "time zone chosen in KandleOS": r'''
echo TZif > $R/var/local/system/tz; echo '<+08>-8' > $U/data/kandle_tz; hook
grep -qx "TZ=<+08>-8" $R/reader.env || die "the choice is not exported"
echo 'AEST-10AEDT,M10.1.0,M4.1.0/3' > $U/data/kandle_tz; reboot_ 2; plan "action stock"; hook
grep -qx "TZ=AEST-10AEDT,M10.1.0,M4.1.0/3" $R/reader.env || die "a rule with summer time"
echo 'x; rm -rf $U' > $U/data/kandle_tz; reboot_ 3; plan "action stock"; hook
grep -qx "TZ=:$R/var/local/system/tz" $R/reader.env || die "a damaged line was exported"
: > $U/data/kandle_tz; reboot_ 4; plan "action stock"; hook
grep -qx "TZ=:$R/var/local/system/tz" $R/reader.env || die "an empty file"''',
}

# A power cut after each write of the start that goes back to the previous release.
for number in range(1, 9):
    CASES[f"update: power cut while going back, write {number}"] = f'''N={number}''' + r'''
unpacked b; broken b; echo b > $V/slot; echo a > $V/trial; echo 1 > $V/fails
for c in mv sync; do
    stub $c <<E
/bin/$c "\$@" || exit
echo . >> $R/writes
if [ \$(wc -l < $R/writes) -eq $N ]; then kill -9 -\$(cut -d ' ' -f 5 /proc/\$\$/stat); fi
exit 0
E
done
setsid sh -e $R/hook.sh & wait $!
rm $R/bin/mv $R/bin/sync
: > $R/calls; rm -f $R/reader.env; reboot_ 2; plan "action stock"; hook
launches 1; ran a; state slot a; state fails 0; no_trial'''

# A power cut after each single write of a switch: every process of the start dies at once, nothing tidies up.
CUTS = 24
for number in range(1, CUTS + 1):
    CASES[f"update: power cut after write {number:02}"] = f'''N={number}; LAST={CUTS}''' + r'''
unpacked b; plan "action update" "action stock"
for c in mv sync; do
    stub $c <<E
/bin/$c "\$@" || exit
[ "\$(cat $R/var/tmp/kandleos.action 2>/dev/null)" = update ] || [ -e $R/counting ] || exit 0
: > $R/counting; echo . >> $R/writes
if [ \$(wc -l < $R/writes) -eq $N ]; then : > $R/cut; kill -9 -\$(cut -d ' ' -f 5 /proc/\$\$/stat); fi
exit 0
E
done
setsid sh -e $R/hook.sh & wait $!
rm $R/bin/mv $R/bin/sync
[ $N != $LAST ] || [ ! -e $R/cut ] || die "raise CUTS: the switch has more writes than are cut"
slot=$(cat $V/slot); case $slot in a|b) ;; *) die "slot is '$slot'" ;; esac
[ $slot = a ] || { state trial a; state fails 0; }
: > $R/calls; rm -f $R/reader.env; reboot_ 2; plan "action stock"; hook
launches 1; ran $slot; state slot $slot; state fails 0; no_trial'''


def check_package(folder):
    target = package.build(folder)
    with zipfile.ZipFile(target) as z:
        names = set(z.namelist())
        assert "kandleos/KandleOS.sh" in names and "kandleos/a/top/try.sh" in names
        need = ["a/session.sh", "a/picture.sh", "a/release", "a/koreader/fbink",
                "a/koreader/plugins/kandleos.koplugin/kandle/update_key.lua",
                *(f"a/koreader/plugins/kandleos.koplugin/art/boot/{n}.png" for n in ("tap", "opening", "amazon")), "a/koreader/reader.lua", "a/koreader/luajit", "a/koreader/plugins/kandleos.koplugin/main.lua",
                "a/usb", "settings.default.lua", "README.txt", *package.SCRIPTS]
        missing = [n for n in need if f"kandleos/{n}" not in names]
        assert not missing, f"missing from the package: {missing}"
        assert all(n.startswith("kandleos/") and ".." not in n for n in names), "entries outside kandleos/"
        assert b"quickstart_shown_version" in z.read("kandleos/settings.default.lua")
        # unpacking it again must not replace anything of the person's
        assert not [n for n in names if n.startswith("kandleos/data/")], "the package has a data folder"
        # copies that compare size and time must see every file of a new package as changed
        dates = {time.mktime((*i.date_time, 0, 0, -1)) for i in z.infolist()}
        assert all(abs(d - time.time()) < 3600 for d in dates), "entries are not dated by the build"
        assert z.getinfo("kandleos/a/koreader/reader.lua").external_attr >> 16 & 0o111, "reader not executable"
        version, build = z.read("kandleos/a/release").decode().splitlines()
        assert version == package.VERSION and abs(int(build) - time.time()) < 3600, "release file"


def parse(data):
    """A .kandle file, read without release.py: signature, manifest, [(flag, path, sha, size, bytes or None)]."""
    magic, signature, length, rest = data.split(b"\n", 3)
    assert magic == b"KANDLEOS-UPDATE 1", magic
    manifest, payload = rest[:int(length)], rest[int(length):]
    lines = manifest.decode().split("\n")
    assert lines[0].startswith("version ") and lines[1].startswith("build ") and lines[-1] == "", "manifest head"
    files, at = [], 0
    for line in lines[2:-1]:
        sha, size, flag, path = line.split(" ", 3)
        assert flag in ("+", "="), line
        body = None
        if flag == "+":
            body, at = payload[at:at + int(size)], at + int(size)
        files.append((flag, path, sha, int(size), body))
    assert at == len(payload), "sizes do not add up"
    return base64.b64decode(signature, validate=True), manifest, files


def verified(folder, public, signature, manifest):
    """openssl on its own, with only the 32 bytes the Kindle holds."""
    der = bytes.fromhex("302a300506032b6570032100") + base64.b64decode(public)
    (folder / "pub.der").write_bytes(der)
    (folder / "sig").write_bytes(signature)
    (folder / "signed").write_bytes(b"KandleOS update 1\n" + manifest)
    return subprocess.run(["openssl", "pkeyutl", "-verify", "-pubin", "-keyform", "DER", "-inkey", folder / "pub.der",
                           "-rawin", "-in", folder / "signed", "-sigfile", folder / "sig"],
                          capture_output=True).returncode == 0


def quietly(function, *args, **kwargs):
    said = io.StringIO()
    with contextlib.redirect_stdout(said):
        value = function(*args, **kwargs)
    return value, said.getvalue()


def refusal(function, *args, **kwargs):
    try:
        quietly(function, *args, **kwargs)
    except (SystemExit, release.Refused) as error:
        return str(error)
    raise AssertionError(f"{function.__name__} did not refuse {args} {kwargs}")


def check_release(folder):
    # What a release says on GitHub: its own part of the changelog, and the version at hand has one.
    text = "# C\n\n## 1.0.0 (2026-12-28)\n\n- One.\n- Two.\n\n## 0.9.0 (2026-01-02)\n\n- Old.\n"
    assert release.changes("1.0.0", text) == ("2026-12-28", "- One.\n- Two.\n")
    assert release.changes("0.9.0", text)[1] == "- Old.\n"
    assert "says nothing about 1.0" in refusal(release.changes, "1.0", text)
    assert release.changes(package.VERSION)[1].startswith("- ")

    real = release.PUBLIC.read_bytes()
    keys, dist = folder / "keys", folder / "dist"
    key, public = keys / "update-key.pem", folder / "update_key.lua"
    assert "no signing key" in refusal(release.pack, dist=dist, key=key, public=public)
    said = quietly(release.keygen, key, public)[1]
    secret = key.read_bytes()
    assert key.stat().st_mode & 0o777 == 0o600 and keys.stat().st_mode & 0o777 == 0o700, "key permissions"
    said += quietly(release.keygen, key, public)[1]
    assert key.read_bytes() == secret, "keygen replaced the key"
    pub = release.public_in(public)
    assert pub and len(base64.b64decode(pub)) == 32 and public.read_text() == f'return "{pub}"\n'

    quietly(package.build, dist)
    target, warned = quietly(release.pack, dist=dist, key=key, public=public, version="0.2.0", build=1900000000)
    assert target.name == "kandleos-0.2.0-1900000000.kandle" and "Warning" not in warned, warned
    signature, manifest, files = parse(target.read_bytes())
    assert manifest.startswith(b"version 0.2.0\nbuild 1900000000\n")
    assert verified(folder, pub, signature, manifest), "openssl rejects the signature"
    assert not verified(folder, pub, signature, manifest.replace(b"build 1900000000", b"build 1900000001")), \
        "a changed byte still verifies"
    ours = "koreader/plugins/kandleos.koplugin/"
    for flag, path, sha, size, body in files:
        engine = (path.startswith("koreader/") and not path.startswith(ours)
                  and path != "koreader/update_once.marker")    # KOReader may remove it: always carried
        assert flag == ("=" if engine else "+"), f"{flag} {path}"
        assert body is None or hashlib.sha256(body).hexdigest() == sha, f"checksum of {path}"
    by_path = {f[1]: f for f in files}
    assert by_path["release"][4] == b"0.2.0\n1900000000\n"
    assert {"session.sh", "picture.sh", "koreader/reader.lua", ours + "main.lua"} <= by_path.keys()
    size = target.stat().st_size
    assert size < 8_000_000, f"the default package has grown to {size} bytes"
    # The same release as the USB package: the same paths and bytes, but for the build in "release".
    with zipfile.ZipFile(dist / f"kandleos-{package.VERSION}.zip") as z:
        usb = {n[len("kandleos/a/"):]: hashlib.sha256(z.read(n)).hexdigest()
               for n in z.namelist() if n.startswith("kandleos/a/") and n != "kandleos/a/usb"}
    assert usb.keys() == by_path.keys(), usb.keys() ^ by_path.keys()
    # (the engine only: other people may be editing the plugin while this runs)
    assert all(usb[p] == f[2] for p, f in by_path.items() if f[0] == "="), "another engine than the USB package's"

    # A changed byte in the files is caught by its checksum.
    bad = bytearray(target.read_bytes())
    bad[-1] ^= 1
    assert any(f[4] is not None and hashlib.sha256(f[4]).hexdigest() != f[2] for f in parse(bytes(bad))[2])

    full = quietly(release.pack, dist=dist, key=key, public=public, full=True, build=1900000002)[0]
    signature, manifest, files = parse(full.read_bytes())
    assert verified(folder, pub, signature, manifest) and all(f[0] == "+" for f in files)
    assert all(hashlib.sha256(f[4]).hexdigest() == f[2] for f in files)
    print(f"        package {size / 1e6:.1f} MB, with the engine {full.stat().st_size / 1e6:.1f} MB")

    # The private key stays in its folder: not in a package, the public file or anything said.
    seed = subprocess.run(["openssl", "pkey", "-in", key, "-outform", "DER"], capture_output=True, check=True).stdout[-32:]
    body = secret.split(b"\n")[1]
    for where, data in [("package", target.read_bytes()), ("full package", full.read_bytes()),
                        ("public key file", public.read_bytes()), ("output", (said + warned).encode())]:
        assert seed not in data and body not in data, f"the private key is in the {where}"
    assert [p.name for p in keys.iterdir()] == [key.name], "something else is left in the key folder"
    assert not [p for p in release.ROOT.rglob("*.pem") if ".dev" not in p.parts], "a key in the repo"

    # Another key's public half: the release could never be updated again, so no package is made.
    other = folder / "other.lua"
    quietly(release.keygen, folder / "other/key.pem", other)
    assert "does not belong" in refusal(release.pack, dist=dist, key=key, public=other)
    assert "version may hold" in refusal(release.pack, dist=dist, key=key, public=public, version="1 2")

    # The hook and the files to tap changed since the last USB package: warned, since no update carries them.
    with zipfile.ZipFile(dist / "kandleos-9.zip", "w") as z:
        z.writestr("kandleos/try.sh", "older")
    warned = quietly(release.pack, dist=dist, key=key, public=public)[1]
    assert "kandleos.conf" in warned and "taps/" in warned and "try.sh" not in warned, warned
    assert "no USB package" in quietly(release.pack, dist=folder / "empty", key=key, public=public)[1]
    assert release.PUBLIC.read_bytes() == real, "the test changed the real public key"


class Kindle(http.server.BaseHTTPRequestHandler):
    """Answers as kandle/receive_server.lua does."""
    code, space, got = "4321", True, None

    def log_message(self, *args):
        pass

    def answer(self, status, text="", location=None):
        self.send_response(status)
        if location:
            self.send_header("Location", location)
        self.send_header("Content-Length", str(len(text.encode())))
        self.send_header("Connection", "close")
        self.end_headers()
        self.wfile.write(text.encode())

    def do_POST(self):
        length = int(self.headers["Content-Length"] or 0)
        if self.headers["Host"] != "127.0.0.1:%d" % self.server.server_port or self.headers["Origin"]:
            return self.answer(403)
        if self.path == "/code":
            right = self.rfile.read(length) == f"code={self.code}".encode()
            return self.answer(303, location="/abc123") if right else self.answer(403, "That is not the code.")
        if self.path.startswith("/abc123/check?name="):
            return self.answer(200, "x") if self.space else self.answer(507, "There is not enough space on the Kindle.")
        if self.path.startswith("/abc123/upload?name="):
            Kindle.got = self.rfile.read(length)
            return self.answer(200, "x")
        self.answer(404)


def check_push(folder):
    folder.mkdir(parents=True, exist_ok=True)
    file = folder / "kandleos-0.2.0-1.kandle"
    file.write_bytes(b"KANDLEOS-UPDATE 1\n" + bytes(range(256)) * 4000)
    server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Kindle)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    address = f"127.0.0.1:{server.server_port}"
    try:
        assert "not the code" in refusal(release.push, address, "0000", file)
        assert Kindle.got is None
        seen = []
        release.push(f"http://{address}/", "4321", file, seen.append)
        assert Kindle.got == file.read_bytes() and seen[-1] == 100 and seen == sorted(seen), "bytes or progress"
        Kindle.got, Kindle.space = None, False
        assert "not enough space" in refusal(release.push, address, "4321", file)
        assert Kindle.got is None, "sent despite the refusal"
        assert "four digits" in refusal(release.push, address, "12", file)
        other = folder / "book.epub"
        other.write_bytes(b"PK")
        assert "not a KandleOS update" in refusal(release.push, address, "4321", other)
    finally:
        server.shutdown()
        server.server_close()
    assert "Could not reach" in refusal(release.push, address, "4321", file)


def main():
    start = time.time()
    only = sys.argv[1:]
    (run.DEV / "runs").mkdir(parents=True, exist_ok=True)
    work = Path(tempfile.mkdtemp(prefix="system-", dir=run.DEV / "runs"))
    failed = []
    try:
        cases = {name: body for name, body in CASES.items() if not only or name in only}
        for number, (name, body) in enumerate(cases.items()):
            (work / f"{number}.sh").write_text(LIB + body + "\n")
        script = ('for s in /repo/system/*.sh; do dash -n $s || exit 1; done\n'
                  # the cases have short time limits: all at once, they fail on a busy computer
                  "ls /work/*.sh | xargs -P 12 -I F sh -c 'b=${1%.sh}; timeout 40 dash $1 > $b.out 2>&1; echo $? > $b.rc' sh F")
        name = "kandle-system-" + uuid.uuid4().hex[:8]
        command = ["docker", "run", "--rm", "--pull=never", "--network", "none", "--name", name, "--user", "0",
                   "--entrypoint", "timeout", "-v", f"{ROOT / 'system'}:/repo/system:ro", "-v", f"{work}:/work",
                   run.image(), "180", "/bin/sh", "-c", script]
        try:
            result = subprocess.run(command, capture_output=True, text=True, timeout=200)
        except subprocess.TimeoutExpired:
            subprocess.run(["docker", "rm", "-f", name], capture_output=True)
            raise
        if result.returncode:
            sys.exit(result.stdout + result.stderr)
        for number, case in enumerate(cases):
            rc = work / f"{number}.rc"
            if not rc.exists() or rc.read_text().strip() != "0":
                failed.append(case)
                print(f"not ok  {case}\n{(work / f'{number}.out').read_text()}")
            else:
                print(f"ok      {case}")
        total = len(cases)
        for name, check in (("package", check_package), ("release", check_release), ("push", check_push)):
            if only and name not in only:
                continue
            if name != "push" and not (ROOT / ".dev/kindle" / package.KOREADER).is_file():
                print(f"skipped {name}: needs the Kindle's engine, {package.URL} in .dev/kindle/")
                continue
            total += 1
            try:
                (work / name).mkdir()
                check(work / name)
                print(f"ok      {name}")
            except (AssertionError, SystemExit, release.Refused) as error:
                failed.append(name)
                print(f"not ok  {name}: {error}")
    finally:
        shutil.rmtree(work, ignore_errors=True)
    print(f"{total - len(failed)}/{total} passed in {time.time() - start:.0f} s")
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
