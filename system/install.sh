#!/bin/sh
# Installs the KandleOS start-up hook.
#   sh install.sh usb     the next start only waits a minute, to see whether the computer finds the storage
#   sh install.sh once    KandleOS on the next start only
#   sh install.sh on      KandleOS on every start
#   sh install.sh off     Amazon's system on every start; the hook stays and does nothing
R=${KANDLE_ROOT:-}
PATH=${KANDLE_PATH:-/usr/sbin:/usr/bin:/sbin:/bin}
PROC=${KANDLE_PROC:-/proc}
V=$R/var/local/kandleos; U=$R/mnt/us/kandleos; E=$R/etc/upstart
HOOK=$E/kandleos.conf
no() { echo "Not installed: $1"; exit 1; }
save() { echo "$2" > $V/$1.tmp && mv -f $V/$1.tmp $V/$1 && sync; }
same() { [ -f $2 ] && [ "$(cat $1)" = "$(cat $2)" ]; }
# The last line for "/" in the mount table is the one in force.
read_only() {
    opts=
    while read -r dev mnt type o rest; do [ "$mnt" = / ] && opts=$o; done < $PROC/mounts
    case ",$opts," in *,ro,*) return 0 ;; *) return 1 ;; esac
}

case "$1" in usb|once|on|off) ;; *) echo "Use: sh install.sh usb  (USB test on the next start)  or  sh install.sh once  (next start only)  or  sh install.sh on  (every start)  or  sh install.sh off"; exit 2 ;; esac
[ "$(id -u)" = 0 ] || no "run this as root."
if [ "$1" = off ]; then
    [ ! -d $V ] || save mode off || no "cannot save state in /var/local."
    echo "KandleOS is off. Every restart opens Amazon's system."; exit 0
fi

# A refusal below must not leave an earlier test armed.
[ ! -d $V ] || save mode off || no "cannot save state in /var/local."

[ -r $PROC/cmdline ] || no "cannot tell whether this Kindle verifies its system partition."
grep -q androidboot.veritymode $PROC/cmdline &&
    no "this Kindle checks its system partition at start-up, so adding a file could stop it from starting."
grep -qx 'start on n_ready and langpicker_ready and ekart_ready' $E/lab126_gui.conf 2>/dev/null ||
    no "Amazon's start-up job is not the one KandleOS was written for. It says: $(grep '^start on' $E/lab126_gui.conf 2>/dev/null)"
emits=$(grep -v '^[[:space:]]*#' $E/functions 2>/dev/null | grep 'initctl emit')
[ -n "$emits" ] && ! echo "$emits" | grep -qv -e '--no-wait' ||
    no "this firmware may stall at start-up while KandleOS holds it (its events wait for an answer)."
[ -e $R/usr/bin/otaupd ] || [ -e $R/usr/bin/otav3 ] &&
    no "Amazon's updates are not blocked. The jailbreak's update block must be in place first."
[ -e $R/lib/ld-linux-armhf.so.3 ] || no "this package needs a newer (hard float) firmware."
# Which release starts. A release still on trial keeps its way back: slot, trial and fails stay, while both are there.
whole() { [ -f $U/$1/session.sh ] && [ -f $U/$1/koreader/reader.lua ]; }
build() { sed -n 2p $U/$1/release 2>/dev/null; }
slot=$(cat $V/slot 2>/dev/null); old=$(cat $V/trial 2>/dev/null)
case "$slot$old" in ab|ba) whole $old || old= ;; *) old= ;; esac
# Files of the release on trial are gone: the way back is taken now, not dropped.
if [ -n "$old" ] && ! whole $slot; then slot=$old; old=; fi
if [ -z "$old" ]; then
    case "$slot" in a|b) whole $slot || slot=a ;; *) slot=a ;; esac
    # A USB package only replaces a/, and marks it "usb"; an update never does. Unpacked after the update
    # that is in b, it is the newer of the two.
    [ $slot = b ] && [ -f $U/a/usb ] && whole a && [ "$(build a)" -gt "$(build b)" ] 2>/dev/null && slot=a
fi
for f in $U/kandleos.conf $U/settings.default.lua $U/$slot/session.sh $U/$slot/koreader/reader.lua $U/$slot/koreader/plugins/kandleos.koplugin/main.lua; do
    [ -f $f ] || no "a file is missing: $f. Unpack the package again."
done
grep -qx 'end script' $U/kandleos.conf || no "kandleos.conf is incomplete. Unpack the package again."
[ -f $R/var/local/system/userpasswdenabled ] && [ ! -f $V/pin-ok ] &&
    no "Amazon's passcode is on and KandleOS has no PIN. Turn the passcode off first."

echo "Firmware: $(cat $R/etc/prettyversion.txt 2>/dev/null)"
echo "Storage (df):"; df -h $U 2>/dev/null | tail -n 1

# Off until everything is in place. last-boot keeps the hook from acting before the next start.
mkdir -p $V && save mode off && save last-boot "$(cat $PROC/sys/kernel/random/boot_id)" ||
    no "cannot save state in /var/local."
if [ -z "$old" ]; then
    save fails 0 && rm -f $V/trial && save slot $slot || no "cannot save state in /var/local."
fi

if ! same $U/kandleos.conf $HOOK; then
    trap 'mntroot ro' EXIT
    trap 'exit 1' INT TERM HUP
    mntroot rw && ! read_only || no "could not make the system partition writable."
    # Upstart ignores the temporary name; the rename puts the whole hook in place at once.
    cp $U/kandleos.conf $HOOK.new && chmod 644 $HOOK.new && same $U/kandleos.conf $HOOK.new && sync && mv -f $HOOK.new $HOOK
    written=$?
    rm -f $HOOK.new
    sync
    initctl reload-configuration
    mntroot ro
    trap - EXIT
    [ $written = 0 ] || no "could not write the start-up hook."
fi
read_only || { echo "Not installed: the system partition is still writable. KandleOS stays off. Restart the Kindle and run this again."; exit 3; }
same $U/kandleos.conf $HOOK || no "the start-up hook did not arrive intact. KandleOS stays off."
initctl status kandleos >/dev/null 2>&1 || { echo "Not installed: Upstart has not loaded the start-up hook. KandleOS stays off. Restart the Kindle and run this again."; exit 3; }
save mode $1 || no "cannot save state in /var/local."

if [ $1 = usb ]; then echo "Installed. Unplug the cable, then restart. That start waits a minute: connect the cable then. Amazon's system follows."
elif [ $1 = once ]; then echo "Installed. Unplug the cable, then restart. That start opens KandleOS, the one after it Amazon's system."
else echo "Installed. KandleOS opens at every start."; fi
echo "For Amazon's system: tap the screen while KandleOS is starting, or put a file named SAFE in the kandleos folder."
