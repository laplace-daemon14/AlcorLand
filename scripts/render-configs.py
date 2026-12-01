#!/usr/bin/env python3
"""Render AlcorLand's shared config templates for one selected color profile."""
from __future__ import annotations

import argparse
import os
import re
import sys
import tempfile
from pathlib import Path

REQUIRED_PALETTE_KEYS = {
    "THEME_ID", "THEME_NAME", "BACKGROUND", "FOREGROUND", "MUTED",
    "ACCENT", "ACCENT_BRIGHT", "ACCENT_DARK", "ACCENT_SOFT",
    "LOGO_FILE", "WALLPAPER_FILE", "KITTY_BACKGROUND", "KITTY_FOREGROUND", "KITTY_MUTED",
    "KITTY_COLOR0",
    "KITTY_COLOR1",
    "KITTY_COLOR2",
    "KITTY_COLOR3",
    "KITTY_COLOR4",
    "KITTY_COLOR5",
    "KITTY_COLOR6",
    "KITTY_COLOR7",
    "KITTY_COLOR8",
    "KITTY_COLOR9",
    "KITTY_COLOR10",
    "KITTY_COLOR11",
    "KITTY_COLOR12",
    "KITTY_COLOR13",
    "KITTY_COLOR14",
    "KITTY_COLOR15",
}
COLOR_KEYS = {
    "BACKGROUND", "FOREGROUND", "MUTED", "ACCENT", "ACCENT_BRIGHT",
    "ACCENT_DARK", "ACCENT_SOFT",
    "KITTY_BACKGROUND", "KITTY_FOREGROUND", "KITTY_MUTED",
    "KITTY_COLOR0",
    "KITTY_COLOR1",
    "KITTY_COLOR2",
    "KITTY_COLOR3",
    "KITTY_COLOR4",
    "KITTY_COLOR5",
    "KITTY_COLOR6",
    "KITTY_COLOR7",
    "KITTY_COLOR8",
    "KITTY_COLOR9",
    "KITTY_COLOR10",
    "KITTY_COLOR11",
    "KITTY_COLOR12",
    "KITTY_COLOR13",
    "KITTY_COLOR14",
    "KITTY_COLOR15",
}
TEMPLATES = {
    "config/hypr/hyprland.lua.in": ".config/hypr/hyprland.lua",
    "config/hypr/hyprpaper.conf.in": ".config/hypr/hyprpaper.conf",
    "config/hypr/hyprlock.conf.in": ".config/hypr/hyprlock.conf",
    "config/waybar/config.jsonc.in": ".config/waybar/config.jsonc",
    "config/waybar/style.css.in": ".config/waybar/style.css",
    "config/kitty/kitty.conf.in": ".config/kitty/kitty.conf",
    "config/fastfetch/config.jsonc.in": ".config/fastfetch/config.jsonc",
    "config/vibepanel/config.toml.in": ".config/vibepanel/config.toml",
    "config/wofi/style.css.in": ".config/wofi/style.css",
}


def parse_palette(path: Path) -> dict[str, str]:
    values: dict[str, str] = {}
    for line_no, raw in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        if "=" not in line:
            raise ValueError(f"{path}:{line_no}: expected KEY=VALUE")
        key, value = line.split("=", 1)
        key, value = key.strip(), value.strip()
        if len(value) >= 2 and value[0] == value[-1] and value[0] in "\"'":
            value = value[1:-1]
        if not re.fullmatch(r"[A-Z][A-Z0-9_]*", key):
            raise ValueError(f"{path}:{line_no}: invalid key {key!r}")
        values[key] = value

    missing = REQUIRED_PALETTE_KEYS - values.keys()
    if missing:
        raise ValueError(f"{path}: missing keys: {', '.join(sorted(missing))}")
    for key in COLOR_KEYS:
        if not re.fullmatch(r"#[0-9A-Fa-f]{6}", values[key]):
            raise ValueError(f"{path}: {key} must be #RRGGBB")
    return values


def rgb_triplet(hex_color: str) -> str:
    value = hex_color.lstrip("#")
    return ", ".join(str(int(value[index:index + 2], 16)) for index in (0, 2, 4))


