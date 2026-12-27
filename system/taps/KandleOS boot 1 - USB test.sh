#!/bin/sh
# Name: KandleOS boot 1 - USB test
# Author: KandleOS
# Writes the start-up hook. The next restart waits a minute for the USB cable, then opens Amazon.
sh /mnt/us/kandleos/boot-tap.sh usb
