#!/bin/sh
# Lock the session with the quickshell lock screen (~/.config/quickshell/lock).
# Starts quickshell first if it isn't running (through qs-supervise.sh, via
# niri so it gets its own scope, never a bare `qs`), then waits until niri
# confirms the lock (so swayidle's before-sleep is safe).
lock() { qs ipc call lock lock >/dev/null 2>&1; }

if ! lock; then
    niri msg action spawn -- "$HOME/.config/niri/scripts/qs-supervise.sh" >/dev/null 2>&1
    for _ in $(seq 50); do lock && break; sleep 0.1; done
fi

for _ in $(seq 30); do
    [ "$(qs ipc call lock isLocked 2>/dev/null)" = "true" ] && exit 0
    sleep 0.1
done
exit 1
