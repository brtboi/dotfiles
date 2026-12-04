pragma Singleton
import Quickshell
import QtQuick

// Spatial keyboard navigation for the control center: moves focus to the
// nearest `ccFocusable` item in the pressed arrow's direction.
Singleton {
    id: root

    // Set when an arrow/Tab key is used; focus rings only show then.
    property bool keyboard: false

    function collect(item, out) {
        for (const c of item.children) {
            if (!c.visible) continue;
            if (c.ccFocusable && c.enabled) out.push(c);
            collect(c, out);
        }
        return out;
    }

    function rectIn(item, root) {
        const p = item.mapToItem(root, 0, 0);
        return { x: p.x, y: p.y, w: item.width, h: item.height, cx: p.x + item.width / 2, cy: p.y + item.height / 2 };
    }

    function overlap(a0, a1, b0, b1) { return Math.min(a1, b1) - Math.max(a0, b0); }

    // dir: "left" | "right" | "up" | "down". Returns true if focus moved.
    function move(page, dir) {
        keyboard = true;
        const items = collect(page, []);
        if (items.length === 0) return false;
        const cur = items.find(i => i.activeFocus);
        if (!cur) { focusFirst(page); return true; }

        const a = rectIn(cur, page);
        let best = null, bestScore = Infinity;
        for (const it of items) {
            if (it === cur) continue;
            const b = rectIn(it, page);
            let primary, perp;
            if (dir === "right" || dir === "left") {
                primary = dir === "right" ? b.cx - a.cx : a.cx - b.cx;
                if (primary <= 1) continue;
                // Prefer items sharing the row; otherwise penalise vertical offset.
                perp = overlap(a.y, a.y + a.h, b.y, b.y + b.h) > 0 ? 0 : Math.abs(b.cy - a.cy);
            } else {
                primary = dir === "down" ? b.cy - a.cy : a.cy - b.cy;
                if (primary <= 1) continue;
                perp = overlap(a.x, a.x + a.w, b.x, b.x + b.w) > 0 ? Math.abs(b.x - a.x) * 0.1 : Math.abs(b.cx - a.cx);
            }
            const score = primary + perp * 3;
            if (score < bestScore) { bestScore = score; best = it; }
        }
        if (best) { best.forceActiveFocus(); return true; }
        return false;
    }

    // Prefers an item marked `ccDefault` (a harmless one, e.g. a row that
    // opens a submenu) so a stray Enter right after opening does nothing drastic.
    function focusFirst(page) {
        const items = collect(page, []);
        const pick = items.find(i => i.ccDefault) ?? items[0];
        if (pick) pick.forceActiveFocus();
    }
}
