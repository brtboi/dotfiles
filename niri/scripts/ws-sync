#!/usr/bin/env python3
"""Mirror the laptop's workspaces on the external monitor.

niri gives every monitor its own workspaces (each its own tape). This keeps
the external monitor's list paired one-to-one with the laptop's (the main
output): same count, same order, same names, and switching on either one
switches both.

How, given that niri creates and deletes workspaces by itself:
  * Pairs are tracked by workspace id; new ones pair up by position.
  * niri only keeps a workspace that has windows, a name, or focus (plus
    one empty spare at the bottom). We give workspaces that must survive a
    hidden name: the visible name, then U+2063 (invisible separator), then
    a tag. The bar shows only the part before the marker.
  * niri can't create an empty workspace on demand, but moving a monitor's
    bottom spare to the other monitor makes niri grow a new spare. That's
    the "factory" that evens out the counts.
  * The laptop is in charge of names: renaming on the external monitor
    renames the pair.

Runs for the whole session (spawn-at-startup in config.kdl).
"""
import json
import os
import select
import socket
import sys
import time

SOCK = os.environ.get("NIRI_SOCKET")
MAIN = "eDP-1"
MARK = "⁣"
SETTLE = 0.08               # s of quiet before reconciling
DEBUG = "--debug" in sys.argv


def log(*a):
    if DEBUG:
        print(*a, file=sys.stderr, flush=True)


def request(req):
    with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
        s.connect(SOCK)
        s.sendall((json.dumps(req) + "\n").encode())
        return s.makefile().readline()


def act(action, **args):
    log("  ->", action, args)
    request({"Action": {action: args}})


def visible(name):
    return (name or "").split(MARK)[0]


def is_hidden(name):
    return bool(name) and MARK in name


def tag(name, kind):
    """The laptop id in "<visible>⁣<kind><id>", else None."""
    rest = (name or "").partition(MARK)[2]
    return int(rest[1:]) if rest[:1] == kind and rest[1:].isdigit() else None


def occupied(w):
    return w.get("active_window_id") is not None


