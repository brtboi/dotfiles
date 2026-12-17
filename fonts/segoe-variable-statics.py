#!/usr/bin/env python3
"""Fixed-weight copies of Segoe UI Variable, so Linux apps (Firefox) get every weight.

    fonts/segoe-variable-statics.py [SegUIVar.ttf] [OUT_DIR]

Firefox on Linux only uses a variable font's named instances (Light,
Semilight, Regular, Semibold, Bold), so weight 500 falls back to Regular,
and the family names Windows 11 pages ask for ("Segoe UI Variable Text",
"... Display", "... Small") don't exist at all. This writes static fonts
for each of those families at 300 / 350 / 400 / 500 / 600 / 700, plus the
plain "Segoe UI Variable" family (Text optical size). The variable file
itself is then hidden from fontconfig (~/.config/fontconfig/fonts.conf),
so the statics are the only "Segoe UI Variable" left.

Defaults: ~/.local/share/fonts/windows/SegUIVar.ttf → ~/.local/share/fonts/windows-static/.
The fonts are Microsoft's, so they stay out of this repo; only the script is here.
"""
import os
import sys

from fontTools.ttLib import TTFont
from fontTools.varLib.mutator import instantiateVariableFont  # the newer instancer crashes on this font's GPOS

src = os.path.expanduser(sys.argv[1] if len(sys.argv) > 1 else "~/.local/share/fonts/windows/SegUIVar.ttf")
out = os.path.expanduser(sys.argv[2] if len(sys.argv) > 2 else "~/.local/share/fonts/windows-static")
os.makedirs(out, exist_ok=True)

FAMILIES = {   # family -> opsz
    "Segoe UI Variable": 10.5,
    "Segoe UI Variable Text": 10.5,
    "Segoe UI Variable Display": 36,
    "Segoe UI Variable Small": 5,
}
WEIGHTS = {300: "Light", 350: "Semilight", 400: "Regular", 500: "Medium", 600: "Semibold", 700: "Bold"}

for fam, opsz in FAMILIES.items():
    for wght, style in WEIGHTS.items():
        f = TTFont(src)
        f = instantiateVariableFont(f, {"wght": wght, "opsz": opsz})
        for t in ("STAT",):
            if t in f:
                del f[t]
        name = f["name"]
        # Keep only the names we set (drop the variable font's instance names).
        name.names = [r for r in name.names if r.nameID not in (1, 2, 3, 4, 6, 16, 17, 21, 22, 25) and r.nameID < 256]
        ribbi = style in ("Regular", "Bold")
        ps = (fam + "-" + style).replace(" ", "")
        for pid, eid, lang in ((3, 1, 0x409), (1, 0, 0)):
            name.setName(fam if ribbi else f"{fam} {style}", 1, pid, eid, lang)
            name.setName(style if ribbi else "Regular", 2, pid, eid, lang)
            name.setName(f"{ps};static", 3, pid, eid, lang)
            name.setName(f"{fam} {style}", 4, pid, eid, lang)
            name.setName(ps, 6, pid, eid, lang)
            name.setName(fam, 16, pid, eid, lang)
            name.setName(style, 17, pid, eid, lang)
        os2 = f["OS/2"]
        os2.usWeightClass = wght
        os2.fsSelection = (os2.fsSelection & ~0b1100001) | (0b100000 if style == "Bold" else 0b1000000 if style == "Regular" else 0)
        f["head"].macStyle = 1 if style == "Bold" else 0
        path = os.path.join(out, ps + ".ttf")
        f.save(path)
        print(path)
