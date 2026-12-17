#!/usr/bin/env python3
"""Snap-style resizing for niri's scrolling layout.

  niri-snap.py left|right   walk the focused window through
                         L¼ L⅓ L½ FULL R½ R⅓ R¼
                         (L = window on the left side of the screen, the column
                         to its right fills the rest; R = mirror image).
  niri-snap.py up|down      walk the focused window through TOP½ FULL BOTTOM½.
                         Going to a half pulls the column on the right into
                         this column to fill the other half; going to FULL
                         pushes that window back out to the right.

Add --dry-run to print the niri actions instead of running them.
"""
import json
import os
import re
import subprocess
import sys

H_STATES = [("L", 1 / 4), ("L", 1 / 3), ("L", 1 / 2), ("F", 1.0),
            ("R", 1 / 2), ("R", 1 / 3), ("R", 1 / 4)]
STATE_FILE = os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "niri-snap.json")
CONFIG = os.path.expanduser("~/.config/niri/config.kdl")
DRY = "--dry-run" in sys.argv


def niri_json(*args):
    return json.loads(subprocess.run(["niri", "msg", "-j", *args],
                                     check=True, capture_output=True, text=True).stdout)


def act(*args):
    if DRY:
        print("niri msg action", *args)
    else:
        subprocess.run(["niri", "msg", "action", *args], check=True)


def gaps():
    try:
        m = re.search(r"^\s*gaps\s+([\d.]+)", open(CONFIG).read(), re.M)
        return float(m.group(1)) if m else 16.0
    except OSError:
        return 16.0


def key_of(side, w):
    """Position on the L¼ … FULL … R¼ line (monotonic left→right)."""
    return {"L": w, "F": 1.0, "R": 2.0 - w}[side]


def pct(w):
    return f"{w * 100:.4f}%"


def load_state():
    try:
        return json.load(open(STATE_FILE))
    except (OSError, ValueError):
        return {}


def save_state(st):
    if not DRY:
        json.dump(st, open(STATE_FILE, "w"))


def horizontal(direction, win, cols, view_w, g):
    col = win["layout"]["pos_in_scrolling_layout"][0]
    tile_w = win["layout"]["tile_size"][0]
    expected = lambda w: (view_w - g) * w - g   # niri's proportion → pixels
    st = load_state()

    # Where are we now? Trust our record if the width still matches it.
    rec = st.get(str(win["id"]))
    if rec and abs(rec["px"] - tile_w) < 4:
        cur = rec["key"]
    else:
        frac = (tile_w + g) / (view_w - g)
        if frac >= 0.97:
            cur = 1.0
        else:
            # Unknown side: assume right side only if it's the last column.
            side = "R" if (col == max(cols) and col > 1) else "L"
            cur = key_of(side, frac)

    keys = [key_of(s, w) for s, w in H_STATES]
    if direction == "right":
        nxt = [i for i, k in enumerate(keys) if k > cur + 0.01]
        if not nxt:
            return
        side, w = H_STATES[nxt[0]]
    else:
        nxt = [i for i, k in enumerate(keys) if k < cur - 0.01]
        if not nxt:
            return
        side, w = H_STATES[nxt[-1]]

    act("set-column-width", pct(w))
    st[str(win["id"])] = {"key": key_of(side, w), "px": expected(w)}

    if side != "F":
        ncol = col + 1 if side == "L" else col - 1
        if ncol in cols:
            nid = cols[ncol][0]["id"]
            act("set-window-width", "--id", str(nid), pct(1 - w))
            st[str(nid)] = {"key": key_of("R" if side == "L" else "L", 1 - w),
                            "px": expected(1 - w)}
            # Focus the neighbour then come back: niri scrolls minimally, and
            # since the two widths add up to the screen, both end up exactly on it.
            there, back = (("focus-column-right", "focus-column-left") if side == "L"
                           else ("focus-column-left", "focus-column-right"))
            act(there)
            act(back)
    save_state(st)


def vertical(direction, win, cols):
    col, row = win["layout"]["pos_in_scrolling_layout"]
    column = cols[col]
    n = len(column)

    if n == 1:
        if col + 1 not in cols:
            return  # nothing to the right to fill the other half
        act("consume-window-into-column")      # neighbour lands below us
        if direction == "down":
            act("move-window-down")            # we go to the bottom half
        for w in column + [cols[col + 1][0]]:
            act("reset-window-height", "--id", str(w["id"]))
    elif n == 2 and ((direction == "down" and row == 1) or (direction == "up" and row == 2)):
        other = column[1] if row == 1 else column[0]
        act("consume-or-expel-window-right", "--id", str(other["id"]))
        act("focus-window", "--id", str(win["id"]))
        act("reset-window-height")
    elif direction == "down" and row < n:
        act("move-window-down")
    elif direction == "up" and row > 1:
        act("move-window-up")


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    if len(args) != 1 or args[0] not in ("left", "right", "up", "down"):
        sys.exit(__doc__)
    direction = args[0]

    win = niri_json("focused-window")
    if not win or win.get("is_floating") or not win["layout"].get("pos_in_scrolling_layout"):
        return
    cols = {}
    for w in niri_json("windows"):
        pos = w["layout"].get("pos_in_scrolling_layout")
        if w["workspace_id"] == win["workspace_id"] and pos and not w["is_floating"]:
            cols.setdefault(pos[0], []).append(w)
    for c in cols.values():
        c.sort(key=lambda w: w["layout"]["pos_in_scrolling_layout"][1])

    if direction in ("left", "right"):
        view_w = niri_json("focused-output")["logical"]["width"]
        horizontal(direction, win, cols, view_w, gaps())
    else:
        vertical(direction, win, cols)


if __name__ == "__main__":
    main()
