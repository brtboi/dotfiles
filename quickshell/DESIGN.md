# Shell design guide

How the Quickshell shell (bar, control center, popouts, lock screen) looks,
moves and behaves. New features should follow it so everything keeps
feeling like one thing. When you change a rule here, change the code to
match (and vice versa).

## Look

**Material You (MD3), dark.** All colors come from `services/Colors.qml`
roles. Never hard-code colors except the two privacy accents (mic `#ffb74d`,
camera `#81c784`).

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

**Glass.** Panels and popouts use `components/Glass.qml`: a blurred snapshot
of the screen behind, a faint tint, and an outline. Tune it only in
`services/Theme.qml`:

- `glassTint` / `glassOpacity` — the grey over the blur (5% now)
- `glassBlur`, `glassSaturation` — blur strength and color
- `glassOutline` — outline alpha (panels always keep an outline)
- `glassTileOpacity` — how solid the cards/buttons inside a panel are (0.75)

Blur has two modes, swapped automatically:

- **While animating** (open, close, height changes): `Glass` blurs a screen
  snapshot taken on open, so the blur moves exactly with the clip.
- **While still**: a `components/GlassBackdrop.qml` surface (Top layer, under
  the panel, click-through) gets niri's *live* blur via the
  `quickshell-glass-<radius>` layer-rules in `niri/config.kdl`, and
  `Glass.live` hides the snapshot. niri's global `blur {}` is tuned to look
  like the snapshot blur, so the swap is invisible.

**Brightness film** (`components/BrightnessFilm.qml`, launcher pill):
glass with no tint stays readable on bright backgrounds because a grey
film darkens only the too-bright parts, live. niri's blur can't be read or
filtered, so a live screen capture of the area is measured with our own
film/sheen worked back out (`shaders/film_map.frag`). Tune `knee`,
`target`, `maxFilm`; rebuild shaders with `shaders/build.sh`. Never switch
a `ScreencopyView`'s `captureSource` while a surface appears (it crashed
Qt Wayland); toggle `live` instead.

**Preferred (Quickshell 0.3+): `BackgroundEffect`.** A surface can ask
niri to blur just some areas of itself (`BackgroundEffect.blurRegion`, the
ext-background-effect protocol), and those areas can move every frame, so
the blur is niri's live blur even while animating, with no snapshot and no
`GlassBackdrop`. `Region` only follows its item's own x/y/size, so give it
stand-in items computed from the animation (see `LauncherPanel.qml`).
Tune per surface with a niri layer-rule on the namespace (`xray false`,
`saturation`). The launcher uses this; the other panels still use the
snapshot + `GlassBackdrop` pair below until they're moved over.

A new glass panel = `Glass` + `GlassBackdrop` with the same rect and radius
(see `BarPopout.qml`). A new radius needs its own layer-rule.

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
4. Blur comes from `Glass` while moving and from a separate `GlassBackdrop`
   surface (sized once) while still, never from resizing the panel surface.

## Interaction

**Bar pills**

- Left click = the quick toggle / primary action (Wi-Fi on/off, mute, cycle
  power mode, play/pause on the media icon).
- Right click = open the matching control-center page or popout.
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

**Workspace names** may carry a hidden suffix (U+2063 + tag) from
`niri/scripts/ws-sync`, which pairs the external monitor's workspaces with
the laptop's. `services/Niri.qml` strips it, so UI code only sees the
visible name; don't read raw niri workspace names elsewhere.

**Keyboard (control center).** Interactive elements are `Focusable`
(`ccFocusable`). Arrows move spatially (`CcNav`), Enter/Space activates,
Left/Right adjust sliders. The focus ring only shows after keyboard use
(`CcNav.keyboard`). Mark the safest default item with `ccDefault` (never a
destructive toggle).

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
  loop, so use children's `implicitHeight`.
- Shared look values live in `services/Theme.qml`. Add a Theme property
  rather than a magic number that another component will need.

## Testing changes

- `qs` hot-reloads, but new files need a restart, and a reload can hit a
  Qt Wayland segfault (`surface_enter`). niri runs it through
  `niri/scripts/qs-supervise`, which restarts it after a crash. To restart
  by hand without parenting it to your terminal:
  `pkill -x qs; niri msg action spawn -- ~/.config/niri/scripts/qs-supervise`.
- Open things via IPC and screenshot with
  `niri msg action screenshot-screen --path <scratch>/x.png` (never into or
  out of `~/Pictures/Screenshots`).
- Check `qs` output for warnings (binding loops count as bugs).
