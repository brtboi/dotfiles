#!/bin/sh
# Starts the session's niri (systemd/niri.service.d/override.conf points
# niri.service here): the fork in ~/.local/bin if it's built, else Fedora's.
#
# Escape hatch (e.g. from a TTY if the fork won't start):
#   touch ~/.local/state/niri-stock     → next login uses Fedora's niri
fork="$HOME/.local/bin/niri"
if [ -x "$fork" ] && [ ! -e "$HOME/.local/state/niri-stock" ]; then
    exec "$fork" "$@"
fi
exec /usr/bin/niri "$@"
