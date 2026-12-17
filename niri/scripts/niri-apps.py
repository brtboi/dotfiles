#!/usr/bin/env python3
"""App helpers for niri.

  niri-apps.py watch       run at startup: remember the app of every closed window
  niri-apps.py reopen      relaunch the app of the most recently closed window
  niri-apps.py duplicate   open a new window of the focused app, to its right,
                        with the same column width

Apps are relaunched from their .desktop entry (preferring a "new window"
action), so you get a fresh window of the app, not the old one's contents.
"""
import configparser
import glob
import json
import os
import re
import shlex
import shutil
import subprocess
import sys
import time

STACK = os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "niri-closed-apps.json")
MAX = 30
IGNORE = {"fuzzel", "org.kde.polkit-kde-authentication-agent-1"}


def niri_json(*args):
    return json.loads(subprocess.run(["niri", "msg", "-j", *args],
                                     check=True, capture_output=True, text=True).stdout)


def act(*args):
    subprocess.run(["niri", "msg", "action", *args], check=True)


# ---------- .desktop lookup ----------

def desktop_dirs():
    home = os.environ.get("XDG_DATA_HOME", os.path.expanduser("~/.local/share"))
    dirs = [home] + os.environ.get("XDG_DATA_DIRS", "/usr/local/share:/usr/share").split(":")
    return [os.path.join(d, "applications") for d in dirs]


def read_desktop(path):
    cp = configparser.ConfigParser(interpolation=None, strict=False)
    cp.optionxform = str
    try:
        cp.read(path, encoding="utf-8")
    except (configparser.Error, UnicodeDecodeError):
        return None
    return cp if cp.has_section("Desktop Entry") else None


def find_desktop(app_id):
    if not app_id:
        return None
    # Fast path: most apps' desktop file is named after their app-id.
    for d in desktop_dirs():
        for name in (app_id, app_id.lower()):
            e = read_desktop(os.path.join(d, name + ".desktop"))
            if e and e.get("Desktop Entry", "NoDisplay", fallback="false") != "true":
                return e
    files = []
    for d in desktop_dirs():
        files += glob.glob(os.path.join(d, "**", "*.desktop"), recursive=True)
    stem = lambda p: os.path.basename(p)[:-8]
    low = app_id.lower()
    tests = [
        lambda p, e: stem(p) == app_id,
        lambda p, e: stem(p).lower() == low,
        lambda p, e: e.get("Desktop Entry", "StartupWMClass", fallback="").lower() == low,
        lambda p, e: stem(p).lower().split(".")[-1] == low.split(".")[-1],
        lambda p, e: os.path.basename(shlex.split(e.get("Desktop Entry", "Exec", fallback="x") or "x")[0]).lower() == low,
    ]
    entries = [(p, read_desktop(p)) for p in files]
    entries = [(p, e) for p, e in entries if e]
    # Prefer real app entries over hidden helpers (URL handlers etc.).
    entries.sort(key=lambda pe: pe[1].get("Desktop Entry", "NoDisplay", fallback="false") == "true")
    for t in tests:
        for p, e in entries:
            try:
                if t(p, e):
                    return e
            except ValueError:
                continue
    return None


def exec_line(entry, prefer_new_window):
    if prefer_new_window:
        for sec in entry.sections():
            if sec.startswith("Desktop Action ") and re.search(r"new.?(empty.?)?window", sec, re.I) \
                    and "private" not in sec.lower():
                return entry.get(sec, "Exec")
    return entry.get("Desktop Entry", "Exec", fallback=None)


def launch(app_id, prefer_new_window=False):
    entry = find_desktop(app_id)
    if entry:
        line = exec_line(entry, prefer_new_window)
        argv = [a for a in shlex.split(re.sub(r"%[fFuUick]", "", line).replace("%%", "%")) if a]
        if entry.get("Desktop Entry", "Terminal", fallback="false") == "true":
            argv = ["kitty", "-e", *argv]
    elif shutil.which(app_id):
        argv = [app_id]
    else:
        subprocess.run(["notify-send", "niri", f"Don't know how to launch {app_id}"])
        return False
    subprocess.Popen(argv, start_new_session=True,
                     stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    return True


# ---------- commands ----------

def watch():
    apps = {}
    proc = subprocess.Popen(["niri", "msg", "-j", "event-stream"],
                            stdout=subprocess.PIPE, text=True)
    for line in proc.stdout:
        try:
            ev = json.loads(line)
        except ValueError:
            continue
        if "WindowsChanged" in ev:
            apps = {w["id"]: w.get("app_id") for w in ev["WindowsChanged"]["windows"]}
        elif "WindowOpenedOrChanged" in ev:
            w = ev["WindowOpenedOrChanged"]["window"]
            apps[w["id"]] = w.get("app_id")
        elif "WindowClosed" in ev:
            app = apps.pop(ev["WindowClosed"]["id"], None)
            if app and app not in IGNORE:
                stack = load_stack()
                stack.append(app)
                json.dump(stack[-MAX:], open(STACK, "w"))


def load_stack():
    try:
        return json.load(open(STACK))
    except (OSError, ValueError):
        return []


def reopen():
    stack = load_stack()
    if not stack:
        return
    app = stack.pop()
    json.dump(stack, open(STACK, "w"))
    launch(app, prefer_new_window=True)


def duplicate():
    win = niri_json("focused-window")
    if not win:
        return
    view_w = niri_json("focused-output")["logical"]["width"]
    try:
        g = float(re.search(r"^\s*gaps\s+([\d.]+)",
                            open(os.path.expanduser("~/.config/niri/config.kdl")).read(), re.M).group(1))
    except (OSError, AttributeError):
        g = 16.0
    frac = (win["layout"]["tile_size"][0] + g) / (view_w - g)
    known = {w["id"] for w in niri_json("windows")}

    proc = subprocess.Popen(["niri", "msg", "-j", "event-stream"],
                            stdout=subprocess.PIPE, text=True)
    if not launch(win.get("app_id"), prefer_new_window=True):
        proc.kill()
        return
    deadline = time.time() + 15
    try:
        for line in proc.stdout:
            if time.time() > deadline:
                break
            ev = json.loads(line)
            w = ev.get("WindowOpenedOrChanged", {}).get("window")
            if w and w["id"] not in known:
                if w.get("is_floating"):
                    break
                act("set-window-width", "--id", str(w["id"]), f"{min(frac, 1.0) * 100:.4f}%")
                break
    finally:
        proc.kill()


if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else ""
    {"watch": watch, "reopen": reopen, "duplicate": duplicate}.get(cmd, lambda: sys.exit(__doc__))()
