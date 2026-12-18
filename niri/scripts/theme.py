#!/usr/bin/env python3
"""Recolor the desktop from a wallpaper (Material You, via matugen).

  theme.py apply IMAGE     write every app's colors and tell running apps
  theme.py preview IMAGE   print the shell's colors.json for IMAGE (for the
                           wallpaper picker's live preview), write nothing

matugen picks the scheme (dark, tonal spot); everything else is here, one
writer per app. Generated files go under ~/.cache/theme unless the app
needs them elsewhere:

  shell      ~/.cache/quickshell/colors.json          (live, Colors.qml)
  niri       ~/.cache/theme/niri.kdl, focus ring      (live, included by config.kdl)
  kitty      ~/.cache/theme/kitty.conf, incl. ANSI     (live, SIGUSR1)
             The 16 ANSI colors are also what starship, fzf, eza and zsh
             highlighting draw with, so the shell follows the terminal.
  yazi       ~/.config/yazi/flavors/matugen.yazi       (next start; gitignored)
  VS Code    "workbench.colorCustomizations" block in its settings.json (live)
  KDE / Qt   ~/.local/share/color-schemes/MaterialYou{A,B}.colors + plasma-apply-colorscheme (live)
  GTK        ~/.config/gtk-{3,4}.0/colors.css (Breeze's color names; new windows)
  Firefox    ~/.cache/theme/firefox.css, loaded by the profile's userChrome.js
             (live, on next window focus)
"""
import colorsys
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

HOME = Path.home()
OUT = HOME / ".cache/theme"


# ---------------------------------------------------------------- colors

def matugen(image):
    """{role: '#rrggbb'} for the dark scheme, roles in matugen's snake_case."""
    # matugen reads the whole image; a small copy is just as good and fast.
    from PIL import Image, ImageOps
    with Image.open(image) as im:
        im.draft("RGB", (512, 512))
        im = ImageOps.exif_transpose(im).convert("RGB")
        im.thumbnail((512, 512))
        with tempfile.NamedTemporaryFile(suffix=".png", delete=False) as f:
            im.save(f, "PNG")
            small = f.name
    try:
        args = ["matugen", "image", small, "--json", "hex", "--dry-run", "-m", "dark",
                "-t", "scheme-tonal-spot", "--source-color-index", "0"]
        r = subprocess.run(args, capture_output=True, text=True)
        if r.returncode != 0:   # older matugen: no --source-color-index
            r = subprocess.run([a for a in args if a not in ("--source-color-index", "0")],
                               capture_output=True, text=True, check=True)
    finally:
        os.unlink(small)
    data = json.loads(r.stdout[r.stdout.index("{"):])
    colors = data.get("colors", data)
    out = {}
    for role, v in colors.items():
        if isinstance(v, str):              # {"colors": {"dark": {...}}} style handled below
            out[role] = v
        elif isinstance(v, dict):
            # {"primary": {"dark": "#..", "light": ..}} or {"primary": {"dark": {"color": ..}}}
            d = v.get("dark", v.get("default"))
            if isinstance(d, dict):
                d = d.get("color") or d.get("hex")
            if isinstance(d, str):
                out[role] = d
    if "primary" not in out and isinstance(colors.get("dark"), dict):
        out = dict(colors["dark"])
    out = {k: v.lower() if v.startswith("#") else v for k, v in out.items() if isinstance(v, str)}
    # Newer matugen may lack the container ramp or surface_container; fill in.
    out.setdefault("surface_container", out.get("surface_variant", out["surface"]))
    for k in ("surface_container_lowest", "surface_container_low"):
        out.setdefault(k, out["surface"])
    for k in ("surface_container_high", "surface_container_highest"):
        out.setdefault(k, out["surface_container"])
    return out


def hx(c):
    c = c.lstrip("#")
    return tuple(int(c[i:i + 2], 16) / 255 for i in (0, 2, 4))


def tohex(rgb):
    return "#" + "".join(f"{round(min(1, max(0, v)) * 255):02x}" for v in rgb)


def mix(a, b, t):
    return tohex(tuple(x + (y - x) * t for x, y in zip(hx(a), hx(b))))


