#!/bin/sh
# KandleOS supervisor. Runs from a copy in /var/tmp.
#   session.sh a|b        full mode: run KandleOS from that release, before Amazon's interface has started
#   session.sh a|b app    app mode: the same beside Amazon's interface, which waits (try.sh)
#   session.sh a|b hand   what try.sh did before 1.0.0: Amazon's interface was stopped, not at boot
#   session.sh restore [app]   put Amazon's things back after a supervisor that was killed
# The KANDLE_* variables exist for the tests only.
R=${KANDLE_ROOT:-}
PATH=${KANDLE_PATH:-/usr/sbin:/usr/bin:/sbin:/bin}
PROC=${KANDLE_PROC:-/proc}
V=$R/var/local/kandleos; U=$R/mnt/us/kandleos; T=$R/var/tmp/kandleos; D=$R/mnt/us/documents
FLAG=$R/var/local/system/userpasswdenabled
TICK=${KANDLE_TICK:-2}                 # seconds between checks
HANG=${KANDLE_HANG:-90}                # checks without a new beat: hung (about 3 minutes awake)
BEATS=${KANDLE_BEATS:-6}               # beats, and one tap, make a start good
KILL_WAIT=${KANDLE_KILL_WAIT:-10}
HOLD=${KANDLE_HOLD:-120}
PAUSE=${KANDLE_PAUSE:-10}
WAKE=${KANDLE_WAKE:-2}
READ=${KANDLE_READ:-4}
# What KOReader's own start script stops beside Amazon's interface: the status bar draws over us, the rest is memory.
JOBS="statusbar stored webreader kfxreader kfxview todo tmd rcm archive scanner"
APP=; [ "$2" = app ] && APP=1
pid=
down=    # set when the device may be shutting down, or a signal wants us gone quickly

step() { read t rest < $PROC/uptime; echo "$t session: $*"; sync; }    # to try.log when started by hand
asleep() { state=$(lipc-get-prop com.lab126.powerd state); case "$state" in screenSaver|readyToSuspend|suspended) return 0 ;; *) return 1 ;; esac; }
# In powerd's sleep states Amazon's deviced locks the touch panel, and KOReader hears only later changes.
# awake WHEN [LOG]: LOG is note where stdout is not try.log. The press is a toggle, so it follows the check
# at once, and it must not hang on the log opening.
awake() {
    if asleep; then
        lipc-set-prop -i com.lab126.powerd powerButton 1
        ${2:-step} "powerd said $state: waking it"; sleep $WAKE; asleep
    fi
    ${2:-step} "powerd: $state ($1)"
}
save() { echo "$2" > $V/$1.tmp && sync && mv -f $V/$1.tmp $V/$1 && sync; }

# An empty page with a clean flash. Waited for, but not for long: a drawing may hang.
wipe() {
    rm -f $T.wiped
    ( $R/var/tmp/fbink -q -f -k >/dev/null 2>&1 || eips -c >/dev/null 2>&1; true > $T.wiped ) &
    i=0; while [ ! -e $T.wiped ] && [ $i -lt 10 ]; do usleep 100000; i=$((i + 1)); done
    rm -f $T.wiped
}

give_back() {
    # Amazon's interface draws its bars first and its library after them: not over our last page.
    [ -z "$APP" ] || [ -n "$down" ] || wipe
    killall -CONT volumd awesome 2>/dev/null
    if [ -n "$APP" ]; then
        for job in $(cat $T.jobs 2>/dev/null); do start $job; done; rm -f $T.jobs
        lipc-set-prop com.lab126.pillow disableEnablePillow enable
        # Not on the way down.
        [ -n "$down" ] || lipc-set-prop com.lab126.appmgrd start app://com.lab126.booklet.home
    else
        lipc-set-prop com.lab126.blanket load screensaver
    fi
    if [ -f $V/passcode ]; then touch $FLAG && rm -f $V/passcode; fi
    rm -f $R/var/tmp/fbink $R/var/tmp/koreader.sh
}

# give_back, then wake before Amazon's interface starts: started while powerd sleeps, it may show the
# sleep screen. Also logged at boot, where nothing else writes try.log.
note() { step "$@" >> $U/data/try.log; }
hand_back() {
    # In a hurry nothing comes before give_back.
    [ -n "$down" ] || { asleep; note "powerd: $state (before give_back)"; }
    give_back
    asleep; note "powerd: $state (after give_back)"
    [ -n "$down" ] || awake "handing back" note
}

if [ "$1" = restore ]; then
    if killall reader.lua 2>/dev/null; then sleep 1; killall -9 reader.lua 2>/dev/null; fi
    # That also killed Add books' server before it could tidy up: do it from its note, as kandle/receive does.
    N=$U/data/cache/kandleos-receive
    if [ -f $N ]; then
        { read port; read dir; } < $N
        iptables -D INPUT -p tcp --dport $port -m conntrack --ctstate NEW,ESTABLISHED -j ACCEPT
        iptables -D OUTPUT -p tcp --sport $port -m conntrack --ctstate ESTABLISHED -j ACCEPT
        rm -f "$dir"/.kandle-upload-*.part $N
    fi
    hand_back
    exit 0
