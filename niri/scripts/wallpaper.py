#!/usr/bin/env python3
"""Wallpaper: crop, render per screen, show with swaybg, theme from it.

  wallpaper.py apply PATH [X Y ZOOM]   set PATH (crop center X,Y in 0..1 of
                                       the image, ZOOM >= 1), remember the
                                       crop, recolor everything (theme.py)
  wallpaper.py restore                 at login: show the saved wallpaper
  wallpaper.py crop PATH X Y ZOOM      only remember a crop

The crop is the screen-shaped window "cover" would show, shrunk by ZOOM and
moved so its center is at (X, Y), kept inside the image. Each screen gets
its own render at its pixel size (other aspect ratios keep the same center
and zoom). The picker (quickshell/overlays/WallpaperPicker.qml) does the
same math to preview it.

swaybg draws once and then sleeps, the cheapest option on battery. To swap,
a new swaybg starts and the old one is stopped once it has drawn.

State: ~/.local/state/wallpaper.json  {"current": path, "crops": {path: {x, y, zoom}}}
Renders: ~/.cache/wallpaper/<output>.jpg
"""
import json
import os
import signal
import subprocess
import sys
import time
from pathlib import Path

HOME = Path.home()
STATE = HOME / ".local/state/wallpaper.json"
CACHE = HOME / ".cache/wallpaper"
FALLBACK_COLOR = "#111418"
THEME = Path(__file__).with_name("theme.py")


def load_state():
    try:
        return json.loads(STATE.read_text())
    except (OSError, ValueError):
        return {"current": None, "crops": {}}


def save_state(state):
    STATE.parent.mkdir(parents=True, exist_ok=True)
    tmp = STATE.with_suffix(".tmp")
    tmp.write_text(json.dumps(state, indent=1))
    tmp.replace(STATE)


def outputs():
    """[(name, pixel width, pixel height)] for every enabled output."""
    try:
        data = json.loads(subprocess.run(["niri", "msg", "-j", "outputs"], capture_output=True,
                                         text=True, timeout=5).stdout)
    except (OSError, ValueError, subprocess.TimeoutExpired):
        return []
    res = []
    for name, o in data.items():
        if o.get("current_mode") is None or not o.get("logical"):
            continue
        m = o["modes"][o["current_mode"]]
        w, h = m["width"], m["height"]
        if o["logical"].get("transform", "Normal") in ("90", "270", "Flipped90", "Flipped270"):
            w, h = h, w
        res.append((name, w, h))
    return res


def crop_box(iw, ih, ow, oh, x, y, zoom):
    """The image rectangle (left, top, right, bottom) shown on an ow x oh screen."""
    aspect = ow / oh
    if iw / ih > aspect:
        bw, bh = ih * aspect, ih
    else:
        bw, bh = iw, iw / aspect
    zoom = max(1.0, zoom)
    cw, ch = bw / zoom, bh / zoom
    cx = min(max(x * iw, cw / 2), iw - cw / 2)
    cy = min(max(y * ih, ch / 2), ih - ch / 2)
    return (cx - cw / 2, cy - ch / 2, cx + cw / 2, cy + ch / 2)


def render(path, crop, outs):
    """Write one crop per output; returns {output: file}."""
    from PIL import Image, ImageOps
    CACHE.mkdir(parents=True, exist_ok=True)
    files = {}
    with Image.open(path) as src:
        # Full-size JPEG decodes (the 10800 px galaxy) are slow; let libjpeg
        # downscale while decoding (by 2/4/8) when the crop still comes out
        # bigger than every screen.
        if src.format == "JPEG" and src.getexif().get(0x0112, 1) == 1:
            f = max(ow / (b[2] - b[0]) for _, ow, oh in outs
                    for b in [crop_box(src.width, src.height, ow, oh, crop["x"], crop["y"], crop["zoom"])])
            src.draft("RGB", (int(src.width * f) + 1, int(src.height * f) + 1))
        img = ImageOps.exif_transpose(src).convert("RGB")
        for name, ow, oh in outs:
            box = crop_box(img.width, img.height, ow, oh, crop["x"], crop["y"], crop["zoom"])
            out = img.resize((ow, oh), Image.LANCZOS, box=box)
            f = CACHE / f"{name}.jpg"
            tmp = CACHE / f".{name}.tmp.jpg"
            out.save(tmp, quality=93)
            tmp.replace(f)
            files[name] = f
    return files


def swaybg(files):
    """Start swaybg on `files`, then stop the old one(s) once it has drawn."""
    old = [int(p) for p in subprocess.run(["pgrep", "-x", "-u", str(os.getuid()), "swaybg"],
                                          capture_output=True, text=True).stdout.split()]
    if files:
        # '*' covers screens plugged in later (they get the first render).
        args = ["swaybg", "-o", "*", "-i", str(next(iter(files.values()))), "-m", "fill"]
        for name, f in files.items():
            args += ["-o", name, "-i", str(f), "-m", "fill"]
    else:
        args = ["swaybg", "-c", FALLBACK_COLOR]
    subprocess.Popen(args, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                     stderr=subprocess.DEVNULL, start_new_session=True)
    if old:
        time.sleep(0.6)   # new layer surface drawn under the old one
        for p in old:
            try:
                os.kill(p, signal.SIGTERM)
            except ProcessLookupError:
                pass


def parse_crop(args):
    if len(args) >= 3:
        return {"x": float(args[0]), "y": float(args[1]), "zoom": float(args[2])}
    return None


def main():
    cmd = sys.argv[1] if len(sys.argv) > 1 else "restore"
    state = load_state()
    state.setdefault("crops", {})

    if cmd in ("apply", "crop"):
        path = os.path.abspath(os.path.expanduser(sys.argv[2]))
        crop = parse_crop(sys.argv[3:])
        if crop:
            if crop["zoom"] <= 1.0001 and abs(crop["x"] - 0.5) < 1e-4 and abs(crop["y"] - 0.5) < 1e-4:
                state["crops"].pop(path, None)
            else:
                state["crops"][path] = crop
        if cmd == "apply":
            state["current"] = path
        save_state(state)
        if cmd == "crop":
            return

    path = state.get("current")
    if not path or not os.path.exists(path):
        swaybg({})
        return
    crop = state["crops"].get(path, {"x": 0.5, "y": 0.5, "zoom": 1.0})
    outs = outputs()
    if cmd == "restore":
        # Reuse yesterday's renders unless the image or crop changed since.
        files = {n: CACHE / f"{n}.jpg" for n, _, _ in outs}
        stamp = max(os.path.getmtime(path), os.path.getmtime(STATE))
        if outs and all(f.exists() and f.stat().st_mtime >= stamp for f in files.values()):
            swaybg(files)
            return
    files = render(path, crop, outs) if outs else {}
    swaybg(files)
    print("shown", flush=True)
    if cmd == "apply" or not (HOME / ".cache/quickshell/colors.json").exists():
        first = next(iter(files.values()), None)
        subprocess.run([sys.executable, str(THEME), "apply", str(first or path)])


if __name__ == "__main__":
    main()