def ansi(c):
    """16 terminal colors: the usual hues, pastel like M3's dark roles,
    nudged a little toward the scheme's primary hue so they sit with it."""
    ph, _, _ = colorsys.rgb_to_hls(*hx(c["primary"]))

    def tone(hue_deg, light, sat):
        h = hue_deg / 360
        d = ((ph - h + 0.5) % 1) - 0.5          # shortest way to the primary hue
        h = (h + max(-0.04, min(0.04, d * 0.25))) % 1
        return tohex(colorsys.hls_to_rgb(h, light, sat))

    hues = {"red": 4, "green": 110, "yellow": 45, "blue": 215, "magenta": 300, "cyan": 180}
    normal = {k: tone(h, 0.74, 0.62) for k, h in hues.items()}
    bright = {k: tone(h, 0.84, 0.70) for k, h in hues.items()}
    order = ["red", "green", "yellow", "blue", "magenta", "cyan"]
    return ([c["surface_container_highest"]] + [normal[k] for k in order] + [c["on_surface_variant"]]
            + [c["outline"]] + [bright[k] for k in order] + [c["on_surface"]])


def write(path, text):
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_name(f".{path.name}.tmp")
    tmp.write_text(text)
    tmp.replace(path)


def run(*args):
    try:
        subprocess.run(args, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=10)
    except (OSError, subprocess.TimeoutExpired):
        pass


# ---------------------------------------------------------------- writers

def shell_json(c):
    keys = ["primary", "on_primary", "primary_container", "on_primary_container", "secondary",
            "secondary_container", "on_secondary_container", "tertiary", "error", "surface",
            "surface_container_low", "surface_container", "surface_container_high",
            "surface_container_highest", "on_surface", "on_surface_variant", "outline", "outline_variant"]
    camel = lambda k: re.sub(r"_(\w)", lambda m: m.group(1).upper(), k)
    d = {camel(k): c[k] for k in keys if k in c}
    d["glassTint"] = c["surface_container"]
    return json.dumps(d, indent=1)


def shell(c):
    write(HOME / ".cache/quickshell/colors.json", shell_json(c))


def niri(c):
    write(OUT / "niri.kdl", f"""// Generated by niri/scripts/theme.py from the wallpaper.
layout {{
    focus-ring {{
        active-color "{c['primary']}"
        inactive-color "{c['outline_variant']}"
    }}
}}
""")


def kitty(c):
    a = ansi(c)
    lines = [
        "# Generated by niri/scripts/theme.py from the wallpaper.",
        f"foreground {c['on_surface']}", f"background {c['surface']}",
        f"selection_foreground {c['on_primary']}", f"selection_background {c['primary']}",
        f"cursor {c['primary']}", f"cursor_text_color {c['surface']}", f"url_color {c['primary']}",
        f"active_border_color {c['primary']}", f"inactive_border_color {c['outline_variant']}",
        f"active_tab_foreground {c['on_primary']}", f"active_tab_background {c['primary']}",
        f"inactive_tab_foreground {c['on_surface_variant']}",
        f"inactive_tab_background {c['surface_container_high']}",
        f"tab_bar_background {c['surface']}",
    ] + [f"color{i} {v}" for i, v in enumerate(a)]
    write(OUT / "kitty.conf", "\n".join(lines) + "\n")
    run("pkill", "-USR1", "-x", "kitty")


def yazi(c):
    err, on_err = c.get("error", "#ffb4ab"), c.get("on_error", "#690005")
    errc, on_errc = c.get("error_container", "#93000a"), c.get("on_error_container", "#ffdad6")
    pill = lambda fg, bg, bold=False: f'{{ fg = "{fg}", bg = "{bg}"{", bold = true" if bold else ""} }}'
    write(HOME / ".config/yazi/flavors/matugen.yazi/flavor.toml", f"""# Generated by niri/scripts/theme.py from the wallpaper.

[mgr]
cwd = {{ fg = "{c['primary']}" }}
hovered = {{ fg = "{c['on_primary_container']}", bg = "{c['primary_container']}" }}
preview_hovered = {{ underline = true }}
find_keyword = {{ fg = "{c['tertiary']}", bold = true, italic = true, underline = true }}
marker_selected = {{ fg = "{c['primary']}", bg = "{c['primary']}" }}
border_style = {{ fg = "{c['outline_variant']}" }}

[mode]
normal_main = {pill(c['on_primary'], c['primary'], True)}
normal_alt  = {pill(c['on_primary_container'], c['primary_container'])}
select_main = {pill(on_err, err, True)}
select_alt  = {pill(on_errc, errc)}
unset_main  = {pill(on_err, err, True)}
unset_alt   = {pill(on_errc, errc)}

[status]
perm_sep        = {{ fg = "{c['outline']}" }}
progress_label  = {{ fg = "{c['on_surface']}", bold = true }}
progress_normal = {{ fg = "{c['primary']}", bg = "{c['surface_container_high']}" }}
progress_error  = {{ fg = "{err}", bg = "{c['surface_container_high']}" }}
""")