fi

SLOT=$1
HAND=$2
pidof reader.lua >/dev/null && exit 0    # another KOReader is running: touch nothing

alive() { [ -n "$pid" ] && [ -d /proc/$pid ] && ! grep -q '^State:.Z' /proc/$pid/status 2>/dev/null; }
stop_reader() {
    alive && kill $pid
    i=0; while alive && [ $i -lt $KILL_WAIT ]; do sleep 1; i=$((i + 1)); done
    alive && kill -9 $pid
}
# In the background: a drawing that hangs must not hold up Amazon's system.
# By hand no start-up counts failures, so a release on trial that gives up is undone here.
untry() {
    [ -n "$HAND" ] && [ "$(cat $V/slot 2>/dev/null)" = "$SLOT" ] || return
    old=$(cat $V/trial 2>/dev/null)
    case "$old" in a|b) [ -f $U/$old/session.sh ] && [ -f $U/$old/koreader/reader.lua ] && save slot $old && rm -f $V/trial && step "release $SLOT did not work: back to $old" ;; esac
}
# With a reason: KandleOS failed. Without: the person asked.
stock() {
    [ -z "$1" ] || untry
    if [ -n "$APP" ]; then    # the library is there at once; a reason needs time to be read
        [ -z "$1" ] || { eips 1 1 "$(printf '%-64s' "$1")" & sleep $READ; }
        exit 0
    fi
    ( sh $U/$SLOT/picture.sh amazon "Starting Amazon system." -f; [ -n "$1" ] && eips 1 1 "$(printf '%-64s' "$1")" ) &
    exit 0
}
# The other slot, unpacked and checked by the app: start it on trial. Each write leaves a release that starts.
# "switched" in the slot tells the app that this release has had its turn (kandle/update.lua).
switch() {
    new=a; [ $SLOT = a ] && new=b
    N=$U/$new
    # A trial still open means the other slot is the way back.
    [ ! -e $V/trial ] && [ -s $N/ready ] && [ -s $N/release ] && [ -f $N/session.sh ] && [ -f $N/koreader/reader.lua ] &&
        save fails 0 && rm -f $V/tried-hand && save trial $SLOT && save slot $new || return
    true > $N/switched; sync    # "true", not ":": a shell may end on a failed redirection of ":"
    return 0
}
# The scripts beside the slots become this release's, once it has proved itself. The start-up hook is not touched.
refresh() {
    for f in $U/$SLOT/top/*; do
        n=$U/${f##*/}
        [ -f "$f" ] && [ "$(cat "$f")" != "$(cat "$n" 2>/dev/null)" ] || continue
        cp "$f" "$n.new" && sync && mv -f "$n.new" "$n" && step "new ${f##*/}"
    done
    # What is tapped in Amazon's library, under its name before 1.0.0.
    if [ -f "$D/Try KandleOS.sh" ] && [ -f $U/KandleOS.sh ]; then
        cp $U/KandleOS.sh $D/KandleOS.sh && rm -f "$D/Try KandleOS.sh"
    fi
}
good() {
    save fails 0; step "good start"
    [ "$(cat $V/slot 2>/dev/null)" = "$SLOT" ] && rm -f $V/trial && [ -z "$ok" ] && refresh
    ok=1
}
# A second signal must not cut the cleanup short.
trap 'trap "" TERM INT HUP; stop_reader; hand_back' EXIT
trap 'down=1; exit 0' TERM INT HUP

export LC_ALL=en_US.UTF-8 KOREADER_DIR=$U/$SLOT/koreader KO_HOME=$U/data KANDLEOS_SUPERVISED=1
export STOP_FRAMEWORK=yes AWESOME_STOPPED=yes VOLUMD_STOPPED=yes EIPS_NO_SLEEP=yes
[ -z "$APP" ] || export STOP_FRAMEWORK=no KANDLEOS_APP=1
export EXT_FONT_DIR="/usr/java/lib/fonts;/mnt/us/fonts;/var/local/font/mnt;/mnt/us/linkfonts/fonts"
# The clock runs in UTC; Amazon writes the chosen zone here. Without this KOReader stamps and logs in UTC.
[ -s $R/var/local/system/tz ] && export TZ=:$R/var/local/system/tz
# The zone chosen in KandleOS (kandle/clock.lua saves its rule), so that a start's first lines are in it.
if [ -s $KO_HOME/kandle_tz ]; then
    read -r zone < $KO_HOME/kandle_tz
    case "$zone" in ''|*[!A-Za-z0-9+,./:\<\>-]*) ;; *) export TZ="$zone" ;; esac
fi

step "release $SLOT"; awake "at the start"
mkdir -p $V $KO_HOME
# Only on a first start: the package has no data folder, so that unpacking it again keeps the settings.
[ -s $KO_HOME/settings.reader.lua ] || [ -s $KO_HOME/settings.reader.lua.old ] ||
    cp $U/settings.default.lua $KO_HOME/settings.reader.lua
