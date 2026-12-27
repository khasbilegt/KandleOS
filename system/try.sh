#!/bin/sh
# Stage 1: run KandleOS once from a running Amazon system. Writes nothing to the system partition.
# From Amazon's library: tap "Try KandleOS" (tap.sh in documents/). Over SSH:  sh /mnt/us/kandleos/try.sh
# When KandleOS ends, the Kindle restarts into Amazon's system.
R=${KANDLE_ROOT:-}
PATH=${KANDLE_PATH:-/usr/sbin:/usr/bin:/sbin:/bin}
PROC=${KANDLE_PROC:-/proc}
LATER=${KANDLE_LATER:-15}
V=$R/var/local/kandleos; U=$R/mnt/us/kandleos; T=$R/var/tmp
FLAG=$R/var/local/system/userpasswdenabled
# One start at a time. Named for this boot, so a lock left by a power cut does not count.
L=$T/kandleos-try-$(cat $PROC/sys/kernel/random/boot_id).lock
LOG=$U/data/try.log    # on the storage and synced at each step, so a forced restart does not lose it
step() { echo "$(cut -d ' ' -f 1 $PROC/uptime) $*"; sync; }
powerd() { step "powerd: $(lipc-get-prop com.lab126.powerd state) ($1)"; }
no() { echo "Not started: $1"; exit 1; }

if [ "$1" != run ]; then
    [ "$(id -u)" = 0 ] || no "run this as root."
    pidof reader.lua >/dev/null && no "KOReader is running. Close it first."
    # Without the start-up hook, nothing would put the passcode back after a power loss.
    [ -f $FLAG ] && no "Amazon's passcode is on. Turn it off in Amazon's settings first."
    mkdir $L 2>/dev/null || no "KandleOS is already starting or running. If it is not, restart the Kindle."
    whole() { [ -f $U/$1/session.sh ] && [ -f $U/$1/koreader/reader.lua ]; }
    save() { echo "$2" > $V/$1.tmp && sync && mv -f $V/$1.tmp $V/$1 && sync; }
    slot=$(cat $V/slot 2>/dev/null)
    case "$slot" in a|b) ;; *) slot=a ;; esac
    # By hand nothing counts failures, and a release on trial may never get as far as undoing itself. So it
    # has one start: if that did not end its trial, or files of it are gone, go back to the one before.
    old=$(cat $V/trial 2>/dev/null); this=; back=
    case "$old" in a|b) [ $old = $slot ] && old= ;; *) old= ;; esac
    if [ -z "$old" ]; then    # nothing on trial: choose as install.sh does
        build() { sed -n 2p $U/$1/release 2>/dev/null; }
        was=$slot; whole $slot || slot=a
        [ $slot = b ] && [ -f $U/a/usb ] && whole a && [ "$(build a)" -gt "$(build b)" ] 2>/dev/null && slot=a
        [ $slot = $was ] || ! whole $slot || save slot $slot || { rmdir $L; no "cannot save state in /var/local."; }
    else
        this=$(cat $U/$slot/release 2>/dev/null); this=${this:-$slot}
        if { ! whole $slot || [ "$(cat $V/tried-hand 2>/dev/null)" = "$this" ]; } && whole $old &&
            save slot $old && rm -f $V/trial $V/tried-hand
        then
            back="release $slot did not work: back to $old"; slot=$old; this=
        fi
    fi
    whole $slot || { rmdir $L; no "the KandleOS files are incomplete."; }
    mkdir -p $V && cp $U/$slot/session.sh $T/kandleos-session.sh && cp $U/try.sh $T/kandleos-try.sh &&
        { [ -z "$this" ] || save tried-hand "$this"; } ||
        { rmdir $L; no "could not copy the scripts."; }
    echo "Starting KandleOS. To come back, choose Amazon's system in KandleOS, or restart the Kindle."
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

# The late looks (2 minutes: Amazon's interface takes that long to settle) run after the lock is gone, and
# keep no file open on the storage, so USB can still take it.
amazon() {
    step "starting Amazon interface"; start lab126_gui; powerd "after start lab126_gui"; step done; rmdir $L
    (cd /; for i in 1 2 3 4 5 6 7 8; do sleep $LATER; [ -f $LOG ] && powerd "$((i * LATER)) s after start lab126_gui" >> $LOG; done) >/dev/null 2>&1 &
}
trap 'trap "" TERM INT; amazon' EXIT
# An installed hook must not take over when Amazon's job starts again.
cat $PROC/sys/kernel/random/boot_id > $V/last-boot; sync
trap '' TERM    # stopping Amazon's interface must not stop us
step "stopping Amazon interface, powerd: $(lipc-get-prop com.lab126.powerd state)"
stop lab126_gui
sh $U/$2/picture.sh opening "Starting KandleOS." -f &
step "stopped, powerd: $(lipc-get-prop com.lab126.powerd state)"
sleep ${KANDLE_SETTLE:-2}
trap 'exit 0' TERM INT
/bin/sh $T/kandleos-session.sh $2 hand || /bin/sh $T/kandleos-session.sh restore
# Amazon's interface started a second time in one boot has left a white screen: restart the whole Kindle.
# Not with the hook armed, because then a restart would open KandleOS again.
case "$(cat $T/kandleos.action 2>/dev/null)" in reboot|off) exit 0 ;; esac    # asked for, and it did not happen
[ -e $R/etc/upstart/kandleos.conf ] && case "$(cat $V/mode 2>/dev/null)" in usb|once|on) exit 0 ;; esac
trap - EXIT    # the shutdown's signal must not start Amazon's interface
step "restarting the Kindle"
reboot && sleep ${KANDLE_HOLD:-120}
trap '' TERM INT; step "still here"; amazon
