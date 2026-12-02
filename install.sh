#!/usr/bin/env bash
# Symlink these configs into ~/.config. Existing non-symlink files are moved to *.bak.
# Usage: ./install.sh            (link configs only)
#        ./install.sh --packages (also dnf install packages.txt; needs sudo)
set -euo pipefail
DIR="$(cd "$(dirname "$0")" && pwd)"

if [[ "${1:-}" == "--packages" ]]; then
    sudo dnf install -y $(grep -v '^\s*#' "$DIR/packages.txt")
fi

link() {
    local src="$DIR/$1" dst="$HOME/.config/$1"
    if [[ -e "$dst" && ! -L "$dst" ]]; then
        mv "$dst" "$dst.bak.$(date +%s)"
        echo "backed up existing $dst"
    fi
    ln -sfn "$src" "$dst"
    echo "linked $dst -> $src"
}

for d in niri waybar fuzzel mako; do link "$d"; done
mkdir -p "$HOME/Pictures/Screenshots"

if command -v niri >/dev/null; then
    niri validate -c "$DIR/niri/config.kdl"
fi