def render_text(template: str, variables: dict[str, str], source: Path) -> str:
    token_re = re.compile(r"@([A-Z][A-Z0-9_]*)@")
    unknown = sorted({match.group(1) for match in token_re.finditer(template)} - variables.keys())
    if unknown:
        raise ValueError(f"{source}: unresolved template variables: {', '.join(unknown)}")
    rendered = token_re.sub(lambda match: variables[match.group(1)], template)
    remaining = {match.group(1) for match in token_re.finditer(rendered)}
    # These two are intentionally preserved for wpctl's WirePlumber syntax.
    remaining -= {"DEFAULT_AUDIO_SINK", "DEFAULT_AUDIO_SOURCE"}
    if remaining:
        raise ValueError(f"{source}: unresolved template variables: {', '.join(sorted(remaining))}")
    return rendered


def atomic_write(path: Path, content: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, temp_name = tempfile.mkstemp(prefix=f".{path.name}.", dir=path.parent, text=True)
    try:
        with os.fdopen(fd, "w", encoding="utf-8", newline="\n") as handle:
            handle.write(content)
            if not content.endswith("\n"):
                handle.write("\n")
        os.replace(temp_name, path)
    except Exception:
        try:
            os.unlink(temp_name)
        except OSError:
            pass
        raise


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=Path(__file__).resolve().parents[1],
                        help="AlcorLand dotfiles root")
    parser.add_argument("--theme", required=True, choices=("pentest", "daily", "hybrid"))
    parser.add_argument("--check", action="store_true", help="Render in memory without writing")
    args = parser.parse_args()

    root = args.root.resolve()
    palette_path = root / "themes" / args.theme / "palette.env"
    if not palette_path.is_file():
        print(f"[ERROR] Missing palette: {palette_path}", file=sys.stderr)
        return 2

    try:
        palette = parse_palette(palette_path)
        asset_root = Path.home() / ".local" / "share" / "alcorland"
        icon_path = asset_root / "icon" / palette["LOGO_FILE"]
        wallpaper_path = asset_root / "wallpaper" / palette["WALLPAPER_FILE"]
        if not icon_path.is_file():
            raise FileNotFoundError(f"Theme logo not found: {icon_path}")
        if not wallpaper_path.is_file():
            raise FileNotFoundError(f"Theme wallpaper not found: {wallpaper_path}")

        variables = dict(palette)
        for key in COLOR_KEYS:
            variables[f"{key}_RGB"] = rgb_triplet(palette[key])
            variables[f"{key}_HEX"] = palette[key].lstrip("#").lower()
        variables["ICON_PATH"] = str(icon_path)
        lock_script = root / "lockscreen/scripts/hyprlock-music.sh"
        lock_music_art = root / "lockscreen/scripts/music.webp"
        if not lock_script.is_file():
            raise FileNotFoundError(f"Missing lockscreen script: {lock_script}")
        if not lock_music_art.is_file():
            raise FileNotFoundError(f"Missing lockscreen music artwork: {lock_music_art}")
        if not list((root / "lockscreen/variants").glob("*.png")):
            raise FileNotFoundError("No lockscreen variant PNG files found")
        variables["LOCK_SCRIPT_PATH"] = str(lock_script)
        variables["LOCK_MUSIC_ART_PATH"] = str(lock_music_art)
        variables["WALLPAPER_PATH"] = str(wallpaper_path)
        variables["FASTFETCH_ACCENT"] = "{#38;2;" + rgb_triplet(palette["ACCENT_BRIGHT"]).replace(", ", ";") + "}"
        # PipeWire/WirePlumber uses these literal placeholders in wpctl commands.
        variables["DEFAULT_AUDIO_SINK"] = "@DEFAULT_AUDIO_SINK@"
        variables["DEFAULT_AUDIO_SOURCE"] = "@DEFAULT_AUDIO_SOURCE@"

        outputs: list[tuple[Path, str]] = []
        for template_name, target_name in TEMPLATES.items():
            template_path = root / template_name
            if not template_path.is_file():
                raise FileNotFoundError(f"Missing template: {template_path}")
            content = render_text(template_path.read_text(encoding="utf-8"), variables, template_path)
            outputs.append((Path.home() / target_name, content))

        if args.check:
            print(f"[OK] {args.theme}: validated {len(outputs)} templates and both assets")
            for target, _ in outputs:
                print(f"  -> {target}")
            return 0

        for target, content in outputs:
            atomic_write(target, content)
            print(f"[OK] Wrote {target}")
        print(f"[OK] Applied {palette['THEME_NAME']} templates")
        return 0
    except (OSError, ValueError) as exc:
        print(f"[ERROR] {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
