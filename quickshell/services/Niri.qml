pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// Workspace / window state from `niri msg -j event-stream`.
Singleton {
    id: root

    property var workspaces: []      // sorted by output, idx
    property var windows: ({})       // id -> window
    property var focusedWindowId: null

    readonly property var focusedWindow: focusedWindowId !== null ? (windows[focusedWindowId] ?? null) : null

    // How the screen content moved on the last focus change, set just before
    // focusedWindowId changes: dx = +1 if the view scrolled right (content
    // moved left), dy = +1 if we went to a workspace below. 0/0 = nothing
    // moved on screen (e.g. focusing the other of two visible columns).
    property var focusShift: ({ dx: 0, dy: 0 })

    // niri doesn't report the scroll position of a workspace, so we track
    // the *range* of positions the view could be at, per workspace: an
    // interval [lo, hi] for the x of the view's left edge along the column
    // strip. With center-focused-column "never", niri scrolls only when the
    // newly focused column isn't fully on screen, and then minimally. We only
    // report a scroll direction when every position in the range agrees;
    // otherwise the answer is 0 (crossfade). Structural changes (windows
    // opening, closing, moving, resizing) reset a workspace to "unknown".
    property var viewRange: ({})
    readonly property real edgeTolerance: 24   // absorbs rounding
    readonly property real gap: 6              // niri/config.kdl layout.gaps

    // Width of the strip area a workspace shows (output minus edge gaps).
    function viewWidth(wsId) { return outputWidth(wsId) - 2 * gap; }

    function columnSpan(w) {
        const col = w.layout?.pos_in_scrolling_layout?.[0];
        if (col == null) return null;
        const widths = {};
        for (const k in windows) {
            const o = windows[k];
            const c = o.layout?.pos_in_scrolling_layout?.[0];
            if (o.workspace_id === w.workspace_id && c != null)
                widths[c] = Math.max(widths[c] ?? 0, o.layout.tile_size?.[0] ?? 0);
        }
        // Column positions along the strip, gaps included.
        let x = 0, total = 0, n = 0;
        for (const c in widths) {
            if (Number(c) < col) x += widths[c] + gap;
            total += widths[c];
            n++;
        }
        return { x, w: widths[col] ?? 0, total: total + gap * Math.max(0, n - 1) };
    }

    function outputWidth(wsId) {
        const out = workspaces.find(ws => ws.id === wsId)?.output;
        return Quickshell.screens.find(s => s.name === out)?.width ?? 1920;
    }

    function forgetView(wsId) {
        if (wsId == null || !(wsId in viewRange)) return;
        const r = Object.assign({}, viewRange);
        delete r[wsId];
        viewRange = r;
    }

    // Updates the view range for focusing `w`; returns -1/0/+1 if the view
    // definitely scrolled left / definitely didn't or unsure / right.
    function scrollTo(w) {
        const span = columnSpan(w);
        if (!span) return 0;
        const vw = viewWidth(w.workspace_id);
        const tol = edgeTolerance;
        const maxLeft = Math.max(0, span.total - vw);
        const clamp = v => Math.max(0, Math.min(v, maxLeft));

        const [lo, hi] = viewRange[w.workspace_id] ?? [0, maxLeft];
        const fitLo = clamp(span.x + span.w - vw);   // leftmost view showing the column
        const fitHi = clamp(span.x);                 // rightmost view showing the column

        let dir = 0, range;
        if (span.x + span.w > hi + vw + tol) {          // off-screen right from anywhere in range
            dir = 1; range = [fitLo, fitLo];
        } else if (span.x < lo - tol) {                  // off-screen left from anywhere in range
            dir = -1; range = [fitHi, fitHi];
        } else if (span.x >= hi - tol && span.x + span.w <= lo + vw + tol) {
            range = [Math.max(lo, fitLo), Math.min(hi, fitHi)];   // visible from anywhere: no scroll
        } else {
            range = [fitLo, fitHi];                      // unsure; all we know is it's now visible
        }
        if (range[0] > range[1]) range = [fitLo, fitHi];

        const r = Object.assign({}, viewRange);
        r[w.workspace_id] = range;
        viewRange = r;
        return dir;
    }

    // Where a tiled window is on screen (logical px, relative to its
    // output), if we know for sure: it must be alone in its column and its
    // workspace's view position must be pinned down. Otherwise null.
    function tileRect(w) {
        const span = w ? columnSpan(w) : null;
        if (!span || !w.layout?.tile_size) return null;
        for (const k in windows) {
            const o = windows[k];
            if (o.id !== w.id && o.workspace_id === w.workspace_id
                && o.layout?.pos_in_scrolling_layout?.[0] === w.layout.pos_in_scrolling_layout[0])
                return null;
        }
        const v = pinnedView(w.workspace_id);
        if (v === null) return null;
        return Qt.rect(gap + span.x - v, Theme.barHeight + gap, w.layout.tile_size[0], w.layout.tile_size[1]);
    }

    // The view position of a workspace if we know it exactly, else null.
    // Known when tracked down to one value, or when there's nowhere to
    // scroll (empty, or every column fits on screen).
    function pinnedView(wsId) {
        const r = viewRange[wsId];
        if (r && r[1] - r[0] <= 1) return r[0];
        let any = null;
        for (const k in windows)
            if (windows[k].workspace_id === wsId && windows[k].layout?.pos_in_scrolling_layout) { any = windows[k]; break; }
        if (!any) return 0;
        return columnSpan(any).total <= viewWidth(wsId) + 1 ? 0 : null;
    }

    function setView(wsId, v) {
        const r = Object.assign({}, viewRange);
        r[wsId] = [v, v];
        viewRange = r;
    }

    // True if a window change affects column positions/widths.
    function layoutMoved(a, b) {
        if (!a || !b) return true;
        return a.workspace_id !== b.workspace_id
            || a.layout?.pos_in_scrolling_layout?.[0] !== b.layout?.pos_in_scrolling_layout?.[0]
            || Math.abs((a.layout?.tile_size?.[0] ?? 0) - (b.layout?.tile_size?.[0] ?? 0)) > 0.5;
    }

    function setFocus(id) {
        const prev = focusedWindowId !== null ? windows[focusedWindowId] : null;
        const next = id !== null ? windows[id] : null;
        let dx = 0, dy = 0;
        if (next) {
            const pws = prev ? workspaces.find(x => x.id === prev.workspace_id) : null;
            const nws = workspaces.find(x => x.id === next.workspace_id);
            if (pws && nws && pws.output === nws.output && pws.id !== nws.id) {
                dy = nws.idx > pws.idx ? 1 : -1;
                scrollTo(next);
            } else {
                dx = scrollTo(next);
            }
        }
        focusShift = { dx, dy };
        focusedWindowId = id;
    }

    function workspacesOn(output) {
        return workspaces.filter(w => w.output === output);
    }

    function windowCount(wsId) {
        let n = 0;
        for (const k in windows) if (windows[k].workspace_id === wsId) n++;
        return n;
    }

    function focusWorkspace(ws) {
        dispatch.command = ["sh", "-c", `niri msg action focus-monitor "$1" && niri msg action focus-workspace "$2"`,
                            "sh", ws.output, String(ws.idx)];
        dispatch.running = true;
    }

    function focusWorkspaceRelative(delta) {
        dispatch.command = ["niri", "msg", "action", delta > 0 ? "focus-workspace-down" : "focus-workspace-up"];
        dispatch.running = true;
    }

    // Something the user did to windows/workspaces (almost always from the
    // keyboard: while a shell panel is open its surface covers the screen,
    // so the mouse can't change focus). Panels close on this.
    signal userAction()

    function handle(ev) {
        if (ev.WorkspaceActivated || ev.WorkspaceActiveWindowChanged
            || (ev.WindowFocusChanged && ev.WindowFocusChanged.id !== null)
            || ev.WindowLayoutsChanged
            || ev.OverviewOpenedOrClosed?.is_open)
            Qt.callLater(userAction);

        if (ev.WorkspacesChanged) {
            // niri/scripts/ws-sync gives workspaces hidden names
            // ("visible⁣tag") to keep monitors paired; show only the part
            // before the marker (empty → the workspace number).
            workspaces = ev.WorkspacesChanged.workspaces
                .map(w => Object.assign({}, w, { name: (w.name ?? "").split("\u2063")[0] || null }))
                .sort((a, b) => (a.output ?? "").localeCompare(b.output ?? "") || a.idx - b.idx);
        } else if (ev.WorkspaceActivated) {
            const { id, focused } = ev.WorkspaceActivated;
            const out = workspaces.find(w => w.id === id)?.output;
            workspaces = workspaces.map(w => Object.assign({}, w, {
                is_active: w.output === out ? w.id === id : w.is_active,
                is_focused: focused ? w.id === id : w.is_focused
            }));
        } else if (ev.WorkspaceActiveWindowChanged) {
            const { workspace_id, active_window_id } = ev.WorkspaceActiveWindowChanged;
            workspaces = workspaces.map(w => w.id === workspace_id
                ? Object.assign({}, w, { active_window_id }) : w);
        } else if (ev.WindowsChanged) {
            const m = {};
            for (const w of ev.WindowsChanged.windows) {
                m[w.id] = w;
            }
            windows = m;
            const f = ev.WindowsChanged.windows.find(w => w.is_focused);
            if (f) setFocus(f.id);
        } else if (ev.WindowOpenedOrChanged) {
            const w = ev.WindowOpenedOrChanged.window;
            const old = windows[w.id];
            if (layoutMoved(old, w)) { forgetView(old?.workspace_id); forgetView(w.workspace_id); }
            const m = Object.assign({}, windows);
            m[w.id] = w;
            windows = m;
            if (w.is_focused && w.id !== focusedWindowId) setFocus(w.id);
        } else if (ev.WindowClosed) {
            forgetView(windows[ev.WindowClosed.id]?.workspace_id);
            const m = Object.assign({}, windows);
            delete m[ev.WindowClosed.id];
            windows = m;
            if (focusedWindowId === ev.WindowClosed.id) focusedWindowId = null;
        } else if (ev.WindowLayoutsChanged) {
            const m = Object.assign({}, windows);
            for (const [id, layout] of ev.WindowLayoutsChanged.changes) {
                if (!m[id]) continue;
                const updated = Object.assign({}, m[id], { layout });
                if (layoutMoved(m[id], updated)) forgetView(m[id].workspace_id);
                m[id] = updated;
            }
            windows = m;
        } else if (ev.WindowFocusChanged) {
            setFocus(ev.WindowFocusChanged.id ?? null);
        }
    }

    Process {
        id: stream
        running: true
        command: ["setpriv", "--pdeathsig", "TERM", "niri", "msg", "-j", "event-stream"]
        stdout: SplitParser {
            onRead: line => {
                try { root.handle(JSON.parse(line)); }
                catch (e) { console.warn("niri event: " + e); }
            }
        }
        onExited: restart.start()
    }

    Timer {
        id: restart
        interval: 1000
        onTriggered: stream.running = true
    }

    Process { id: dispatch }
}
