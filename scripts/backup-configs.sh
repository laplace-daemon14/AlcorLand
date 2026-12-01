#!/usr/bin/env bash
set -Eeuo pipefail

TIMESTAMP="$(date +%Y%m%d-%H%M%S)"
BACKUP_ROOT="${XDG_STATE_HOME:-$HOME/.local/state}/alcorland/backups/$TIMESTAMP"
FILES=(
    .config/hypr/hyprland.lua
    .config/hypr/hyprlock.conf
    .config/hypr/hyprpaper.conf
    .config/waybar/config.jsonc
    .config/waybar/style.css
    .config/kitty/kitty.conf
    .config/fastfetch/config.jsonc
    .config/vibepanel/config.toml
    .config/wofi/style.css
)

saved=0
for rel in "${FILES[@]}"; do
    src="$HOME/$rel"
    if [[ -e "$src" ]]; then
        mkdir -p "$BACKUP_ROOT/$(dirname "$rel")"
        cp -a "$src" "$BACKUP_ROOT/$rel"
        printf '[BACKUP] %s\n' "$src"
        ((saved+=1))
    fi
done

if (( saved > 0 )); then
    printf '[OK] Saved %d config file(s) to %s\n' "$saved" "$BACKUP_ROOT"
else
    [[ ! -d "$BACKUP_ROOT" ]] || rm -rf -- "$BACKUP_ROOT"
    echo "[INFO] No existing managed config files to back up."
fi