class Sync:
    def __init__(self):
        self.ws = {}            # id -> workspace
        self.pairs = {}         # main id -> external id
        self.expect = {}        # output -> ws id we activated (don't echo)
        self.prev_active = {}   # output -> active ws id
        self.had_external = False
        self.recent = []        # reconcile timestamps (runaway guard)

    # ---------- state from the event stream ----------
    def on_event(self, ev):
        if "WorkspacesChanged" in ev:
            self.ws = {w["id"]: w for w in ev["WorkspacesChanged"]["workspaces"]}
        elif "WorkspaceActivated" in ev:
            a = ev["WorkspaceActivated"]
            w = self.ws.get(a["id"])
            if not w:
                return
            for x in self.ws.values():
                if x["output"] == w["output"]:
                    x["is_active"] = x["id"] == w["id"]
                if a["focused"]:
                    x["is_focused"] = x["id"] == w["id"]
        elif "WorkspaceActiveWindowChanged" in ev:
            a = ev["WorkspaceActiveWindowChanged"]
            if a["workspace_id"] in self.ws:
                self.ws[a["workspace_id"]]["active_window_id"] = a["active_window_id"]
        else:
            return
        self.follow_switch()

    def lists(self):
        m = sorted((w for w in self.ws.values() if w["output"] == MAIN), key=lambda w: w["idx"])
        others = sorted({w["output"] for w in self.ws.values() if w["output"] and w["output"] != MAIN})
        x = sorted((w for w in self.ws.values() if others and w["output"] == others[0]), key=lambda w: w["idx"])
        return m, x, (others[0] if others else None)

    # ---------- switching together ----------
    def follow_switch(self):
        m_list, x_list, xout = self.lists()
        active = {w["output"]: w["id"] for w in self.ws.values() if w["is_active"] and w["output"]}
        first = not self.prev_active
        changed = [o for o, wid in active.items() if self.prev_active.get(o) != wid]
        self.prev_active = active
        if first:
            return
        if not xout or MAIN not in active or xout not in active:
            return
        for out in changed:
            if self.expect.get(out) == active[out]:
                del self.expect[out]          # our own switch arriving
                continue
            if out not in (MAIN, xout):
                continue
            src = active[out]
            if out == MAIN:
                dst_out, dst = xout, self.pairs.get(src)
            else:
                dst_out = MAIN
                dst = next((m for m, x in self.pairs.items() if x == src), None)
            if dst is None:                   # not paired yet: same position
                idx = self.ws[src]["idx"]
                lst = x_list if dst_out == xout else m_list
                dst = lst[min(idx, len(lst)) - 1]["id"] if lst else None
            if dst is None or active.get(dst_out) == dst or dst not in self.ws:
                return
            home = next((w["output"] for w in self.ws.values() if w["is_focused"]), out)
            self.expect[dst_out] = dst
            act("FocusWorkspace", reference={"Id": dst})
            act("FocusMonitor", output=home)
            return

    # ---------- pairing ----------
    # External names carry their partner: "<visible>⁣x<laptop id>". The two
    # bottom spares always pair; anything left pairs up by position.
    def compute_pairs(self, m_list, x_list):
        ids_m = {w["id"] for w in m_list}
        pairs, used_x = {}, set()
        m_last, x_last = m_list[-1], x_list[-1]
        pairs[m_last["id"]] = x_last
        used_x.add(x_last["id"])
        for x in x_list:
            mid = tag(x["name"], "x")
            if x["id"] in used_x or mid not in ids_m or mid in pairs:
                continue
            pairs[mid] = x
            used_x.add(x["id"])
        um = [m for m in m_list if m["id"] not in pairs]
        ux = [x for x in x_list if x["id"] not in used_x]
        for m, x in zip(um, ux):
            pairs[m["id"]] = x
        return pairs, um[len(ux):], ux[len(um):]

    def reconcile(self):
        now = time.monotonic()
        self.recent = [t for t in self.recent if now - t < 5] + [now]
        if len(self.recent) > 40:
            log("too many changes; pausing")
            time.sleep(3)
            self.recent = []
            return

        m_list, x_list, xout = self.lists()
        if not m_list:
            return
        if not x_list:
            # Laptop only (external unplugged; niri moved its workspaces
            # here): let empty helper workspaces go.
            self.pairs = {}
            self.had_external = False
            for w in m_list:
                if is_hidden(w["name"]) and not occupied(w) and not w["is_active"]:
                    act("UnsetWorkspaceName", reference={"Id": w["id"]})
            return

        pairs, um, ux = self.compute_pairs(m_list, x_list)
        self.pairs = {m: x["id"] for m, x in pairs.items()}
        m_last, x_last = m_list[-1], x_list[-1]
        log("M", [(w["id"], w["name"]) for w in m_list], "X", [(w["id"], w["name"]) for w in x_list],
            "um", [w["id"] for w in um], "ux", [w["id"] for w in ux])

        # A name typed on the external monitor moves to the laptop's
        # workspace (hide it on the external one first: names are unique).
        for m in m_list:
            x = pairs.get(m["id"])
            if x and x["name"] and not is_hidden(x["name"]):
                act("SetWorkspaceName", name=x["name"] + MARK + "u" + str(x["id"]), workspace={"Id": x["id"]})
                act("SetWorkspaceName", name=x["name"], workspace={"Id": m["id"]})
                return

        # Names.
        for m in m_list:
            x = pairs.get(m["id"])
            # Laptop: user names stay; otherwise a hidden name only while
            # the partner has windows (so this one survives being empty).
            if not visible(m["name"]):
                want = MARK + "m" + str(m["id"]) if (x and occupied(x) and m is not m_last) else None
                if want and m["name"] != want:
                    act("SetWorkspaceName", name=want, workspace={"Id": m["id"]})
                elif not want and m["name"]:
                    act("UnsetWorkspaceName", reference={"Id": m["id"]})
            if not x:
                continue
            # External: named after its partner (keeps it alive and paired);
            # the bottom spare stays unnamed unless the laptop's is named.
            vis = visible(m["name"])
            spare = m is m_last
            want = None if (spare and not vis) else vis + MARK + "x" + str(m["id"])
            if want and x["name"] != want:
                act("SetWorkspaceName", name=want, workspace={"Id": x["id"]})
            elif not want and x["name"]:
                act("UnsetWorkspaceName", reference={"Id": x["id"]})

        # Counts: drop empty leftovers; otherwise move the longer side's
        # bottom spare over (niri grows that side a new one).
        if ux:
            drop = [x for x in ux if not occupied(x)]
            for x in drop:
                if x["name"]:
                    act("UnsetWorkspaceName", reference={"Id": x["id"]})
            if len(drop) < len(ux):
                self.factory(x_last, MAIN)
            return
        if um:
            keep = [m for m in um if occupied(m) or visible(m["name"])]
            if keep:
                self.factory(m_last, xout)
            return              # empty ones: niri removes them once unfocused

        # Order: the external monitor follows the laptop, except where the
        # laptop side is only an empty helper for external windows (e.g.
        # one just made by the factory): then the helper moves instead.
        for m in m_list:
            x = pairs[m["id"]]
            if x["idx"] != m["idx"]:
                helper = not occupied(m) and not visible(m["name"]) and occupied(x)
                if helper and x["idx"] <= len(m_list):
                    act("MoveWorkspaceToIndex", index=x["idx"], reference={"Id": m["id"]})
                else:
                    act("MoveWorkspaceToIndex", index=m["idx"], reference={"Id": x["id"]})
                return

        # Just plugged in: show the matching workspace.
        if not self.had_external:
            self.had_external = True
            am = next((w for w in m_list if w["is_active"]), None)
            x = pairs.get(am["id"]) if am else None
            if x and not x["is_active"]:
                home = next((w["output"] for w in self.ws.values() if w["is_focused"]), MAIN)
                self.expect[xout] = x["id"]
                act("FocusWorkspace", reference={"Id": x["id"]})
                act("FocusMonitor", output=home)

    def factory(self, spare, to_output):
        """Move a bottom spare (always empty) to the other monitor."""
        if spare["is_active"] or occupied(spare):
            return              # never pull the workspace you're looking at
        log("factory", spare["id"], "->", to_output)
        act("SetWorkspaceName", name=MARK + "f" + str(spare["id"]), workspace={"Id": spare["id"]})
        home = next((w["output"] for w in self.ws.values() if w["is_focused"]), MAIN)
        act("MoveWorkspaceToMonitor", output=to_output, reference={"Id": spare["id"]})
        act("FocusMonitor", output=home)


def run():
    sync = Sync()
    s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    s.connect(SOCK)
    s.sendall(b'"EventStream"\n')
    buf = b""
    due = None
    while True:
        timeout = None if due is None else max(0, due - time.monotonic())
        ready, _, _ = select.select([s], [], [], timeout)
        if ready:
            chunk = s.recv(65536)
            if not chunk:
                return
            buf += chunk
            *lines, buf = buf.split(b"\n")
            for line in lines:
                if line.strip():
                    ev = json.loads(line)
                    sync.on_event(ev)
                    if any(k in ev for k in ("WorkspacesChanged", "WorkspaceActivated",
                                             "WorkspaceActiveWindowChanged")):
                        due = time.monotonic() + SETTLE
        elif due is not None:
            due = None
            log("reconcile")
            sync.reconcile()


def main():
    if not SOCK:
        sys.exit("NIRI_SOCKET not set")
    while True:                 # reconnect if niri restarts the socket
        try:
            run()
        except (ConnectionError, FileNotFoundError) as e:
            log("disconnected:", e)
        time.sleep(2)


if __name__ == "__main__":
    main()
