#!/usr/bin/env python3
"""Open paths in VS Code, but switch to the window that has a folder open already.

    code-open.py PATH...

Used by yazi (`e`, and Shift+Enter in the zoxide list). VS Code won't open a
folder twice; it asks for its existing window to come forward, which niri
doesn't always grant, so nothing seems to happen. For a single folder, this
finds that window by its title ("<file> - <folder> - Visual Studio Code" or
"<folder> - Visual Studio Code") and focuses it. Anything else is handed to
`code`, started through niri so it gets its own scope.
"""
import json
import os
import subprocess
import sys

SUFFIX = " - Visual Studio Code"


def vscode_window(folder):
    name = os.path.basename(os.path.normpath(folder))
    out = subprocess.run(["niri", "msg", "-j", "windows"], capture_output=True, text=True).stdout
    for w in json.loads(out or "[]"):
        title = (w.get("title") or "").lstrip("● ")
        if "code" not in (w.get("app_id") or "").lower() or not title.endswith(SUFFIX):
            continue
        parts = title[: -len(SUFFIX)].split(" - ")
        if parts[-1] == name:
            return w["id"]
    return None


def main():
    paths = sys.argv[1:]
    if not paths:
        sys.exit("usage: code-open.py PATH...")
    if len(paths) == 1 and os.path.isdir(paths[0]):
        wid = vscode_window(paths[0])
        if wid is not None:
            subprocess.run(["niri", "msg", "action", "focus-window", "--id", str(wid)])
            return
    subprocess.run(["niri", "msg", "action", "spawn", "--", "code", *map(os.path.abspath, paths)])


if __name__ == "__main__":
    main()
