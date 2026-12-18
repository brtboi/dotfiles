# Shell design guide

How the Quickshell shell (bar, control center, popouts, lock screen) looks,
moves and behaves. New features should follow it so everything keeps
feeling like one thing. When you change a rule here, change the code to
match (and vice versa).

## Look

**Material You (MD3), dark.** All colors come from `services/Colors.qml`
roles. Never hard-code colors except the two privacy accents (mic `#ffb74d`,
camera `#81c784`) and the force-quit Kill button's red (`#d32f2f`).

- Text on surfaces: `surfaceText`, secondary text `surfaceVariantText`.
- Accent / "on" state: `primary` fill with `primaryText` on top.
- Selected chips/segments: `secondaryContainer` + `secondaryContainerText`.
- Off/disabled glyphs: `outline`. Errors: `error`.
- The text roles are renamed (`primaryText`, not `onPrimary`): QML treats
  properties named `onXxx` as signal handlers.

**Icons: Material Symbols Rounded only**, via `components/MaterialIcon.qml`
(ligature names like `"wifi"`, `"chevron_right"`). Outlined (`fill: 0`) by
default; filled (`fill: 1`) for "on"/active states and inside filled
circles. App icons (tray, per-app volume, privacy) use `IconImage` with the
system icon theme.

- `MaterialIcon` is exactly `size`×`size` (the glyph's design square, placed
  0.1 em up and rendered unhinted), so `anchors.centerIn` centers the icon
  itself. Don't wrap it in fudge offsets.
- Glyphs that aren't visually centered in their box (e.g. partial
  `wifi_1_bar`) get a faint full glyph behind them (`ListRow.iconBackdrop`).

**Typography: Inter.** Exactly two sizes in panels:

| Role | Size | Weight | How |
|---|---|---|---|
| text | `Theme.fontSize` (12) | Medium | `Label {}` |
| subtext | `Theme.subtextSize` (11) | Normal | `Label { secondary: true }` |
| page title | `Theme.fontSize + 3` | DemiBold | `PageHeader` only |

Don't set `font.pixelSize` on a `Label` in the control center. Numbers that
change (%, times, clock) use `font.features: { "tnum": 1 }` so they don't
jitter.

**Shapes.** Everything is rounded; nothing has square corners.

| Element | Size / radius |
|---|---|
| Bar | `Theme.barHeight` 34, transparent |
| Bar pill | height `Theme.pillHeight` 26, radius = height/2 |
| Control center panel | width 360, radius 26, padding 12 |
| Bar popout card | radius 22, padding 14 (menus 6) |
| Tile (card inside a panel) | radius 18 |
| List row / menu row | height 40 (48 with subtitle) / 32, radius 12 / 10 |
| Icon badge circle | 30 px, glyph 17 |
| Gaps | `Theme.gap` 6 between pills, 8 between tiles |

**Glass.** Panels, popouts and the launcher have niri's live background
blur behind a faint tint and an outline (`components/Glass.qml`, tuned in
`services/Theme.qml`: `glassTint` / `glassOpacity`, `glassOutline`,
`glassTileOpacity` for cards/buttons inside panels).

The blur is requested by the panel's own window with
`BackgroundEffect.blurRegion` (Quickshell 0.3+, the ext-background-effect
protocol): niri blurs exactly that area of the surface, live, and the area
can move or change size every frame, so the blur follows open/close clips,
height changes and slides with no snapshot and no surface resizing.

- Point the `Region` at the clipping item (`item: card`, `radius: 22`).
  `Region` only follows its item's own x/y/size, not animated parents or
  transforms; for those use a stand-in item whose geometry is computed from
  the animation (`LauncherPanel.qml`).
- Turn the region off for the last bit of a close, which is a fade, so no
  blurred sliver lingers. "Off" must still be a 1x1 px region, never an
  empty one: Quickshell sends an empty region as null, and niri then applies
  the effect (saturation) to the whole surface, which for our full-screen
  surfaces flashes the entire screen.
