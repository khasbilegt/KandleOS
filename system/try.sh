#!/bin/sh
# App mode: opens KandleOS from Amazon's running system, and goes back there when it is closed. Writes nothing
# to the system partition.
# From Amazon's library: tap "KandleOS" (tap.sh in documents/). Over SSH:  sh /mnt/us/kandleos/try.sh
R=${KANDLE_ROOT:-}
PATH=${KANDLE_PATH:-/usr/sbin:/usr/bin:/sbin:/bin}
PROC=${KANDLE_PROC:-/proc}
V=$R/var/local/kandleos; U=$R/mnt/us/kandleos; T=$R/var/tmp
FLAG=$R/var/local/system/userpasswdenabled
# One start at a time. Named for this boot, so a lock left by a power cut does not count.
L=$T/kandleos-try-$(cat $PROC/sys/kernel/random/boot_id).lock
LOG=$U/data/try.log    # on the storage and synced at each step, so a forced restart does not lose it
step() { echo "$(cut -d ' ' -f 1 $PROC/uptime) $*"; sync; }
# A tapped script has no terminal: the reason is drawn, over the library, which may draw over the first one.
line() { eips 1 $1 "$(printf '%-64s' "$2")"; }
no() {
    echo "Not started: $1"
    mkdir -p $U/data; echo "Not started: $1" > $LOG
    for i in 1 2 3; do line 1 "KandleOS: not started."; line 2 "$1"; sleep ${KANDLE_SHOW:-2}; done
    exit 1
}
busy() { echo "KandleOS is already starting or running. If it is not, restart the Kindle."; exit 1; }

if [ "$1" != run ]; then
    [ "$(id -u)" = 0 ] || no "run this as root."
    [ ! -d $L ] || busy    # nothing is drawn over it
    pidof reader.lua >/dev/null && no "KOReader is running. Close it first."
    # Without the start-up hook, nothing would put the passcode back after a power loss.
    [ -f $FLAG ] && no "Turn off the passcode in Amazon's settings first."
    mkdir $L 2>/dev/null || busy
    whole() { [ -f $U/$1/session.sh ] && [ -f $U/$1/koreader/reader.lua ]; }
    save() { echo "$2" > $V/$1.tmp && sync && mv -f $V/$1.tmp $V/$1 && sync; }
    mkdir -p $V; was=$(cat $V/slot 2>/dev/null); slot=$was
    case "$slot" in a|b) ;; *) slot=a ;; esac
    # By hand nothing counts failures, and a release on trial may never get as far as undoing itself. So it
    # has one start: if that did not end its trial, or files of it are gone, go back to the one before.
    old=$(cat $V/trial 2>/dev/null); this=; back=
    case "$old" in a|b) [ $old = $slot ] && old= ;; *) old= ;; esac
    if [ -z "$old" ]; then    # nothing on trial: choose as install.sh does
        build() { sed -n 2p $U/$1/release 2>/dev/null; }
        whole $slot || slot=a
        [ $slot = b ] && [ -f $U/a/usb ] && whole a && [ "$(build a)" -gt "$(build b)" ] 2>/dev/null && slot=a
        # Also when none was saved: the start-up hook opens nothing without it.
        [ "$slot" = "$was" ] || ! whole $slot || save slot $slot || { rmdir $L; no "cannot save state in /var/local."; }
    else
        this=$(cat $U/$slot/release 2>/dev/null); this=${this:-$slot}
        if { ! whole $slot || [ "$(cat $V/tried-hand 2>/dev/null)" = "$this" ]; } && whole $old &&
            save slot $old && rm -f $V/trial $V/tried-hand
        then
            back="release $slot did not work: back to $old"; slot=$old; this=
        fi
    fi
    whole $slot || { rmdir $L; no "the KandleOS files are incomplete."; }
    # An older release that this one gave way to.
    [ -n "$this" ] || grep -q 'restore \[app\]' $U/$slot/session.sh || { rmdir $L; no "this KandleOS is too old to be opened as an app."; }
    cp $U/$slot/session.sh $T/kandleos-session.sh && cp $U/try.sh $T/kandleos-try.sh &&
        { [ -z "$this" ] || save tried-hand "$this"; } ||
        { rmdir $L; no "could not copy the scripts."; }
    echo "Starting KandleOS. To come back, close it in its Settings."
    echo "Log: $LOG"
    # Keep running when the SSH connection drops or Amazon's library closes the tapped script.
    trap '' HUP
    run=sh; command -v setsid >/dev/null && run="setsid sh"
    mkdir -p $U/data
    { step "try: user $(id -u), start with: $run, shell $$, parent $PPID $(tr '\0' ' ' < /proc/$PPID/cmdline)"
      [ -z "$back" ] || step "$back"; } > $LOG 2>&1
    $run $T/kandleos-try.sh run $slot </dev/null >>$LOG 2>&1 &
    exit 0
fi

# Amazon's interface is not stopped: it waits, and is there again at once. Nothing restarts.
trap 'rmdir $L 2>/dev/null' EXIT
trap 'exit 0' TERM INT
sleep ${KANDLE_SETTLE:-2}    # the library draws once more when the tapped script has ended
/bin/sh $T/kandleos-session.sh $2 app || /bin/sh $T/kandleos-session.sh restore app
step done
rmdir $L
# Updated from inside: the new release is started the way a tap starts it.
[ "$(cat $T/kandleos.action 2>/dev/null)" = again ] && exec sh $U/try.sh    # not the copy: it is about to be replaced
