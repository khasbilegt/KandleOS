#!/bin/sh
# picture.sh NAME TEXT [-f]: shows kandleos.koplugin/art/boot/NAME.png on the whole screen (-f: with a clean flash).
# The engine's fbink is built without images, so Kindle's own eips draws. TEXT is only for when there is no picture
# to draw or nothing to draw it with: the picture has its own words.
# Callers run it in the background: nothing may wait for a drawing.
PATH=${KANDLE_PATH:-/usr/sbin:/usr/bin:/sbin:/bin}
K=$(dirname "$0")/koreader; P=$K/plugins/kandleos.koplugin/art/boot/$1.png
if [ -s $P ]; then
    $K/fbink -q $3 -g file=$P >/dev/null 2>&1 && exit 0
    eips $3 -g $P >/dev/null 2>&1; rc=$?
    echo "picture $1: eips -g ended with $rc"
    # What eips means by its other codes is not known, and words over a good picture are worse than none.
    [ $rc -ge 126 ] || exit 0
fi
# Padded: eips only writes over as many characters as it is given.
eips 1 1 "$(printf '%-64s' "$2")"
