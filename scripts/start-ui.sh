#!/usr/bin/env bash
set -Eeuo pipefail

CONFIG_DIR="$HOME/.config"
LOG_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/alcorland/logs"
mkdir -p "$LOG_DIR"

RESTART=0
if [[ "${1:-}" == "--restart" ]]; then
    RESTART=1
fi

if (( RESTART )); then
    pkill -u "$(id -u)" -x waybar 2>/dev/null || true
    pkill -u "$(id -u)" -x vibepanel 2>/dev/null || true
    pkill -u "$(id -u)" -x hyprpaper 2>/dev/null || true
    sleep 0.4
fi

# hyprpaper reads the generated theme-specific hyprpaper.conf.
if command -v hyprpaper >/dev/null 2>&1; then
    if ! pgrep -u "$(id -u)" -x hyprpaper >/dev/null 2>&1; then
        nohup hyprpaper --config "$CONFIG_DIR/hypr/hyprpaper.conf" >>"$LOG_DIR/hyprpaper.log" 2>&1 </dev/null &
        sleep 0.8
    fi
else
    echo "[WARN] hyprpaper is not installed; skipping wallpaper daemon" >&2
fi

if command -v vibepanel >/dev/null 2>&1; then
    if ! pgrep -u "$(id -u)" -x vibepanel >/dev/null 2>&1; then
        nohup vibepanel >>"$LOG_DIR/vibepanel.log" 2>&1 </dev/null &
    fi

    # Wait for VibePanel's IPC socket, then hide its own bar. The hidden
    # DP-2 clock remains the anchor for the calendar popover.
    for _ in $(seq 1 30); do
        if vibepanel bar hide >>"$LOG_DIR/vibepanel-ipc.log" 2>&1; then
            break
        fi
        sleep 0.35
    done
else
    echo "[WARN] vibepanel is not installed; skipping Control Center service" >&2
fi

if command -v waybar >/dev/null 2>&1; then
    if ! pgrep -u "$(id -u)" -x waybar >/dev/null 2>&1; then
        nohup waybar -c "$CONFIG_DIR/waybar/config.jsonc" \
            -s "$CONFIG_DIR/waybar/style.css" >>"$LOG_DIR/waybar.log" 2>&1 </dev/null &
    fi
else
    echo "[WARN] waybar is not installed; skipping panel" >&2
fi
