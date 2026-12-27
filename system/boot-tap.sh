#!/bin/sh
# Runs install.sh for the tappable files in taps/ and shows the result, since a tapped script has no terminal.
#   boot-tap.sh usb|once|on|off
R=${KANDLE_ROOT:-}
PATH=${KANDLE_PATH:-/usr/sbin:/usr/bin:/sbin:/bin}
U=$R/mnt/us/kandleos; LOG=$U/data/install.log
line() { eips 1 $1 "$(printf '%-64s' "$2")"; }    # over all of what was there
show() { line 1 "$1"; [ -n "$2" ] && line 2 "$2"; }
# One at a time: named for this boot, so a lock left by a power cut does not count.
L=$R/var/tmp/kandleos-tap-$(cat ${KANDLE_PROC:-/proc}/sys/kernel/random/boot_id).lock
mkdir $L 2>/dev/null || { show "KandleOS: already working. Please wait."; exit 0; }
trap 'rmdir $L' EXIT; trap 'exit 1' INT TERM HUP
show "KandleOS: working. Please wait."
mkdir -p $U/data
sh $U/install.sh "$1" > $LOG 2>&1; rc=$?
echo "install.sh $1: code $rc" >> $LOG
# A cut-off install.sh also ends with code 0: see that what was asked for is there.
V=$R/var/local/kandleos
if [ $rc = 0 ]; then
    if [ "$1" = off ]; then [ ! -d $V ] || [ "$(cat $V/mode 2>/dev/null)" = off ]
    else [ "$(cat $V/mode 2>/dev/null)" = "$1" ] && [ "$(cat $R/etc/upstart/kandleos.conf 2>/dev/null)" = "$(cat $U/kandleos.conf)" ]
    fi || { rc=4; echo "not done: install.sh ended early" >> $LOG; }
fi
sync
b=
case "$rc $1" in
    "0 off") a="KandleOS: off. Every restart opens Amazon." ;;
    "0 usb") a="KandleOS: ready for the USB test."; b="Unplug the cable, then restart the Kindle." ;;
    "0 on") a="KandleOS: opens at every start from now on."; b="Unplug the cable, then restart the Kindle." ;;
    0*) a="KandleOS: ready to start once."; b="Unplug the cable, then restart the Kindle." ;;
    4*) a="KandleOS: NOT done, a file is damaged."; b="Copy the kandleos folder again, then tap this." ;;
    3*) a="KandleOS: off, not ready yet."; b="Restart the Kindle, then tap this again." ;;
    *) a="KandleOS: off, NOT ready."; b="The reason is in kandleos/data/install.log." ;;
esac
echo "$a $b"
# Amazon's library may draw over the first one.
for i in 1 2 3; do show "$a" "$b"; sleep ${KANDLE_SHOW:-2}; done
exit $rc