- Each surface namespace needs a niri layer-rule with `xray false` (blur
  what's behind, not just the wallpaper) and optionally `saturation`. Blur
  strength (`passes`/`offset`) is global, in `blur {}`.

**Brightness film** (`components/BrightnessFilm.qml`, used on the launcher
pill). On open it snapshots the screen behind the pill, counts the share of
light pixels on the GPU, and if that's over `threshold` lays one even grey
film over the whole pill, so white text stays readable. It's static on
purpose: niri's blur under it stays live, and a per-pixel film that chased
moving content lagged visibly behind it. Keep the ScreencopyView's
`captureSource` constant (toggling it crashes Qt Wayland).

Cards inside glass panels are `controlcenter/Tile.qml`. Avoid nesting cards
in cards: a submenu is one flat list directly on the panel.

## Motion

Smooth over flashy. Nothing pops; nothing lingers.

| What | Duration | Easing |
|---|---|---|
| Panel/popout open | 280–320 ms | `OutQuint` |
| Panel/popout close | 200–220 ms | `OutCubic` |
| Submenu page slide (x ±48 + fade) | 260 ms | `OutQuint` |
| Height change of open content | 220–260 ms | `OutCubic` |
| Switch knob, toggles | 260 ms | `OutCubic` |
| Color change | 180–200 ms | `ColorAnimation` |
| Hover / press state layer | 110–120 ms | linear |

- **Open** = the panel's clip height grows down from the bar with the glass
  inside it. Content opacity is `min(1, progress * 1.4)` (it trails the
  reveal), and the whole panel opacity is `min(1, progress * 4)`, so the
  last quarter of a close is a fade, not an empty sliver.
- **State layers**: hover = color at 0.08–0.10 opacity, pressed =
  0.14–0.16, using the item's own content color.
- **Pixel stability**: anything that slides must keep a constant size and a
  whole-pixel position on the other axis (`y: Math.round(...)`). Changing
  size while moving re-rounds the position and makes it jump.

### Never resize a layer surface per frame

Resizing a Wayland layer surface costs a compositor round-trip plus a GPU
buffer reallocation, and that is what makes animations stutter. The pattern
(see `ControlCenter.qml`, `components/BarPopout.qml`):

1. The surface stays **mapped at 1×1 and click-through** (empty `mask`)
   while closed, so opening never waits on window creation.
2. On open it takes its final size **once**: the whole screen *below the
   bar*. That keeps the bar clickable while a panel is open, and the empty
   area doubles as the click-outside-to-close catcher.
3. All motion is QML (clip height, opacity, translate) on the GPU.
4. Blur comes from niri via `BackgroundEffect.blurRegion`, which moves with
   the animation; never from resizing the panel surface.

## Interaction

**Bar pills**

- Status icons (Wi-Fi, Bluetooth, sound, battery): left click opens the
  matching control-center page (again closes it, `Ui.toggleCcPage`), right
  click is the quick toggle (Wi-Fi on/off, Bluetooth on/off, mute, cycle
  power mode).
- Other pills: left click = the primary action (play/pause on the media
  icon), right click = the matching popout.
- Middle click = secondary action where there is one. Scroll = adjust
  (volume 5%, skip track).
- Hover feedback on every clickable thing; the pointer becomes a hand.

**Panels and popouts**

- One open at a time: `Ui.popout` holds which bar popout is open (`media`,
  `privacy`, `tray`, `stats`, `calendar`), and opening one closes the
  control center (and vice versa). Clicking anywhere else on the bar
  closes the control center (the click still reaches that pill).
- Control-center pages have a fixed left-to-right order (`pageOrder`:
  main, Wi-Fi, Bluetooth, Sound, ...), matching the bar icons; switching
  pages slides in that direction. Add new pages to `pageOrder`.
- Hover tooltips on bar icons: a non-modal `BarPopout` after ~450 ms hover
  (title + secondary lines), sliding between neighbouring icons, hidden on
  click or while a panel is open (see `Status.qml`).
- Inline editing in the bar (workspace rename) takes keyboard focus; Enter,
  the same shortcut again, or a click anywhere else saves (bar click
  hit-test + `components/ClickCatcher.qml` for the rest of the screen); Esc
  cancels. Show the saved value immediately, don't wait for the round-trip.
- Close on Esc or a click **anywhere** outside: below the bar (the panel's
  own full-screen surface), on the bar (a pass-through `MouseArea` in
  `Bar.qml`), or on another screen (`ClickCatcher`). All three call
  `Ui.outsideClick()`, the single rule: a click on the thing's own pill is
  left to that pill's toggle (`Ui.popoutAnchor`, set by `BarPopout`; the
  status pill for the control center); anything else closes it and still
  does what it normally does. New popouts get this for free by using
  `BarPopout` and `Ui.popout`. Esc in a submenu goes back first.
