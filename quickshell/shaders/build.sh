#!/bin/sh
# Compile the shaders to .qsb (Qt's shader format). Run after editing a
# .frag.in; the .qsb files are committed so the shell needs no build step.
# `#include "film_common.glsl"` lines are inlined here.
cd "$(dirname "$0")" || exit 1
for src in *.frag.in; do
    out=${src%.in}
    awk '/^#include "/ { gsub(/"/, "", $2); while ((getline l < $2) > 0) print l; next } { print }' "$src" > "/tmp/qsb-$$-$out"
    qsb-qt6 --glsl "100 es,120,150" --hlsl 50 --msl 12 -o "$out.qsb" "/tmp/qsb-$$-$out" || exit 1
    rm -f "/tmp/qsb-$$-$out"
    echo "built $out.qsb"
done
