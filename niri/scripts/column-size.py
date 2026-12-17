#!/usr/bin/env python3
# Step the focused column's width up or down a ladder of sizes, clamped at
# both ends (unlike switch-preset-column-width, which wraps). Only the
# focused column changes.
#   column-size.py bigger|smaller   1/3 -> 1/2 -> 2/3 -> full
#   column-size.py grow|shrink      1/3 -> 1/2 -> full
import json, subprocess, sys

mode = sys.argv[1] if len(sys.argv) > 1 else ""
if mode in ("bigger", "smaller"):
    STEPS = [1 / 3, 1 / 2, 2 / 3, 1.0]
elif mode in ("grow", "shrink"):
    STEPS = [1 / 3, 1 / 2, 1.0]
else:
    sys.exit("usage: column-size.py bigger|smaller|grow|shrink")

def niri(*args):
    return subprocess.run(["niri", "msg", *args], capture_output=True, text=True).stdout

grow = mode in ("grow", "bigger")
try:
    win = json.loads(niri("-j", "focused-window"))
    out = json.loads(niri("-j", "focused-output"))
    ratio = win["layout"]["tile_size"][0] / out["logical"]["width"]
except Exception:
    sys.exit(0)

# Next preset strictly bigger/smaller than the current width (with slack
# for gaps), so an in-between width like 2/3 steps to the right neighbor.
if grow:
    target = next((s for s in STEPS if s > ratio + 0.04), STEPS[-1])
else:
    target = next((s for s in reversed(STEPS) if s < ratio - 0.04), STEPS[0])

subprocess.run(["niri", "msg", "action", "set-column-width", f"{target * 100:.4f}%"])
