# Quickshell config: notes for agents

Before adding or changing anything visual in this directory, read
[DESIGN.md](DESIGN.md): colors, icons, type sizes, shapes, glass, animation
timings, the never-resize-a-layer-surface-per-frame rule, and click
conventions. Keep new components consistent with it, and update it when a
rule changes.

- Layout: `bar/` (top bar pills), `controlcenter/` (panel + submenus),
  `components/` (shared widgets: Pill, MaterialIcon, Label, Focusable,
  Glass, BarPopout), `services/` (singletons: state, IPC, Theme, Colors),
  `lock/` (lock screen).
- Commit straight to `main` in the dotfiles repo, in small incremental
  commits.
