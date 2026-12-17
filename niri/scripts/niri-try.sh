#!/bin/sh
# Try the niri fork in a window inside the current session, before logging
# in with it. Uses your niri config, minus the startup programs (bar,
# idle lock, polkit agent, ...) apart from the wallpaper.
#
# In the window, Ctrl stands in for Super (your real desktop keeps Super):
# Ctrl+Return = terminal, Ctrl+Alt+Left/Right = move column,
# Ctrl+Alt+Up/Down = move window to the workspace above/below.
#
#   niri-try.sh               the installed fork (~/.local/bin/niri)
#   niri-try.sh /path/niri    another build, e.g. ~/src/niri/target/release/niri
set -eu
dir="$HOME/.config/niri"
cfg="${XDG_RUNTIME_DIR:-/tmp}/niri-try.kdl"
bin="${1:-$HOME/.local/bin/niri}"

{
    sed -e '/^spawn\(-sh\)\{0,1\}-at-startup/d' \
        -e "s|^include \"\([^/~][^\"]*\)\"|include \"$dir/\1\"|" \
        -e 's|^input {|input {\n    mod-key-nested "Ctrl"|' \
        "$dir/config.kdl"
    echo 'spawn-sh-at-startup "swaybg -m fill -i ~/.config/niri/wallpaper.png"'
} > "$cfg"

"$bin" validate -c "$cfg" >/dev/null 2>&1 || { "$bin" validate -c "$cfg"; exit 1; }
exec "$bin" -c "$cfg"
