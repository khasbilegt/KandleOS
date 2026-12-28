#!/bin/sh
# Removes KandleOS: the start-up hook, its state, its folder and the files to tap. Books stay.
#   sh /mnt/us/kandleos/uninstall.sh
R=${KANDLE_ROOT:-}
PATH=${KANDLE_PATH:-/usr/sbin:/usr/bin:/sbin:/bin}
PROC=${KANDLE_PROC:-/proc}
V=$R/var/local/kandleos; U=$R/mnt/us/kandleos; HOOK=$R/etc/upstart/kandleos.conf
no() { echo "Not removed: $1"; exit 1; }

[ "$(id -u)" = 0 ] || no "run this as root."
[ -n "$KANDLEOS_SUPERVISED" ] && no "you are inside KandleOS. Choose Amazon's system first, then run this again."
if [ "$1" != copy ]; then    # this file is in the folder we delete
    cp "$0" $R/var/tmp/kandleos-uninstall.sh || no "could not copy the script."
    exec /bin/sh $R/var/tmp/kandleos-uninstall.sh copy
fi
cd /
for p in $(pidof reader.lua); do
    case "$(readlink /proc/$p/cwd)" in $U/*) no "KandleOS is running. Choose Amazon's system first." ;; esac
done
[ -d $V ] && echo off > $V/mode && sync

if [ -e $HOOK ] || [ -e $HOOK.new ]; then
    trap 'mntroot ro' EXIT
    trap 'exit 1' INT TERM HUP
    mntroot rw
    rm -f $HOOK $HOOK.new
    sync
    initctl reload-configuration
    mntroot ro
    trap - EXIT
    [ -e $HOOK ] && no "could not remove the start-up hook. KandleOS is switched off; nothing was deleted."
fi
if [ -f $V/passcode ]; then touch $R/var/local/system/userpasswdenabled || no "could not turn the passcode back on."; fi
rm -rf $V $U
D=$R/mnt/us/documents    # what tap.sh and taps/ are called there
rm -f "$D/KandleOS.sh" "$D/Try KandleOS.sh" "$D/KandleOS boot "[123]" - "*.sh "$D/KandleOS boot off.sh"
rm -f $R/var/tmp/kandleos*
sync
echo "KandleOS is removed. Your books are untouched. Restart the Kindle now."

opts=
while read -r dev mnt type o rest; do [ "$mnt" = / ] && opts=$o; done < $PROC/mounts
case ",$opts," in *,ro,*) ;; *) echo "The system partition is still writable; the restart puts that right." ;; esac
