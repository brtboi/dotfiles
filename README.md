# dotfiles

niri (scrollable-tiling Wayland compositor) set up alongside KDE Plasma on Fedora.

## Install

```sh
./install.sh --packages   # dnf install packages.txt, then symlink configs into ~/.config
./install.sh              # symlink only
```

Log out, pick **niri** from the session menu on the login screen. KDE (Plasma) is untouched
and still selectable. Everything niri launches (waybar, mako, swayidle…) is started from
`niri/config.kdl` via `spawn-at-startup`, so none of it runs inside Plasma.

## Layout

| dir      | what                                  |
|----------|---------------------------------------|
| `niri`   | compositor config (`config.kdl`)      |
| `waybar` | top bar                               |
| `fuzzel` | app launcher                          |
| `mako`   | notifications                         |

## Key bindings (Mod = Super)

| keys | action |
|------|--------|
| Mod+Shift+/ | show all bindings |
| Mod+Return / Mod+T | terminal (konsole) |
| Mod+D | launcher (fuzzel) |
| Mod+E | dolphin |
| Mod+Q | close window |
| Mod+O | overview |
| Mod+H/J/K/L or arrows | focus left / down / up / right |
| Mod+Ctrl+H/J/K/L | move column/window |
| Mod+1..9 / Mod+U/I | workspaces |
| Mod+Ctrl+1..9 | move column to workspace |
| Mod+R | cycle column width |
| Mod+F / Mod+Shift+F | maximize column / fullscreen |
| Mod+V | toggle floating |
| Mod+W | tabbed column |
| Mod+[ / Mod+] | pull window into / out of column |
| Print / Mod+Shift+S | screenshot (region picker) |
| Super+Alt+L | lock |
| Mod+Shift+E | quit niri |

## Notes

- Wallpaper: put an image at `~/.config/niri/wallpaper.png` (gitignored); otherwise a solid color.
- Edits to `niri/config.kdl` reload live; run `niri validate` to check syntax.
- Output scaling: `niri msg outputs`, then add an `output` block in `config.kdl`.
- keyd remaps happen below the compositor, so they work the same in niri and KDE.