cd $KOREADER_DIR && [ -x reader.lua ] || stock "KandleOS is incomplete."
[ -f fbink ] && cp fbink $R/var/tmp/fbink && chmod 755 $R/var/tmp/fbink
# Never run: KOReader compares this copy with the original, and without it reports an update at every start.
[ -f koreader.sh ] && cp koreader.sh $R/var/tmp/koreader.sh

if [ -z "$HAND" ]; then    # what Amazon's framework_setup does at boot, so the power button works
    lipc-set-prop com.lab126.bootactions stop 1
    i=0; while status bootactions | grep -q running && [ $i -lt 20 ]; do usleep 100000; i=$((i + 1)); done
    lipc-send-event -r 5 com.lab126.hal bootSplashCleanup
fi
if [ -n "$APP" ]; then
    # As KOReader's start script does: with the window manager paused too, Amazon's bars are not drawn again.
    lipc-set-prop com.lab126.pillow disableEnablePillow disable
    killall -STOP awesome
    : > $T.jobs
    for job in $JOBS; do
        status $job 2>/dev/null | grep -q running && echo $job >> $T.jobs && stop $job
    done
else
    for m in splash screensaver; do lipc-set-prop com.lab126.blanket unload $m; done
    stop statusbar; stop kb
fi
awake "Amazon's parts stopped"
# Only now, and after what Amazon's interface was still drawing: before, its search bar came back over the picture.
# (In full mode the hook has drawn it.)
[ -z "$APP" ] || { usleep 500000; sh $U/$SLOT/picture.sh opening "Starting KandleOS." -f; } &

if [ -f $FLAG ]; then : > $V/passcode && sync && rm -f $FLAG; fi
if [ -e $R/usr/bin/otaupd ] || [ -e $R/usr/bin/otav3 ]; then    # updates not blocked: Wi-Fi off
    lipc-set-prop com.lab126.cmd wirelessEnable 0; stop otaupd; stop otav3
fi
P=$R/var/local/platform-metrics/pending-notifications    # an oversized file can hang a boot
[ -f $P ] && [ $(wc -c < $P) -gt 65536 ] && : > $P

crashes=0; first=0; restarts=0
while :; do
    rm -f $T.beat $T.touched $T.action
    killall -STOP volumd awesome
    [ -f $KO_HOME/crash.log ] && tail -c 500000 $KO_HOME/crash.log > $T.log && cp $T.log $KO_HOME/crash.log
    ./reader.lua >> $KO_HOME/crash.log 2>&1 & pid=$!
    step "reader started"
    last=; same=0; beats=0; ok=; ticks=0
    while alive; do
        sleep $TICK
        beat=$(cat $T.beat 2>/dev/null)
        if [ "$beat" != "$last" ]; then last=$beat; same=0; beats=$((beats + 1)); else same=$((same + 1)); fi
        [ -z "$ok" ] && [ $beats -ge $BEATS ] && [ -f $T.touched ] && { good; restarts=0; }
        [ $same -ge $HANG ] && stop_reader
        ticks=$((ticks + 1)); [ $ticks -eq 5 ] && { asleep; step "powerd: $state (10 s after the start)"; }
    done
    wait $pid; rc=$?; pid=
    action=$(cat $T.action 2>/dev/null)
    step "reader ended: code $rc, beats $beats, action ${action:-none}"
    [ -n "$action" ] && [ $beats -gt 0 ] && good    # asked for from a working screen
    if [ "$action" = update ] && [ $beats -gt 0 ]; then
        if switch; then
            step "update: release $new is next"
            # Beside Amazon's interface no restart is needed: try.sh starts it.
            [ -z "$APP" ] || { echo again > $T.action; exit 0; }
            action=reboot; echo reboot > $T.action    # try.sh reads it
        else
            step "update: not switched"
            continue    # start the reader again
        fi
    fi
    case "$action" in
        stock) stock ;;
        reboot|off)
            # Hold the job until shutdown stops it. The stop releases it: whether Amazon's interface
            # then shows during shutdown is untested.
            down=1; go=reboot; [ $action = off ] && go=poweroff
            if [ -n "$APP" ]; then
                # Amazon's interface stays quiet while it is stopped: woken first, it draws its bars over our last
                # page. The stop ends us too, and then all is given back. In case the stop waits for the paused
                # window manager, that goes on after a while; and if nothing stopped, the library comes back.
                killall -CONT volumd; $go
                sleep $PAUSE; killall -CONT awesome
                sleep $HOLD; down=; exit 0
            fi
            give_back    # no wake: the power button must not be pressed now
            $go; sleep $HOLD; exit 0 ;;
    esac
    if [ $rc -eq 85 ] && [ $beats -gt 0 ]; then    # KOReader asks to be restarted
        restarts=$((restarts + 1))
        [ $restarts -le 5 ] && continue    # a good start resets the count
        stock "KandleOS kept restarting."
    fi
    read up rest < $PROC/uptime; up=${up%.*}
    if [ $crashes -eq 0 ] || [ $((up - first)) -gt 600 ]; then first=$up; crashes=0; fi
    crashes=$((crashes + 1))
    [ $crashes -lt 3 ] || stock "KandleOS crashed three times."
done
