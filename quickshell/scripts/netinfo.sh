#!/bin/sh
# Link speed and ping for the shell's Wi-Fi tooltip/page, every 2s while
# running (the shell runs it only while those are showing).
#   link:<Mbit/s>   Wi-Fi: negotiated tx rate with the router; Ethernet: port speed
#   ping:<ms>       round trip to 1.1.1.1, -1 if no reply
while :; do
    dev=$(ip route show default | awk '{print $5; exit}')
    if [ -d "/sys/class/net/$dev/wireless" ]; then
        iw dev "$dev" link | sed -n 's/.*tx bitrate: \([0-9.]*\).*/link:\1/p'
    else
        echo "link:$(cat "/sys/class/net/$dev/speed" 2>/dev/null)"
    fi
    p=$(ping -n -c1 -W2 1.1.1.1 2>/dev/null | sed -n 's/.*time=\([0-9.]*\).*/\1/p')
    echo "ping:${p:--1}"
    sleep 2
done