- Close on keyboard window actions too: `Niri.userAction` (workspace
  switch, focus change, window move/resize, overview) closes every panel
  and popout. Open/close of our own panels moves focus, so `Ui.quiet(ms)`
  suppresses this briefly; call it before any shell action that relayouts
  windows itself (the Displays page does).
- Hover-only popouts (privacy tooltip) are non-modal and fully click-through.
- Every panel is reachable over IPC (`qs ipc call cc …`, `qs ipc call bar …`)
  so it can be bound to a key. Add the binding to `niri/binds.kdl` with a
  `hotkey-overlay-title` so it shows in Mod+/.

**Launcher** (tap Super; `launcher/LauncherPanel.qml`, state + search in
`services/Launcher.qml`). A liquid-glass search pill (height 56, radius 28:
lighter tint, top sheen, gradient rim) at 22% of the screen height, with a
glass results card (radius 22) under it. Rows are 52 px. Nothing typed
shows your most-launched apps. A prefix typed first turns into a mode chip:
`/` files and folders (`fd` over `~`), `?` web (new Firefox window; URLs
open directly). Backspace on an empty field leaves the mode. Enter
opens, Shift+Enter shows a file in Dolphin. Add a mode in `Launcher.prefixes`
plus a results list.

**Move cursor.** While Mod+Alt+CapsLock is held (CapsLock = keyd's `nav`
layer, used to move columns), `overlays/MoveCursor.qml` shows a left-right
cursor. Held keys come from `keyd listen` (`services/KeyLayers.qml`), which
needs the `keyd` group.

