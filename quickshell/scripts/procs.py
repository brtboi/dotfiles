#!/usr/bin/env python3
"""Top resource users, grouped by app, for the shell's system monitor.

Prints one JSON line every INTERVAL seconds while running (the shell only
runs it while the popout is open; the first sample comes after FIRST
seconds so the list fills in quickly):
  {"rows": [group...]}   the top TOP by CPU plus the top TOP by memory
  group = {"key", "name", "flatpak", "cpu" (% of the whole machine),
           "mem" (bytes RSS), "pids": [...], "own": bool}
  "own" = ours and safe to end (app launches and loose processes, never
  systemd services or the shell itself).

Grouping: processes in the same systemd scope belong to one app launch
(e.g. all of Firefox's content processes). A scope is named after its
flatpak app id, else its oldest process (the scope name itself is often the
launcher, e.g. app-niri-fuzzel-123.scope for Firefox). Services are named
after the unit; anything else after its own command.
"""
import json, os, re, sys, time

INTERVAL = 2.0
FIRST = 0.5
TOP = 8
HZ = os.sysconf("SC_CLK_TCK")
PAGE = os.sysconf("SC_PAGE_SIZE")
NCPU = os.cpu_count() or 1
ME = os.getuid()

FLATPAK = re.compile(r"app-flatpak-(.+?)-\d+\.scope$")


def read_procs():
    out = {}
    for pid in os.listdir("/proc"):
        if not pid.isdigit():
            continue
        try:
            with open(f"/proc/{pid}/stat") as f:
                st = f.read()
            r = st.rfind(")")
            comm = st[st.find("(") + 1:r]
            fields = st[r + 2:].split()
            ticks = int(fields[11]) + int(fields[12])
            rss = int(fields[21]) * PAGE
            with open(f"/proc/{pid}/cgroup") as f:
                cg = f.read().strip().rsplit("/", 1)[-1]
            uid = os.stat(f"/proc/{pid}").st_uid
        except (OSError, ValueError, IndexError):
            continue
        if fields[0] == "Z" or (rss == 0 and ticks == 0):
            continue  # zombies, kernel threads
        out[int(pid)] = (comm, ticks, rss, cg, uid)
    return out


def group_key(pid, info):
    comm, _, _, cg, _ = info
    if cg.endswith(".scope") and cg.startswith("app-"):
        return "scope:" + cg
    if cg.endswith(".service") and cg not in ("init.scope",):
        return "svc:" + cg
    return "comm:" + comm


def main():
    prev = read_procs()
    prev_t = time.monotonic()
    wait = FIRST
    while True:
        time.sleep(wait)
        wait = INTERVAL
        cur = read_procs()
        now = time.monotonic()
        dt = max(1e-3, now - prev_t)
        groups = {}
        for pid, info in cur.items():
            comm, ticks, rss, cg, uid = info
            dticks = ticks - prev[pid][1] if pid in prev else 0
            key = group_key(pid, info)
            g = groups.setdefault(key, {"key": key, "cpu": 0.0, "mem": 0, "pids": [], "own": True,
                                        "first": pid, "flatpak": "", "name": comm})
            g["cpu"] += dticks / HZ / dt / NCPU * 100
            g["mem"] += rss
            g["pids"].append(pid)
            g["own"] = g["own"] and uid == ME
            if pid < g["first"]:
                g["first"], g["name"] = pid, comm
        for key, g in groups.items():
            if key.startswith("scope:"):
                m = FLATPAK.match(key[6:])
                if m:
                    g["flatpak"] = m.group(1)
                    g["name"] = m.group(1).rsplit(".", 1)[-1]
            elif key.startswith("svc:"):
                g["name"] = key[4:].removesuffix(".service").split("@")[0]
                # Services (niri itself, pipewire, this shell, ...) can't be
                # ended from here: their group can hold the whole session.
                g["own"] = False
            if os.getppid() in g["pids"]:
                g["own"] = False  # the shell running us
            g["cpu"] = round(g["cpu"], 1)
            del g["first"]
        vals = list(groups.values())
        top = {g["key"]: g for g in sorted(vals, key=lambda g: -g["cpu"])[:TOP]}
        top.update({g["key"]: g for g in sorted(vals, key=lambda g: -g["mem"])[:TOP]})
        print(json.dumps({"rows": list(top.values())}), flush=True)
        prev, prev_t = cur, now


if __name__ == "__main__":
    try:
        main()
    except (KeyboardInterrupt, BrokenPipeError):
        sys.exit(0)
