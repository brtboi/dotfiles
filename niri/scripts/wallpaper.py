#!/usr/bin/env python3
"""Wallpaper state, per-screen renders, and the theme.

  wallpaper.py apply PATH [X Y ZOOM]   set PATH (crop center X,Y in 0..1 of
                                       the image, ZOOM >= 1), remember the
                                       crop, render it, recolor everything
  wallpaper.py restore                 at login: make sure the renders and
                                       the theme exist
  wallpaper.py crop PATH X Y ZOOM      only remember a crop
  wallpaper.py previews PATH...        print {path: {"preview": file to show
                                       in the picker (a copy at most 4608 px
                                       for big images, else the image),
                                       "thumb": a 400 px copy for the strip}}

The shell draws the wallpaper itself (quickshell/overlays/WallpaperLayer.qml,
a background layer per screen), so changing it is instant: it shows the
original image with the crop right away, then swaps to the render made
here once it's written (same pixels, a quarter of the memory). A static
image costs nothing once drawn.

The crop is the screen-shaped window "cover" would show, shrunk by ZOOM and
moved so its center is at (X, Y), kept inside the image. Each screen gets
its own render at its pixel size (other aspect ratios keep the same center
and zoom). services/Wallpaper.qml's box() is the same math.

State: ~/.local/state/wallpaper.json
  {"current": path, "crops": {path: {x, y, zoom}},
   "renders": {output: {"file": ..., "src": path, "crop": {...}}}}
Renders: ~/.cache/wallpaper/<output>-<n>.jpg (a new name each time, so the
shell sees the change; old ones are deleted).
"""
import json
import os
import subprocess
import sys
import time
from pathlib import Path

HOME = Path.home()
STATE = HOME / ".local/state/wallpaper.json"
CACHE = HOME / ".cache/wallpaper"
THEME = Path(__file__).with_name("theme.py")
NO_CROP = {"x": 0.5, "y": 0.5, "zoom": 1.0}


def load_state():
    try:
        s = json.loads(STATE.read_text())
    except (OSError, ValueError):
        s = {}
    s.setdefault("current", None)
    s.setdefault("crops", {})
    s.setdefault("renders", {})
    return s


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
    stamp = time.time_ns() // 1_000_000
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
            f = CACHE / f"{name}-{stamp}.jpg"
            tmp = CACHE / f".{name}.tmp.jpg"
            out.save(tmp, quality=93)
            tmp.replace(f)
            files[name] = str(f)
    return files


PREVIEW_MAX = 4608     # = the picker's sourceSize


def previews(paths):
    import hashlib
    from concurrent.futures import ThreadPoolExecutor
    from PIL import Image, ImageOps
    d = CACHE / "preview"
    d.mkdir(parents=True, exist_ok=True)

    def save(im, f, size, quality):
        im = im.copy()
        im.thumbnail((size, size), Image.LANCZOS)
        tmp = d / f".{f.name}.tmp.jpg"
        im.save(tmp, quality=quality)
        tmp.replace(f)

    def one(p):
        st = os.stat(p)
        h = hashlib.sha1(f"{p}:{st.st_mtime_ns}".encode()).hexdigest()[:16]
        f, t = d / f"{h}.jpg", d / f"{h}-thumb.jpg"
        try:
            with Image.open(p) as im:
                small = max(im.size) <= PREVIEW_MAX and im.format in ("JPEG", "PNG")
                if (small or f.exists()) and t.exists():
                    return p, {"preview": p if small else str(f), "thumb": str(t)}
                im.draft("RGB", (PREVIEW_MAX, PREVIEW_MAX))
                im = ImageOps.exif_transpose(im).convert("RGB")
                if not small and not f.exists():
                    save(im, f, PREVIEW_MAX, 92)
                save(im, t, 400, 88)
            return p, {"preview": p if small else str(f), "thumb": str(t)}
        except Exception as e:
            print(f"wallpaper: preview {p}: {e}", file=sys.stderr)
            return p, {"preview": p, "thumb": p}

    with ThreadPoolExecutor(max_workers=6) as ex:
        out = dict(ex.map(one, paths))
    keep = {v for o in out.values() for v in o.values()}
    for f in d.glob("*.jpg"):
        if str(f) not in keep:
            f.unlink(missing_ok=True)
    return out


def cleanup(state):
    keep = {r["file"] for r in state["renders"].values()}
    for f in CACHE.glob("*.jpg"):
        if str(f) not in keep:
            f.unlink(missing_ok=True)


def main():
    cmd = sys.argv[1] if len(sys.argv) > 1 else "restore"
    if cmd == "previews":
        print(json.dumps(previews([os.path.abspath(p) for p in sys.argv[2:]])))
        return
    state = load_state()

    if cmd in ("apply", "crop"):
        path = os.path.abspath(os.path.expanduser(sys.argv[2]))
        if len(sys.argv) >= 6:
            crop = {"x": float(sys.argv[3]), "y": float(sys.argv[4]), "zoom": float(sys.argv[5])}
            if crop["zoom"] <= 1.0001 and abs(crop["x"] - 0.5) < 1e-4 and abs(crop["y"] - 0.5) < 1e-4:
                state["crops"].pop(path, None)
            else:
                state["crops"][path] = crop
        if cmd == "apply":
            state["current"] = path
        save_state(state)
        if cmd == "crop":
            return

    path = state["current"]
    if not path or not os.path.exists(path):
        return
    crop = state["crops"].get(path, NO_CROP)
    outs = outputs()
    stale = [o for o in outs
             if (r := state["renders"].get(o[0])) is None or r.get("src") != path
             or r.get("crop") != crop or not os.path.exists(r.get("file", ""))]
    if stale:
        for name, f in render(path, crop, stale).items():
            state["renders"][name] = {"file": f, "src": path, "crop": crop}
        # Re-read in case crops were saved meanwhile; keep only our renders.
        fresh = load_state()
        fresh["renders"] = state["renders"]
        save_state(fresh)
        cleanup(fresh)
    if cmd == "apply" or not (HOME / ".cache/quickshell/colors.json").exists():
        r = state["renders"].get(outs[0][0]) if outs else None
        subprocess.run([sys.executable, str(THEME), "apply", r["file"] if r else path])


if __name__ == "__main__":
    main()
