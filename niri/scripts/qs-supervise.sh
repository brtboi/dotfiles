#!/bin/sh
# Run Quickshell and bring it back whenever it goes away on its own: a
# crash (e.g. the Qt Wayland screen crash on monitor unplug or hot reload)
# or niri dropping the connection (protocol error), which exits with an
# ordinary error code. Only a deliberate stop is left alone: `pkill -x qs`
# (SIGTERM), Ctrl+C, or a clean exit 0. More than 5 restarts within 30 s
# gives up, so a broken config doesn't spin forever.
#
# Quickshell 0.3+ has its own crash handler that relaunches in place and
# pops up a "Quickshell has crashed" report window every time; turn it off
# so a crash just exits and we restart it here.
export QS_DISABLE_CRASH_HANDLER=1

recent=""
while :; do
    qs "$@"
    s=$?
    case $s in
        0|130|143) exit "$s" ;;   # clean exit, SIGINT, SIGTERM
    esac
    now=$(date +%s)
    recent=$(for t in $recent $now; do [ $((now - t)) -lt 30 ] && echo "$t"; done)
    if [ "$(echo "$recent" | wc -l)" -gt 5 ]; then
        echo "qs-supervise: quickshell keeps exiting ($s); giving up" >&2
        exit "$s"
    fi
    sleep 1
done
