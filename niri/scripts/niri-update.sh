#!/bin/sh
# Rebuild the niri fork and install it to ~/.local/bin (used from the next
# login on, via niri-launch.sh).
#
#   niri-update.sh            rebuild branch "mine" as it is
#   niri-update.sh v26.10     first move my commits onto that upstream release
#
# The fork: ~/src/niri, branch "mine" = an upstream release tag + my commits.
# Remotes: origin = github.com/brtboi/niri, upstream = github.com/niri-wm/niri.
set -eu
src="$HOME/src/niri"
cd "$src"

git fetch -q upstream --tags
base=$(git describe --tags --abbrev=0 mine)
newest=$(git tag --list 'v[0-9][0-9].*' --sort=-v:refname | head -1)

if [ $# -gt 0 ]; then
    git switch -q mine
    if ! git rebase --onto "$1" "$base" mine; then
        echo
        echo "Conflicts moving onto $1. Fix them in $src, 'git rebase --continue',"
        echo "then run niri-update.sh again (no argument)."
        exit 1
    fi
    base="$1"
elif [ "$newest" != "$base" ]; then
    echo "note: on $base; upstream's newest release is $newest (niri-update.sh $newest)"
fi

cargo build --release
install -Dm755 target/release/niri "$HOME/.local/bin/niri"
echo "installed $("$HOME/.local/bin/niri" --version) ($base + $(git rev-list --count "$base"..mine) commits)."
echo "Takes effect at the next login. Push the branch with: git -C $src push -f origin mine"