VSCODE = HOME / ".config/Code/User/settings.json"
VS_BEGIN, VS_END = "  // theme.py: begin (generated from the wallpaper)", "  // theme.py: end"


def vscode(c):
    """Recolor the workbench (not syntax) over the Dark Modern theme."""
    if not VSCODE.exists():
        return
    s, a = c, lambda col, alpha: col + alpha
    cc = {
        "focusBorder": s["primary"],
        "foreground": s["on_surface"], "descriptionForeground": s["on_surface_variant"],
        "widget.border": s["outline_variant"], "sash.hoverBorder": s["primary"],
        "button.background": s["primary"], "button.foreground": s["on_primary"],
        "button.hoverBackground": mix(s["primary"], s["on_primary"], 0.12),
        "button.secondaryBackground": s["secondary_container"],
        "button.secondaryForeground": s["on_secondary_container"],
        "badge.background": s["primary"], "badge.foreground": s["on_primary"],
        "activityBarBadge.background": s["primary"], "activityBarBadge.foreground": s["on_primary"],
        "progressBar.background": s["primary"],
        "editor.background": s["surface"], "editorGutter.background": s["surface"],
        "editor.lineHighlightBackground": a(s["surface_container_high"], "80"),
        "editor.selectionBackground": a(s["primary"], "40"),
        "editor.inactiveSelectionBackground": a(s["primary"], "20"),
        "editorCursor.foreground": s["primary"],
        "editorLineNumber.foreground": s["outline"],
        "editorLineNumber.activeForeground": s["on_surface"],
        "editorWidget.background": s["surface_container"],
        "editorSuggestWidget.background": s["surface_container"],
        "editorSuggestWidget.selectedBackground": s["secondary_container"],
        "editorHoverWidget.background": s["surface_container"],
        "editorGroupHeader.tabsBackground": s["surface_container_low"],
        "editorGroup.border": s["outline_variant"],
        "tab.activeBackground": s["surface"], "tab.inactiveBackground": s["surface_container_low"],
        "tab.activeForeground": s["on_surface"], "tab.inactiveForeground": s["on_surface_variant"],
        "tab.activeBorderTop": s["primary"], "tab.border": s["surface_container_low"],
        "sideBar.background": s["surface_container_low"], "sideBar.foreground": s["on_surface_variant"],
        "sideBar.border": s["surface_container_low"],
        "sideBarSectionHeader.background": s["surface_container_low"],
        "sideBarTitle.foreground": s["on_surface"],
        "activityBar.background": s["surface_container_low"], "activityBar.foreground": s["on_surface"],
        "activityBar.inactiveForeground": s["outline"], "activityBar.activeBorder": s["primary"],
        "activityBar.border": s["surface_container_low"],
        "titleBar.activeBackground": s["surface_container_low"],
        "titleBar.inactiveBackground": s["surface_container_low"],
        "titleBar.activeForeground": s["on_surface"], "titleBar.border": s["surface_container_low"],
        "statusBar.background": s["surface_container_low"], "statusBar.foreground": s["on_surface_variant"],
        "statusBar.border": s["surface_container_low"],
        "statusBar.noFolderBackground": s["surface_container_low"],
        "statusBarItem.remoteBackground": s["primary"], "statusBarItem.remoteForeground": s["on_primary"],
        "panel.background": s["surface"], "panel.border": s["outline_variant"],
        "panelTitle.activeBorder": s["primary"],
        "terminal.background": s["surface"], "terminal.foreground": s["on_surface"],
        "terminalCursor.foreground": s["primary"],
        "list.activeSelectionBackground": s["secondary_container"],
        "list.activeSelectionForeground": s["on_secondary_container"],
        "list.inactiveSelectionBackground": a(s["secondary_container"], "99"),
        "list.hoverBackground": a(s["surface_container_highest"], "99"),
        "list.highlightForeground": s["primary"], "list.focusOutline": s["primary"],
        "input.background": s["surface_container"], "input.border": s["outline_variant"],
        "inputOption.activeBorder": s["primary"],
        "dropdown.background": s["surface_container"], "dropdown.border": s["outline_variant"],
        "quickInput.background": s["surface_container"],
        "quickInputList.focusBackground": s["secondary_container"],
        "menu.background": s["surface_container"], "menu.selectionBackground": s["secondary_container"],
        "textLink.foreground": s["primary"], "textLink.activeForeground": s["primary"],
        "scrollbarSlider.background": a(s["outline"], "40"),
        "scrollbarSlider.hoverBackground": a(s["outline"], "66"),
        "scrollbarSlider.activeBackground": a(s["outline"], "88"),
    }
    for i, name in enumerate(["Black", "Red", "Green", "Yellow", "Blue", "Magenta", "Cyan", "White"]):
        cc[f"terminal.ansi{name}"] = ansi(c)[i]
        cc[f"terminal.ansiBright{name}"] = ansi(c)[i + 8]
    block = "\n".join([VS_BEGIN, '  "workbench.colorCustomizations": '
                       + json.dumps(cc, indent=2).replace("\n", "\n  ") + ",", VS_END])
    text = VSCODE.read_text()
    if VS_BEGIN in text:
        text = re.sub(re.escape(VS_BEGIN) + r".*?" + re.escape(VS_END), lambda _: block, text, flags=re.S)
    else:
        if '"workbench.colorCustomizations"' in text:
            return   # hand-made customizations: don't fight them
        i = text.index("{") + 1
        text = text[:i] + "\n" + block + text[i:]
    write(VSCODE, text)


