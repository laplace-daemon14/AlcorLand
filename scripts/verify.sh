#!/usr/bin/env bash
set -Eeuo pipefail
ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"

ASSETS=(
    icon/logo_alcor.png
    icon/logo_alcorblue.png
    icon/logo_alcorpurple.png
    wallpaper/wallpaper_red.png
    wallpaper/wallpaper_blue.png
    wallpaper/wallpaper_purple.png
    lockscreen/variants/lockscreen_firefox_1.png
    lockscreen/variants/lockscreen_firefox_2.png
    lockscreen/variants/lockscreen_spotify_1.png
    lockscreen/variants/lockscreen_spotify_2.png
    lockscreen/scripts/hyprlock-music.sh
    lockscreen/scripts/music.webp
)
for rel in "${ASSETS[@]}"; do
    [[ -f "$ROOT_DIR/$rel" ]] || { echo "[FAIL] Missing asset: $ROOT_DIR/$rel" >&2; exit 1; }
done

for script in "$ROOT_DIR/install.sh" "$ROOT_DIR/scripts/"*.sh; do
    bash -n "$script"
done
bash -n "$ROOT_DIR/lockscreen/scripts/hyprlock-music.sh"
python3 -m py_compile "$ROOT_DIR/scripts/render-configs.py"

# Render in an isolated HOME so verification works before installation.
TMP_HOME="$(mktemp -d)"
trap 'rm -rf "$TMP_HOME"' EXIT
mkdir -p "$TMP_HOME/.local/share/alcorland/icon" "$TMP_HOME/.local/share/alcorland/wallpaper"
cp -a "$ROOT_DIR/icon/." "$TMP_HOME/.local/share/alcorland/icon/"
cp -a "$ROOT_DIR/wallpaper/." "$TMP_HOME/.local/share/alcorland/wallpaper/"

for theme in pentest daily hybrid; do
    HOME="$TMP_HOME" python3 "$ROOT_DIR/scripts/render-configs.py" \
        --root "$ROOT_DIR" --theme "$theme" --check
done

echo "[OK] AlcorLand templates, shell scripts, Python renderer, palettes, and assets passed verification."
