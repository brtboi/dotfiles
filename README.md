# dotfiles

niri (scrollable-tiling Wayland compositor) set up alongside KDE Plasma on Fedora.

## Install

```sh
./install.sh --packages   # dnf install packages.txt, then symlink configs into ~/.config
./install.sh              # symlink only
```

Log out, pick **niri** from the session menu on the login screen. KDE (Plasma) is untouched
and still selectable. Everything niri launches (Quickshell, swayidle…) is started from
`niri/config.kdl` via `spawn-at-startup`, so none of it runs inside Plasma.

## Layout

| path                 | what                                                    |
|----------------------|---------------------------------------------------------|
| `niri/config.kdl`    | compositor settings (input, gaps, autostart, theme env) |
| `niri/binds.kdl`     | all key bindings (included from config.kdl)             |
| `niri/scripts/niri-snap.py` | Super+Shift+J/L/I/K snap sizing                     |
| `niri/scripts/niri-apps.py` | Super+D duplicate, Super+Shift+T reopen             |
| `keyd/default.conf`  | Caps nav layer + "tap Super" → launcher (`./install.sh --keyd`) |
| `quickshell`        | bar, launcher, control center, notifications, lock screen |
| `kitty`, `yazi`      | terminal, file manager (Mod+Y)                          |
| `waybar`, `fuzzel`   | old bar and launcher, kept as a fallback                |

## Key bindings (Super+/ shows them on screen)

| keys | action |
|------|--------|
| tap Super | launcher (in overview: open selected window + launcher) |
| Super+Tab | overview |
| Alt+Tab | recent-windows switcher |
| Super+←/→ , ↑/↓ | focus column / window-or-workspace |
| Super+Home/End | first / last column |
| Super+Alt+arrows | move window (up/down crosses workspaces) |
| Super+Alt+Home/End | move column to start / end |
| Super+Shift+J/L (or ←/→) | snap: L¼ L⅓ L½ full R½ R⅓ R¼, neighbour fills the rest |
| Super+Shift+I/K (or ↑/↓) | snap: top½ / full / bottom½, right neighbour fills the other half |
| Super+1…9 | go to column N |
| Super+Shift+1…9 | go to workspace N |
| Super+Alt+1…9 | move column to position N |
| Super+Alt+Shift+1…9 | move column to workspace N |
| Super+W | close window |
| Super+Q | force quit the app (kills its process); press twice, anything else cancels |
| Super+B, Super+Shift+W | wallpaper picker: ←/→ browse, E edit (↑↓ rows: brightness, contrast, saturation, warmth, crop, rotate/flip; drag/scroll to crop), Ctrl+Z/Y undo/redo, Enter sets it and recolors the shell and window border |
| Super+I | Settings: network, Bluetooth, sound, display, wallpaper, mouse & touchpad, keyboard, power, default apps, fonts, about (More settings → KDE System Settings) |
| Super+Shift+T | reopen last closed app |
| Super+D | duplicate window (new window of the app, same width, to the right) |
| Super+Return | Konsole |
| Super+E | Dolphin |
| Super+F / Super+Shift+F | maximize column / fullscreen |
| Super+R | cycle width ⅓ ½ ⅔ |
| Super+C | center column |
| Super+G | float / tile |
| Super+V | clipboard history (click / Enter pastes, Shift copies, Del removes) |
| Super+. | emoji & symbols (click / Enter types it, right click copies); Home / End switch between clipboard, emoji and math; drag to move |
| Super+- / Super+= | width −/+10% |
| Super+/ | all system shortcuts: search, hold modifiers to see what's free |
| Print / Super+Shift+S | snip: drag = selection, Space = whole screen, W = focused window, Tab = settings (clipboard + save folder) |
| Ctrl+Print / Alt+Print | snip the whole screen / focused window right away |
| Super+Alt+L | lock |
| Super+Shift+E | log out |

## Notes

- Wallpaper & theme: put images in `~/Pictures/Wallpapers` and pick with
  Super+Shift+W. the shell draws it (`overlays/WallpaperLayer.qml`, so switching
  is instant), and `niri/scripts/wallpaper.py` keeps per-screen renders (crops and the choice live in `~/.local/state/wallpaper.json`), and
  `niri/scripts/theme.py` takes colors from it with matugen (`dnf install
  matugen`) for the shell and niri's focus ring only; apps keep their own colors.
- Edits to `niri/config.kdl` reload live; run `niri validate` to check syntax.
- Output scaling: `niri msg outputs`, then add an `output` block in `config.kdl`.
- keyd remaps happen below the compositor, so they work the same in niri and KDE.
  A Super tap sends Super then F18; KDE reacts to the Super tap, niri to F18.
- Touchpad/mouse/keyboard settings for niri live in `niri/config.kdl` (`input {}`):
  KDE's System Settings can only change them under KWin.
- Cursors: Windows' own (Aero). `cursors/windows-cursors` converts them from the
  Windows partition (`/run/media/$USER/OS/Windows/Cursors`) into
  `~/.local/share/icons/Windows`; the images aren't in this repo. Rerun it on a new
  install, with the Windows partition mounted. GTK/KDE apps are pointed at it with
  `gsettings set org.gnome.desktop.interface cursor-theme Windows` and
  `kwriteconfig6 --file kcminputrc --group Mouse --key cursorTheme Windows`.