def kde(c):
    """A KDE color scheme. plasma-apply-colorscheme won't re-apply the
    scheme that's already set, so alternate between two names."""
    rgb = lambda col: ",".join(str(round(v * 255)) for v in hx(col))
    s = c

    def colors(bg, alt, fg, inactive):
        return {
            "BackgroundNormal": bg, "BackgroundAlternate": alt,
            "ForegroundNormal": fg, "ForegroundInactive": inactive,
            "ForegroundActive": s["primary"], "ForegroundLink": s["primary"],
            "ForegroundVisited": s["tertiary"], "ForegroundNegative": s.get("error", "#ffb4ab"),
            "ForegroundNeutral": ansi(c)[3], "ForegroundPositive": ansi(c)[2],
            "DecorationFocus": s["primary"], "DecorationHover": s["primary"],
        }
    sets = {
        "View": colors(s["surface"], s["surface_container_low"], s["on_surface"], s["on_surface_variant"]),
        "Window": colors(s["surface_container"], s["surface_container_low"], s["on_surface"], s["on_surface_variant"]),
        "Button": colors(s["surface_container_high"], s["surface_container"], s["on_surface"], s["on_surface_variant"]),
        "Selection": colors(s["primary"], s["primary_container"], s["on_primary"], s["on_primary_container"]),
        "Tooltip": colors(s["surface_container_highest"], s["surface_container_high"], s["on_surface"], s["on_surface_variant"]),
        "Complementary": colors(s["surface_container_low"], s["surface"], s["on_surface"], s["on_surface_variant"]),
        "Header": colors(s["surface_container_low"], s["surface"], s["on_surface"], s["on_surface_variant"]),
    }
    sets["Header][Inactive"] = sets["Header"]
    out = []
    for name, keys in sets.items():
        out.append(f"[Colors:{name}]")
        out += [f"{k}={rgb(v)}" for k, v in keys.items()]
        out.append("")
    out += ["[WM]", f"activeBackground={rgb(s['surface_container_low'])}",
            f"activeForeground={rgb(s['on_surface'])}", f"inactiveBackground={rgb(s['surface_container_low'])}",
            f"inactiveForeground={rgb(s['on_surface_variant'])}", ""]
    d = HOME / ".local/share/color-schemes"
    cur = subprocess.run(["kreadconfig6", "--group", "General", "--key", "ColorScheme"],
                         capture_output=True, text=True).stdout.strip()
    name = "MaterialYouB" if cur == "MaterialYouA" else "MaterialYouA"
    write(d / f"{name}.colors", "\n".join(
        ["[General]", f"Name=Material You ({name[-1]})", "ColorScheme=" + name, ""] + out))
    if shutil.which("plasma-apply-colorscheme"):
        run("plasma-apply-colorscheme", name)


