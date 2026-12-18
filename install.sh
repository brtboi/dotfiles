#!/usr/bin/env bash
# Symlink these configs into ~/.config. Existing non-symlink files are moved to *.bak.
# Usage: ./install.sh            (link configs only)
#        ./install.sh --packages (also dnf install packages.txt; needs sudo)
#        ./install.sh --keyd     (also install keyd/default.conf to /etc/keyd; needs sudo)
set -euo pipefail
DIR="$(cd "$(dirname "$0")" && pwd)"

if [[ "${1:-}" == "--packages" ]]; then
    sudo dnf install -y $(grep -v '^\s*#' "$DIR/packages.txt")
fi

if [[ "${1:-}" == "--keyd" ]]; then
    keyd check "$DIR/keyd/default.conf"
    sudo cp "$DIR/keyd/default.conf" /etc/keyd/default.conf
    sudo keyd reload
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

for d in niri waybar fuzzel quickshell kitty yazi; do link "$d"; done

# niri.service runs niri/scripts/niri-launch.sh (the fork if built, else Fedora's).
mkdir -p "$HOME/.config/systemd/user"
ln -sfn "$DIR/systemd/niri.service.d" "$HOME/.config/systemd/user/niri.service.d"

# App launcher entry for yazi (opens it in kitty).
mkdir -p "$HOME/.local/share/applications"
ln -sfn "$DIR/yazi/yazi.desktop" "$HOME/.local/share/applications/yazi.desktop"
mkdir -p "$HOME/.local/share/icons/hicolor/scalable/apps"
ln -sfn "$DIR/yazi/yazi-files.svg" "$HOME/.local/share/icons/hicolor/scalable/apps/yazi-files.svg"

# Material Symbols Rounded (icon font used by the quickshell bar)
FONT="$HOME/.local/share/fonts/MaterialSymbols/MaterialSymbolsRounded.ttf"
if [[ ! -f "$FONT" ]]; then
    mkdir -p "$(dirname "$FONT")"
    curl -fsSL -o "$FONT" \
        'https://github.com/google/material-design-icons/raw/master/variablefont/MaterialSymbolsRounded%5BFILL,GRAD,opsz,wght%5D.ttf'
    fc-cache -f >/dev/null
    echo "installed Material Symbols Rounded"
fi
mkdir -p "$HOME/Pictures/Screenshots"

if command -v niri >/dev/null; then
    niri validate -c "$DIR/niri/config.kdl"
fi