**Snipping tool** (Print, Mod+Shift+S, "snip" in the launcher;
`overlays/Snipper.qml`, state + saving in `services/Snip.qml`). Every
screen freezes (a ScreencopyView snapshot taken while the surface is still
1x1, so it never sees itself) and dims; a small opaque card bottom middle on
the focused screen lists the keys. Each press starts a new box, and
release captures it: no confirm step. Space = the whole screen under the
pointer, W = the focused window (niri's `screenshot-window`), Tab =
settings (incl. the save folder, picked with kdialog), Esc = cancel. The
hints on the card are clickable too. The pixels come from `grim` (Qt
can't save the view at exact size on fractional scales), cropped with
`magick`, then `wl-copy` and optionally saved (default `~/Downloads/Screenshots`).

**Shortcut viewer** (Super+/; `overlays/ShortcutViewer.qml`, data in
`services/Shortcuts.qml`). A glass card: search bar, the list grouped by
category, and a keyboard colored by category. It reads niri's binds.kdl
and /etc/keyd/default.conf live, and adds built-ins (Ctrl+Alt+Fn,
Super+drag). System shortcuts only, no in-app ones. Held modifiers come from
keyd (`KeyLayers`); clicking a modifier key latches it (a Super tap does
nothing while the viewer is open).
In a layer, colored keys are taken and plain keys are free; key captions
use a 9 px size (the one exception to the two-size rule). The category
colors in `Shortcuts.categories` are the only other hard-coded colors:
they only have to be told apart. Untitled binds are named from their
action, so give new binds a `hotkey-overlay-title`. Key captions use
`Shortcuts.shortTitle` (overrides in `shortNames`). Caps + other modifiers
are worked out from what keyd sends (Caps+Super+I = Super+Up).

**Picker** (Super+. emoji & symbols, Super+V clipboard;
`overlays/PickerPanel.qml`, data in `services/Picker.qml`). Modelled on
Windows' panel: 372x470 glass card, tabs on top, an 8-column emoji grid
with group tabs along the bottom, clipboard entries as cards. It closes
the moment you're done (pick, Esc, click outside), then types into the
window you were in with wtype (clipboard: copy + Ctrl+V, Ctrl+Shift+V in
terminals). Clipboard history is cliphist, fed by niri's startup
`wl-paste --watch cliphist store`. Emoji use Noto Color Emoji (the Pixel look). Tabs run clipboard → emoji → math & symbols; Home / End switch them (the tab underline stretches as it slides: SlidingUnderline; the selected icon fills, without animating: Qt's own rasterizer leaves gaps in filled Material glyphs, so MaterialIcon draws filled ones with FreeType). Shift+arrows jump a section; the bottom section bar (emoji and symbols) follows the highlighted cell. Grid emoji are drawn at 52px and scaled 0.5: at 1.75x Qt draws small Noto flags shrunken and off-center. Emoji names are their :shortcode: as words. Emoji carry gemoji :shortcodes: (services/shortcodes.js) for search and the footer, and the panel can be dragged by any empty spot.

**Force quit** (Super+Q; `overlays/ForceQuitDialog.qml`,
`services/ForceQuit.qml`). The first press remembers the focused window's
process and pops up (200 ms OutBack scale from the top edge) a 440px glass card,
centered at the launcher's height (22% down),: app icon,
name and title, PID and open-window count, a 30 s countdown, and Cancel +
a red Kill button. A second Super+Q, Ctrl+Q or Kill sends SIGTERM, then
SIGKILL after 1 s. Any other key, a click outside the buttons, any niri
action, or the countdown cancels. Lone modifier presses are ignored (Super
is still down from the first press).

**Wallpaper picker** (Super+B or Super+Shift+W, "wallpaper" in the launcher;
`overlays/WallpaperPicker.qml`, `services/Wallpaper.qml`). Windows fade
away (260 ms) to a full-screen preview of the highlighted image, drawn
exactly as it will be set; a frosted strip of thumbnails sits at the
bottom (its blur is a MultiEffect over the preview, because niri's blur
can't see inside our own opaque surface). Left/Right crossfade, drag moves
the crop, scroll zooms it around the pointer (1–4x), R resets, Enter sets.
The strip fades while you drag. The wallpaper itself is ours too
(`overlays/WallpaperLayer.qml`, a background layer per screen):
Enter switches it at once under the picker, which fades out (220 ms) as
soon as the background has drawn it (`Wallpaper.shown`); elsewhere it
crossfades (450 ms). It swaps to wallpaper.py's screen-sized render when
that's written (same picture, instant). A slot only fades in after its own
new image has loaded, never with the stale one it still holds. Crops are `{x, y, zoom}` (center as a
fraction of the image); `Wallpaper.box()` and `wallpaper.py`'s
`crop_box()` must stay the same math. While browsing, `Colors.preview`
recolors the shell from the highlighted image (theme.py preview); the
real colors come from `~/.cache/quickshell/colors.json` once it's set.
Only the accent roles follow it (`Colors.themed`: primary, onPrimary,
secondary, tertiary), so icons, the clock, the play button, audio bars and
the focused-window outline take the wallpaper's color; backgrounds, menus,
text, outlines and the glass tint always keep the defaults.
Stepping is instant because nothing loads then: on open, `wallpaper.py
previews` gives ≤4608 px copies of big images (cached by path + mtime),
the picker has one layer per picture, all loaded (current picture first,
then the thumbnails, then the rest: Qt decodes one image at a time), and
`theme.py previews` returns every image's colors (cached). A step puts
that layer on top at opacity 0 and fades it in over whatever shows now;
the layers under it hide once it's opaque, so fast presses never jump
back or dip to black. Cropping (drag, scroll, the Crop row, Alt+arrows) only works in edit mode.
Edits (E): brightness/contrast/saturation/warmth, 90° rotation and flip
per image, stored next to the crop (state "adjust"). The picker shows them
with shaders/adjust.frag.in over each layer's Image (flip inside, rotate
outside = wallpaper.py's flip-then-rotate; the crop is relative to the
rotated image); wallpaper.py renders the same math with PIL LUTs, so the
set wallpaper matches the preview. Every crop/edit goes through
Wallpaper.change(), which keeps per-image undo/redo (same-kind changes
within 0.7 s are one step). The swatches show `shownPalette`: the cached
palette, or for a cropped/edited image `wallpaper.py palette` on its
thumbnail (debounced). An edited wallpaper can only be drawn from its
render, so the background keeps the old picture until it's written.
Browsing recolors only the picker's strip (`pal`): changing Colors.preview
on every step stalled the whole shell ~200 ms (QSG_RENDER_TIMING showed
blockedForSync on a window hidden under the picker). Layers stay in the
scene at opacity 0 (texture uploaded once loaded) and skip mipmaps.
On Enter the picker closes only when the background
reports (Wallpaper.shown) that its front slot is the picture just set;
an older pending notify used to close it early and flash the old one.

**Workspace names** may carry a hidden suffix (U+2063 + tag) from
`niri/scripts/ws-sync.py`, which pairs the external monitor's workspaces with
the laptop's. `services/Niri.qml` strips it, so UI code only sees the
visible name; don't read raw niri workspace names elsewhere.

**Keyboard (control center).** Interactive elements are `Focusable`
(`ccFocusable`). Arrows move spatially (`CcNav`), Enter/Space activates,
Left/Right adjust sliders. The focus ring only shows after keyboard use
(`CcNav.keyboard`). Mark the safest default item with `ccDefault` (never a
destructive toggle).

**Settings app** (Super+I, "settings" in the launcher, the CC gear;
`qs ipc call settings section <name>`): settings/SettingsWindow.qml is a
real window (FloatingWindow; niri tiles it like any app) with a sidebar.
It's created on open and destroyed on close through a LazyLoader:
toggling `visible` on a FloatingWindow segfaults in Qt Wayland
(oldestEnteredScreen). Network/Bluetooth/Sound/Display embed the CC pages
with a stand-in host (`embedded: true` hides PageHeader's back arrow).
Everything else goes through scripts/settings.py: niri input options go
to a generated ~/.config/niri/settings.kdl included last in config.kdl
(values in settings.json, only non-defaults written); idle timers restart
swayidle (`settings.py idle` at startup); default apps use xdg-mime; fonts
write gsettings, GTK settings.ini and kdeglobals. "Save display layout"
rewrites config.kdl's output blocks and puts the old file back if
`niri validate` fails. Changes apply on click, no Apply button.

## Notifications

The shell is the notification server (`services/Notifs.qml`; mako is gone,
and `~/.local/share/dbus-1/services/fr.emersion.mako.service` stops D-Bus
from auto-starting it). Pop-ups (`notifications/Popups.qml`) are minimal
glass cards top right on the focused monitor, newest on top, with a thin
countdown line along the bottom (5 s default, paused on hover; critical
ones stay). Everything is kept as history behind the bell
(`bar/Bell.qml`): click to open, right click for Do Not Disturb (no
pop-ups except critical). Opening the history clears the pop-ups.

The pop-up windows follow the popout rule: one per monitor, always
mapped, shrunk to 1x1 px when idle. Hiding (`visible: false`) or moving
a layer surface between monitors triggers the Qt Wayland
`oldestEnteredScreen` crash.

## Code conventions

- **Services** are singletons in `services/` (`pragma Singleton`). UI files
  never shell out directly for state; they read a service.
- Prefer events over polling (niri event-stream, `nmcli monitor`, D-Bus).
  When polling is needed, poll slowly and speed up only while the relevant
  UI is open.
- Long-running child processes start with `setpriv --pdeathsig TERM` so they
  die with the shell.
- A component file must not share a name with a singleton (`bar/Media.qml`
  vs `services/Media.qml` breaks loading), so bar pieces get descriptive
  names (`NowPlaying`, `PrivacyIndicator`).
- QML gotchas we've hit: no properties named `onXxx`; `readonly` properties
  can't have a `Behavior`; `Item.left/right` are FINAL; a `Repeater` over a
  JS array recreates delegates on every change (use an int model when
  delegates hold animation state); `childrenRect` in a size binding can
  loop, so use children's `implicitHeight`. No `Object.fromEntries` (QML's JS
  engine lacks it; it threw and once left the wallpaper picker unclosable).
  Close first, bookkeeping after, in every `hide()`.
- Shared look values live in `services/Theme.qml`. Add a Theme property
  rather than a magic number that another component will need.

## Testing changes

- `qs` hot-reloads, but new files need a restart, and a reload can hit a
  Qt Wayland segfault (`surface_enter`). niri runs it through
  `niri/scripts/qs-supervise.sh`, which restarts it after a crash. To restart
  by hand without parenting it to your terminal:
  `pkill -x qs; niri msg action spawn -- ~/.config/niri/scripts/qs-supervise.sh`.
- Open things via IPC and screenshot with
  `niri msg action screenshot-screen --path <scratch>/x.png` (never into or
  out of `~/Pictures/Screenshots`).
- Check `qs` output for warnings (binding loops count as bugs).