def gtk(c):
    """Breeze-GTK reads its palette from colors.css (KDE writes it when
    Plasma runs; under niri we do)."""
    s = c
    m = {
        "theme_bg_color": s["surface_container"], "theme_fg_color": s["on_surface"],
        "theme_base_color": s["surface"], "theme_text_color": s["on_surface"],
        "theme_selected_bg_color": s["primary"], "theme_selected_fg_color": s["on_primary"],
        "theme_hovering_selected_bg_color": s["primary"],
        "theme_unfocused_bg_color": s["surface_container"], "theme_unfocused_fg_color": s["on_surface"],
        "theme_unfocused_base_color": s["surface"], "theme_unfocused_text_color": s["on_surface"],
        "theme_unfocused_selected_bg_color": s["primary_container"],
        "theme_unfocused_selected_fg_color": s["on_primary_container"],
        "theme_titlebar_background": s["surface_container_low"], "theme_titlebar_foreground": s["on_surface"],
        "theme_titlebar_background_light": s["surface_container"],
        "theme_titlebar_background_backdrop": s["surface_container_low"],
        "theme_titlebar_foreground_backdrop": s["on_surface_variant"],
        "theme_header_background": s["surface_container_low"], "theme_header_foreground": s["on_surface"],
        "theme_header_background_light": s["surface_container"],
        "theme_header_background_backdrop": s["surface_container_low"],
        "theme_header_foreground_backdrop": s["on_surface_variant"],
        "theme_button_background_normal": s["surface_container_high"],
        "theme_button_foreground_normal": s["on_surface"],
        "theme_button_background_backdrop": s["surface_container_high"],
        "theme_button_foreground_backdrop": s["on_surface_variant"],
        "theme_button_decoration_focus": s["primary"], "theme_button_decoration_hover": s["primary"],
        "theme_button_decoration_focus_backdrop": s["primary"],
        "theme_button_decoration_hover_backdrop": s["primary"],
        "theme_view_active_decoration_color": s["primary"], "theme_view_hover_decoration_color": s["primary"],
        "content_view_bg": s["surface"], "borders": s["outline_variant"],
        "unfocused_borders": s["outline_variant"], "link_color": s["primary"],
        "link_visited_color": s["tertiary"], "error_color": s.get("error", "#ffb4ab"),
        "warning_color": ansi(c)[3], "success_color": ansi(c)[2],
        "tooltip_background": s["surface_container_highest"], "tooltip_text": s["on_surface"],
        "insensitive_bg_color": s["surface_container_low"],
        "insensitive_fg_color": s["outline"], "insensitive_base_color": s["surface_container_low"],
        "insensitive_base_fg_color": s["outline"], "insensitive_borders": s["outline_variant"],
        "insensitive_selected_bg_color": s["surface_container_low"],
        "insensitive_selected_fg_color": s["outline"],
        "insensitive_unfocused_bg_color": s["surface_container_low"],
        "insensitive_unfocused_fg_color": s["outline"],
        "insensitive_unfocused_selected_bg_color": s["surface_container_low"],
        "insensitive_unfocused_selected_fg_color": s["outline"],
        # libadwaita / adw-gtk3 names, for apps that use them
        "accent_color": s["primary"], "accent_bg_color": s["primary"], "accent_fg_color": s["on_primary"],
        "window_bg_color": s["surface_container"], "window_fg_color": s["on_surface"],
        "view_bg_color": s["surface"], "view_fg_color": s["on_surface"],
        "headerbar_bg_color": s["surface_container_low"], "headerbar_fg_color": s["on_surface"],
        "card_bg_color": s["surface_container_high"], "card_fg_color": s["on_surface"],
        "popover_bg_color": s["surface_container"], "popover_fg_color": s["on_surface"],
        "dialog_bg_color": s["surface_container"], "dialog_fg_color": s["on_surface"],
        "sidebar_bg_color": s["surface_container_low"], "sidebar_fg_color": s["on_surface"],
    }
    lines = ["/* Generated by niri/scripts/theme.py from the wallpaper. */"]
    for k, v in m.items():
        lines.append(f"@define-color {k}_breeze {v};")
        lines.append(f"@define-color {k} {v};")
    css = "\n".join(lines) + "\n"
    for v in ("gtk-3.0", "gtk-4.0"):
        write(HOME / ".config" / v / "colors.css", css)


