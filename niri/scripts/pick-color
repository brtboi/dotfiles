#!/bin/sh
# Pick a color anywhere on screen (niri's picker), copy its hex code to the
# clipboard, and show it in a notification.
out=$(niri msg pick-color) || exit 0
hex=$(printf '%s\n' "$out" | grep -oiE '#[0-9a-f]{6}' | head -1)
[ -n "$hex" ] || exit 0
printf '%s' "$hex" | wl-copy
notify-send -a "Color picker" -h "string:x-canonical-private-synchronous:pick-color" \
    "Copied $hex" "$(printf '%s\n' "$out" | grep -i rgb | head -1)"
