#!/usr/bin/env bash
set -Eeuo pipefail

# Interactive mode used by `alcorland monitors`. Keep the migration/fix mode
# below available for one-time setup and repair from the project directory.
if [[ "${1:-}" == "--edit" ]]; then
    MONITOR_FILE="$HOME/.config/hypr/monitors.lua"
    mkdir -p "$(dirname -- "$MONITOR_FILE")"
    if [[ ! -e "$MONITOR_FILE" ]]; then
        cat > "$MONITOR_FILE" <<'MONITORS'
-- AlcorLand personal monitor layout.
-- Add your own hl.monitor({...}) entries here.
-- This file is user-owned and is preserved by theme changes.
MONITORS
        echo "[OK] Created personal monitor configuration: $MONITOR_FILE"
    fi

    editor_value="${VISUAL:-${EDITOR:-nano}}"
    read -r -a editor_parts <<< "$editor_value"
    if ((${#editor_parts[@]} > 0)) && command -v "${editor_parts[0]}" >/dev/null 2>&1; then
        "${editor_parts[@]}" "$MONITOR_FILE"
    elif command -v nano >/dev/null 2>&1; then
        nano "$MONITOR_FILE"
    elif command -v vi >/dev/null 2>&1; then
        vi "$MONITOR_FILE"
    else
        printf 'Monitor config: %s\n' "$MONITOR_FILE"
        echo '[INFO] No terminal editor found; open this file in your preferred editor.'
        exit 0
    fi

    if [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]] && command -v hyprctl >/dev/null 2>&1; then
        if hyprctl reload; then
            echo '[OK] Hyprland reloaded with the saved monitor layout.'
        else
            echo '[WARN] Could not reload Hyprland. Run: hyprctl reload' >&2
            exit 1
        fi
    else
        echo '[INFO] Saved. Re-enter Hyprland to apply the monitor layout.'
    fi
    exit 0
fi

ROOT_DIR="${1:-$PWD}"
ROOT_DIR="$(cd -- "$ROOT_DIR" && pwd)"
TEMPLATE="$ROOT_DIR/config/hypr/hyprland.lua.in"
INSTALLER="$ROOT_DIR/install.sh"
USER_HYPR="$HOME/.config/hypr"
SHARED_ROOT="$HOME/.local/share/alcorland/dotfiles"
SHARED_TEMPLATE="$SHARED_ROOT/config/hypr/hyprland.lua.in"
RENDERER="$SHARED_ROOT/scripts/render-configs.py"

[[ -f "$TEMPLATE" ]] || {
    echo "[ERROR] Cannot find $TEMPLATE" >&2
    echo "Run this script from ~/alcor-land, or pass the project directory." >&2
    exit 1
}
[[ -f "$INSTALLER" ]] || {
    echo "[ERROR] Cannot find $INSTALLER" >&2
    exit 1
}
[[ -f "$RENDERER" ]] || {
    echo "[ERROR] Installed AlcorLand renderer not found: $RENDERER" >&2
    exit 1
}

mkdir -p "$ROOT_DIR/config/hypr" "$USER_HYPR"

# A generic seed is shipped with AlcorLand. The user's actual monitor layout
# lives in ~/.config/hypr/monitors.lua and is never rendered over by themes.
cat > "$ROOT_DIR/config/hypr/monitors.lua" <<'EOF'
-- AlcorLand user-owned monitor configuration.
-- Add your own hl.monitor({...}) rules here.
-- Theme changes intentionally never overwrite this file.
EOF

# Preserve the layout currently used by this machine, but never overwrite an
# existing user-owned monitors.lua.
if [[ ! -e "$USER_HYPR/monitors.lua" ]]; then
    cat > "$USER_HYPR/monitors.lua" <<'EOF'
-- Personal monitor layout. This file is independent from AlcorLand themes.

-- LEFT: HDMI-A-1
hl.monitor({
    output = "HDMI-A-1",
    mode = "1920x1080@60",
    position = "0x0",
    scale = 1,
})

-- CENTER: DP-2
hl.monitor({
    output = "DP-2",
    mode = "1920x1080@60",
    position = "1920x0",
    scale = 1,
})

-- RIGHT: eDP-1
hl.monitor({
    output = "eDP-1",
    mode = "1920x1080@120.03",
    position = "3840x0",
    scale = 1.5,
})
EOF
    echo "[OK] Created personal monitor layout: $USER_HYPR/monitors.lua"
else
    echo "[INFO] Existing $USER_HYPR/monitors.lua preserved unchanged."
fi

# Make the generated main config load the separate user-owned monitor file.
python3 - "$TEMPLATE" <<'PY'
from pathlib import Path
import sys

path = Path(sys.argv[1])
text = path.read_text(encoding="utf-8")
line = 'require("./monitors")'
if line not in text:
    anchor = '''hl.monitor({
    output   = "",
    mode     = "preferred",
    position = "auto",
    scale    = "auto",
})'''
    if anchor not in text:
        raise SystemExit(f"[ERROR] Could not find the default monitor block in {path}; no changes made.")
    text = text.replace(anchor, anchor + "\n\n-- Load persistent, user-owned monitor rules.\n" + line, 1)
    path.write_text(text, encoding="utf-8")
    print(f"[OK] Added {line} to {path}")
else:
    print(f"[INFO] {line} already exists in {path}")
PY

# Ensure future installs seed the user-owned file once, without replacing it.
python3 - "$INSTALLER" <<'PY'
from pathlib import Path
import sys

path = Path(sys.argv[1])
text = path.read_text(encoding="utf-8")
marker = '# Seed persistent user-owned monitor settings only when no file exists yet.'
if marker not in text:
    anchor = 'cp -a "$ROOT_DIR/config" "$ROOT_DIR/themes" "$ROOT_DIR/scripts" "$ROOT_DIR/packages" "$ROOT_DIR/lockscreen" "$DOTFILES_HOME/"\n'
    if anchor not in text:
        raise SystemExit(f"[ERROR] Could not find the config deployment line in {path}; no changes made.")
    addition = '''

# Seed persistent user-owned monitor settings only when no file exists yet.
mkdir -p "$HOME/.config/hypr"
if [[ ! -e "$HOME/.config/hypr/monitors.lua" ]]; then
    cp "$DOTFILES_HOME/config/hypr/monitors.lua" "$HOME/.config/hypr/monitors.lua"
    echo "[OK] Created user-owned monitor configuration."
else
    echo "[INFO] Preserving existing user-owned monitor configuration."
fi
'''
    text = text.replace(anchor, anchor + addition, 1)
    path.write_text(text, encoding="utf-8")
    print(f"[OK] Updated {path} to seed monitors.lua without overwriting it")
else:
    print(f"[INFO] Installer already preserves/seeds monitors.lua: {path}")
PY

# Deploy just the updated Hyprland template to the installed dotfiles tree.
mkdir -p "$(dirname -- "$SHARED_TEMPLATE")"
cp "$TEMPLATE" "$SHARED_TEMPLATE"
cp "$ROOT_DIR/config/hypr/monitors.lua" "$SHARED_ROOT/config/hypr/monitors.lua"

# Back up the active generated config, then render the current theme.
if [[ -f "$USER_HYPR/hyprland.lua" ]]; then
    cp -a "$USER_HYPR/hyprland.lua" "$USER_HYPR/hyprland.lua.before-monitor-split.$(date +%Y%m%d-%H%M%S)"
fi
THEME="pentest"
STATE_FILE="${XDG_STATE_HOME:-$HOME/.local/state}/alcorland/current-theme"
if [[ -r "$STATE_FILE" ]]; then
    candidate="$(tr -d '\r\n' < "$STATE_FILE")"
    case "$candidate" in pentest|daily|hybrid) THEME="$candidate" ;; esac
fi
python3 "$RENDERER" --root "$SHARED_ROOT" --theme "$THEME"

if command -v hyprctl >/dev/null 2>&1 && [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]]; then
    hyprctl reload
    echo "[OK] Hyprland reloaded."
else
    echo "[INFO] Log out and back into Hyprland to load the new monitor module."
fi

echo
echo "[SUCCESS] Monitor settings are now separate from theme-generated config."
echo "[INFO] Personal monitor file: $USER_HYPR/monitors.lua"
echo "[INFO] Theme changes will preserve this file."