def firefox(c):
    s = c
    write(OUT / "firefox.css", f"""/* Generated by niri/scripts/theme.py from the wallpaper; loaded by userChrome.js. */
@-moz-document url-prefix("chrome://browser/content/") {{
  :root {{
    --toolbox-bgcolor: {s['surface_container_low']} !important;
    --toolbox-bgcolor-inactive: {s['surface_container_low']} !important;
    --toolbox-textcolor: {s['on_surface']} !important;
    --toolbox-textcolor-inactive: {s['on_surface_variant']} !important;
    --lwt-accent-color: {s['surface_container_low']} !important;
    --lwt-text-color: {s['on_surface']} !important;
    --toolbar-bgcolor: {s['surface_container']} !important;
    --toolbar-color: {s['on_surface']} !important;
    --tab-selected-bgcolor: {s['surface_container_highest']} !important;
    --tab-selected-textcolor: {s['on_surface']} !important;
    --tab-hover-background-color: {s['surface_container_high']} !important;
    --toolbar-field-background-color: {s['surface_container_high']} !important;
    --toolbar-field-color: {s['on_surface']} !important;
    --toolbar-field-focus-background-color: {s['surface_container_highest']} !important;
    --toolbar-field-focus-color: {s['on_surface']} !important;
    --toolbar-field-focus-border-color: {s['primary']} !important;
    --urlbar-box-bgcolor: {s['surface_container_highest']} !important;
    --focus-outline-color: {s['primary']} !important;
    --color-accent-primary: {s['primary']} !important;
    --color-accent-primary-hover: {mix(s['primary'], s['on_primary'], 0.12)} !important;
    --button-primary-bgcolor: {s['primary']} !important;
    --button-primary-color: {s['on_primary']} !important;
    --arrowpanel-background: {s['surface_container']} !important;
    --arrowpanel-color: {s['on_surface']} !important;
    --arrowpanel-border-color: {s['outline_variant']} !important;
    --sidebar-background-color: {s['surface_container_low']} !important;
    --sidebar-text-color: {s['on_surface']} !important;
    --sidebar-border-color: {s['surface_container_low']} !important;
    --tabpanel-background-color: {s['surface']} !important;
    --chrome-content-separator-color: {s['surface_container_low']} !important;
    accent-color: {s['primary']} !important;
  }}
}}
@-moz-document url-prefix("about:newtab"), url-prefix("about:home"), url-prefix("about:blank") {{
  :root {{
    --newtab-background-color: {s['surface']} !important;
    --newtab-background-color-secondary: {s['surface_container']} !important;
    --newtab-text-primary-color: {s['on_surface']} !important;
    --color-accent-primary: {s['primary']} !important;
  }}
}}
""")


def apply(image):
    c = matugen(image)
    for w in (shell, niri, kitty, yazi, vscode, kde, gtk, firefox):
        try:
            w(c)
        except Exception as e:  # one broken app shouldn't stop the rest
            print(f"theme: {w.__name__}: {e}", file=sys.stderr)


def main():
    if len(sys.argv) < 3 or sys.argv[1] not in ("apply", "preview"):
        sys.exit(__doc__)
    if sys.argv[1] == "preview":
        print(shell_json(matugen(sys.argv[2])))
    else:
        apply(sys.argv[2])


if __name__ == "__main__":
    main()
