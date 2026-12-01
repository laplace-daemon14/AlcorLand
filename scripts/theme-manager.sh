#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd -- "$SCRIPT_DIR/.." && pwd)"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/alcorland"
THEME_STATE="$STATE_DIR/current-theme"

usage() {
    cat <<'EOF'
AlcorLand Theme Manager

Usage:
  alcorland-theme pentest|daily|hybrid
  alcorland-theme current
  alcorland-theme list
EOF
}

case "${1:-}" in
    list)
        printf '%s\n' pentest daily hybrid
        exit 0
        ;;
    current)
        if [[ -f "$THEME_STATE" ]]; then cat "$THEME_STATE"; else echo "not set"; fi
        exit 0
        ;;
    pentest|daily|hybrid)
        THEME="$1"
        ;;
    -h|--help|help|"")
        usage
        exit 0
        ;;
    *)
        echo "[ERROR] Unknown theme: $1" >&2
        usage >&2
        exit 2
        ;;
esac

PALETTE="$ROOT_DIR/themes/$THEME/palette.env"
if [[ ! -r "$PALETTE" ]]; then
    echo "[ERROR] Missing theme palette: $PALETTE" >&2
    exit 1
fi
# These shipped palette files contain only static KEY="VALUE" assignments.
# shellcheck disable=SC1090
source "$PALETTE"

ICON_PATH="$HOME/.local/share/alcorland/icon/$LOGO_FILE"
WALLPAPER_PATH="$HOME/.local/share/alcorland/wallpaper/$WALLPAPER_FILE"
[[ -f "$ICON_PATH" ]] || { echo "[ERROR] Missing logo: $ICON_PATH" >&2; exit 1; }
[[ -f "$WALLPAPER_PATH" ]] || { echo "[ERROR] Missing wallpaper: $WALLPAPER_PATH" >&2; exit 1; }

python3 "$SCRIPT_DIR/render-configs.py" --root "$ROOT_DIR" --theme "$THEME"
mkdir -p "$STATE_DIR"
printf '%s\n' "$THEME" > "$THEME_STATE"

# Update the wallpaper immediately when running inside AlcorLand.
if command -v hyprctl >/dev/null 2>&1 && [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]]; then
    hyprctl hyprpaper wallpaper ",${WALLPAPER_PATH},cover" >/dev/null 2>&1 || true
    hyprctl reload >/dev/null 2>&1 || true
    "$SCRIPT_DIR/start-ui.sh" --restart
else
    echo "[INFO] Configs rendered. Log into Hyprland to activate the running desktop."
fi

echo "[OK] AlcorLand theme is now: $THEME"
echo "[INFO] Open Kitty windows and Fastfetch sessions may need to be restarted to show the new colors/logo."
