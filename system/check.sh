#!/bin/sh
# Name: KandleOS check
# Author: KandleOS
# Changes nothing on the Kindle: it only reads, and writes one report to the Kindle's main folder.
# Copy it into documents/ and tap it in the Kindle's own library, or in KOReader long-press it > Execute shell script.
# The report holds no serial number, account, network name or book title.
PATH=/usr/sbin:/usr/bin:/sbin:/bin
ROOT=${KANDLE_ROOT:-}                       # set only by the tests
OUT=${KANDLE_OUT:-/mnt/us/kandle-report.txt}

say() { echo "$1: $2"; }
has() { [ -e "$ROOT$1" ] && echo yes || echo no; }
first() { head -n 1 "$ROOT$1" 2>/dev/null; }

model() {
    # Only the three model characters of the serial number are kept.
    sn=$(first /proc/usid)
    case "$sn" in
        '') code=unreadable ;;
        B*|9*) code=$(echo "$sn" | cut -c3-4) ;;
        *) code=$(echo "$sn" | cut -c4-6) ;;
    esac
    case "$code" in
        1Q0|1PX|1VD|21A|2BJ|2DK) name="Paperwhite 11" ;;
        1LG|219|2BH) name="Paperwhite 11 Signature" ;;
        33W|33X|346|349|3H3|3H5|3H8|3HA|3J5|3JS) name="Paperwhite 12" ;;
        *) name="not a Paperwhite 11 or 12 that KOReader knows" ;;
    esac
    say model "$code ($name)"
}

report() {
    echo "KandleOS device check 1"
    model
    say firmware "$(first /etc/prettyversion.txt)"
    say kernel "$(uname -r) $(uname -m)"
    say hard-float "$(has /lib/ld-linux-armhf.so.3)"
    say soft-float "$(has /lib/ld-linux.so.3)"
    grep -q 'androidboot.veritymode' "$ROOT/proc/cmdline" 2>/dev/null && v=yes || v=no
    say verity-in-cmdline "$v"
    say root-mount "$(awk '$2 == "/" { print $3, substr($4, 1, 2) }' "$ROOT/proc/mounts" 2>/dev/null | tr '\n' ';')"
    say storage-mount "$(awk '$2 == "/mnt/us" || $2 == "/mnt/base-us" { print $2, $3 }' "$ROOT/proc/mounts" 2>/dev/null | tr '\n' ';')"
    say upstart "$(initctl version 2>&1 | head -n 1)"
    say shell "$(ls -l "$ROOT/bin/sh" 2>/dev/null | sed 's/.*bin\/sh/sh/')"

    echo; echo "[start-up jobs]"
    for j in lab126_gui framework framework_setup kppmainapp statusbar kb bootactions x volumd kmc kandleos; do
        f=$ROOT/etc/upstart/$j.conf
        if [ -f "$f" ]; then
            say "$j" "$(grep -E '^ *(start on|stop on|task|respawn)' "$f" | sed 's/^ *//' | tr '\n' ';') now: $(status $j 2>&1 | head -n 1 | sed 's/, process.*//')"
        else
            say "$j" "no file"
        fi
    done
    echo; echo "[emit lines]"
    grep -n 'emit' "$ROOT/etc/upstart/functions" 2>/dev/null | head -n 20

    echo; echo "[state]"
    say otaupd "$(has /usr/bin/otaupd)"
    say otav3 "$(has /usr/bin/otav3)"
    say passcode-on "$(has /var/local/system/userpasswdenabled)"
    say ads-folder "$(has /mnt/us/system/.assets)"
    say blanket-modules "$(lipc-get-prop com.lab126.blanket load 2>/dev/null)"
    say eips "$(command -v eips)"
    say free-storage "$(df -h /mnt/us 2>/dev/null | tail -n 1 | awk '{ print $(NF-2) }')"
    say free-var-local "$(df -h /var/local 2>/dev/null | tail -n 1 | awk '{ print $(NF-2) }')"
    say memory "$(grep MemTotal "$ROOT/proc/meminfo" 2>/dev/null | tr -s ' ')"

    echo; echo "[apps]"
    say koreader "$(first /mnt/us/koreader/git-rev)"
    say kual "$(ls "$ROOT/mnt/us/documents" 2>/dev/null | grep -i -c kual) file(s)"
    say extensions "$(ls "$ROOT/mnt/us/extensions" 2>/dev/null | tr '\n' ' ')"
    say jailbreak-folders "$(for d in /var/local/kmc /var/local/mkk /mnt/us/mkk /mnt/us/libkh; do [ -e "$ROOT$d" ] && printf '%s ' $d; done)"

    echo; echo "[usb]"
    say drive-mode-modules "$(ls "$ROOT/sys/module" 2>/dev/null | grep -E -i 'g_file_storage|g_mass_storage|usb_f_mass' | tr '\n' ' ')"
    say gadget "$(ls "$ROOT/sys/kernel/config/usb_gadget" 2>/dev/null | tr '\n' ' ')"
    say mtp-program "$(ls "$ROOT/usr/bin" "$ROOT/usr/sbin" "$ROOT/usr/local/bin" 2>/dev/null | grep -i mtp | tr '\n' ' ')"

    echo; echo "[touch and buttons]"
    grep -E '^(N: Name|H: Handlers)' "$ROOT/proc/bus/input/devices" 2>/dev/null
    echo; echo "end of report"
}

if [ "$(uname -s)" = Darwin ]; then
    echo "This is the Mac. Copy this file to the Kindle and run it there. Nothing was done."; exit 1
elif [ -n "$ROOT" ] || [ -r /proc/usid ] || [ -d /mnt/us ]; then
    report > "$OUT" 2>&1 && sync && echo "Done. The report is $OUT" && sleep 4
else
    echo "This does not look like a Kindle ($(uname -s)). Nothing was done."; exit 1
fi
