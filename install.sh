#!/usr/bin/env bash
set -Eeuo pipefail

# AlcorLand single-file installer
# Installs required repository/AUR packages, deploys the selected theme,
# preserves personal monitor settings, and installs the AlcorLand CLI.

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PACMAN_BIN="/usr/bin/pacman"
DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
SHARE_ROOT="$DATA_HOME/alcorland"
DOTFILES_HOME="$SHARE_ROOT/dotfiles"
PACKAGE_DATA_HOME="$SHARE_ROOT/packages/arch"
BIN_HOME="$HOME/.local/bin"
# Bundled defaults must never live behind the legacy arch -> ~/.local/share
# symlink. Prefer the new immutable defaults directory; retain compatibility
# with a normal source checkout and the previous .iso-backup migration.
DEFAULT_PACKAGE_DIR="$ROOT_DIR/defaults/packages/arch"
if [[ ! -d "$DEFAULT_PACKAGE_DIR" ]]; then
    if [[ -d "$ROOT_DIR/packages/arch" && ! -L "$ROOT_DIR/packages/arch" ]]; then
        DEFAULT_PACKAGE_DIR="$ROOT_DIR/packages/arch"
    elif [[ -d "$ROOT_DIR/packages/arch.iso-backup" ]]; then
        DEFAULT_PACKAGE_DIR="$ROOT_DIR/packages/arch.iso-backup"
    fi
fi
SOURCE_REPO_LIST="$DEFAULT_PACKAGE_DIR/repository.txt"
SOURCE_AUR_LIST="$DEFAULT_PACKAGE_DIR/aur.txt"
REPO_LIST="$PACKAGE_DATA_HOME/repository.txt"
AUR_LIST="$PACKAGE_DATA_HOME/aur.txt"
THEME="pentest"

usage() {
    cat <<'USAGE'
AlcorLand installer (Arch / Alcor)

Usage:
  ./install.sh [pentest|daily|hybrid]

Required repository and AUR packages are always installed.
AUR support (yay) is bootstrapped automatically when missing.
USAGE
}

fail() {
    echo "[ERROR] $*" >&2
    exit 1
}

while (($#)); do
    case "$1" in
        pentest|daily|hybrid) THEME="$1" ;;
        --packages) ;; # Compatibility with older installer invocations.
        --no-packages)
            fail "Package installation is mandatory for AlcorLand; --no-packages is not supported."
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *) fail "Unknown argument: $1" ;;
    esac
    shift
done

[[ $EUID -ne 0 ]] || fail "Do not run this installer as root. Run it as your normal user."
[[ -x "$PACMAN_BIN" ]] || fail "Expected system pacman at $PACMAN_BIN"
command -v sudo >/dev/null 2>&1 || fail "sudo is required."
[[ -r /etc/os-release ]] || fail "Cannot identify this Linux distribution."
# shellcheck disable=SC1091
source /etc/os-release
OS_ID="${ID:-}"
OS_ID="${OS_ID,,}"
OS_LIKE="${ID_LIKE:-}"
OS_LIKE="${OS_LIKE,,}"
if [[ "$OS_ID" != "arch" && "$OS_ID" != "alcor" && " $OS_LIKE " != *" arch "* ]]; then
    fail "This installer targets Arch Linux / Alcor only (detected ID=${ID:-unknown}, ID_LIKE=${ID_LIKE:-unknown})."
fi

# Immutable packaged defaults and user-editable manifests are separate.
# Existing installations may still have packages/arch -> ~/.local/share/...;
# that legacy symlink is not used as the source of packaged defaults.
mkdir -p "$PACKAGE_DATA_HOME"

initialize_user_manifest() {
    local source_file="$1"
    local target_file="$2"
    local label="$3"

    if [[ ! -e "$target_file" ]]; then
        [[ -r "$source_file" ]] || \
            fail "Bundled $label manifest is unavailable: $source_file"
        install -m 0644 "$source_file" "$target_file"
        echo "[INFO] Created user $label manifest: $target_file"
    fi

    [[ -f "$target_file" && -r "$target_file" ]] || \
        fail "User $label manifest is missing or unreadable: $target_file"
    [[ -w "$target_file" ]] || \
        fail "User $label manifest is not writable by $(id -un): $target_file"
}

initialize_user_manifest "$SOURCE_REPO_LIST" "$REPO_LIST" "repository"
initialize_user_manifest "$SOURCE_AUR_LIST" "$AUR_LIST" "AUR"

# vibepanel-bin is an AUR package, never a repository package.
# Repair the user's writable manifests without modifying /usr/share.
if grep -Eq '^[[:space:]]*vibepanel-bin[[:space:]]*$' "$REPO_LIST"; then
    tmp_repo="$(mktemp "${REPO_LIST}.XXXXXX")"
    awk '!/^[[:space:]]*vibepanel-bin[[:space:]]*$/' "$REPO_LIST" > "$tmp_repo"
    chmod 0644 "$tmp_repo"
    mv -- "$tmp_repo" "$REPO_LIST"
    echo "[INFO] Moved vibepanel-bin from user repository.txt to user aur.txt."
fi
if ! grep -Eq '^[[:space:]]*vibepanel-bin[[:space:]]*$' "$AUR_LIST"; then
    printf '\n# Required AlcorLand control center\nvibepanel-bin\n' >> "$AUR_LIST"
fi

# Validate assets/templates before changing the machine.
for file in \
    icon/logo_alcor.png icon/logo_alcorblue.png icon/logo_alcorpurple.png \
    wallpaper/wallpaper_red.png wallpaper/wallpaper_blue.png wallpaper/wallpaper_purple.png \
    lockscreen/variants/lockscreen_firefox_1.png \
    lockscreen/variants/lockscreen_firefox_2.png \
    lockscreen/variants/lockscreen_spotify_1.png \
    lockscreen/variants/lockscreen_spotify_2.png \
    lockscreen/scripts/hyprlock-music.sh lockscreen/scripts/music.webp; do
    [[ -f "$ROOT_DIR/$file" ]] || fail "Missing asset: $ROOT_DIR/$file"
done

[[ -d "$ROOT_DIR/config" ]] || fail "Missing config/ directory."
[[ -d "$ROOT_DIR/themes/$THEME" ]] || fail "Missing theme directory: themes/$THEME"
[[ -d "$ROOT_DIR/scripts" ]] || fail "Missing scripts/ directory."
[[ -f "$ROOT_DIR/scripts/backup-configs.sh" ]] || fail "Missing scripts/backup-configs.sh"
[[ -f "$ROOT_DIR/scripts/render-configs.py" ]] || fail "Missing scripts/render-configs.py"
[[ -f "$ROOT_DIR/config/hypr/hyprland.lua.in" ]] || fail "Missing config/hypr/hyprland.lua.in"
[[ -f "$ROOT_DIR/fix-alcorland-monitor-persistence.sh" ]] || fail "Missing fix-alcorland-monitor-persistence.sh"

# Preserve the personal monitor file across every theme render and reinstall.
# The bundled template under /usr/share is read-only; its writable deployed
# copy is updated after the dotfiles have been copied into the user's data dir.
MONITOR_FILE="$HOME/.config/hypr/monitors.lua"
mkdir -p "$HOME/.config/hypr"
if [[ ! -e "$MONITOR_FILE" ]]; then
    cat > "$MONITOR_FILE" <<'MONITORS'
-- AlcorLand personal monitor layout.
-- This file is user-owned and is never regenerated by theme changes.
-- Add your own hl.monitor({...}) entries here when needed.
MONITORS
    echo "[OK] Created personal monitor file: $MONITOR_FILE"
else
    echo "[OK] Preserving personal monitor file: $MONITOR_FILE"
fi

# Read package lists (comments and blank lines are ignored).
mapfile -t REPO_PACKAGES < <(sed -e 's/#.*//' -e '/^[[:space:]]*$/d' "$REPO_LIST" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')
mapfile -t AUR_PACKAGES < <(sed -e 's/#.*//' -e '/^[[:space:]]*$/d' "$AUR_LIST" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')

# Required tools for yay bootstrap and configuration rendering.
for required_pkg in base-devel git python; do
    if ! printf '%s\n' "${REPO_PACKAGES[@]}" | grep -Fxq "$required_pkg"; then
        REPO_PACKAGES+=("$required_pkg")
    fi
done
((${#REPO_PACKAGES[@]} > 0)) || fail "Repository package list is empty."
((${#AUR_PACKAGES[@]} > 0)) || fail "AUR package list is empty; vibepanel-bin should be present."

# Keep Alcor Router out of package operations and authorize sudo once.
echo "[INFO] Authenticating sudo..."
sudo -v

install_repo_packages() {
    echo "[INFO] Installing required repository packages..."
    sudo "$PACMAN_BIN" -S --needed "$@"
}

ensure_yay() {
    YAY_BIN="$(command -v yay 2>/dev/null || true)"
    if [[ -n "$YAY_BIN" ]]; then
        echo "[OK] yay is already installed: $YAY_BIN"
        return 0
    fi

    echo "[INFO] yay is missing; installing it from the AUR..."
    install_repo_packages base-devel git

    local cache_root build_dir srcinfo package_list package
    local -a build_deps=() built_packages=() package_paths=()
    cache_root="${XDG_CACHE_HOME:-$HOME/.cache}/alcorland"
    mkdir -p "$cache_root"
    build_dir="$(mktemp -d "$cache_root/yay-bootstrap.XXXXXX")"

    echo "[INFO] Cloning yay build files..."
    git clone https://aur.archlinux.org/yay.git "$build_dir/yay"

    # Read dependencies from the downloaded PKGBUILD metadata, then install
    # them through this script's normal sudo/pacman path. This avoids makepkg
    # starting its own privileged sync-dependency transaction.
    srcinfo="$(
        cd "$build_dir/yay"
        PACMAN="$PACMAN_BIN" makepkg --printsrcinfo
    )" || fail "Could not read yay build metadata."
    mapfile -t build_deps < <(
        printf '%s\n' "$srcinfo" |
            awk '
                /^[[:space:]]*(depends|makedepends|checkdepends)(_[[:alnum:]_]+)? = / {
                    dep = $0
                    sub(/^[[:space:]]*[^=]+ = /, "", dep)
                    sub(/[<>=].*$/, "", dep)
                    if (dep != "") print dep
                }
            ' |
            sort -u
    )
    ((${#build_deps[@]} > 0)) || fail "No repository dependencies were found in yay build metadata."
    echo "[INFO] Installing yay build dependencies..."
    install_repo_packages "${build_deps[@]}"

    echo "[INFO] Building yay as the normal user (not root)..."
    (
        cd "$build_dir/yay"
        PACMAN="$PACMAN_BIN" makepkg
    )

    # Build only with makepkg. Install the resulting package through the
    # installer's own sudo call instead of makepkg's internal -i sudo path.
    package_list="$(
        cd "$build_dir/yay"
        PACMAN="$PACMAN_BIN" makepkg --packagelist
    )" || fail "Could not determine the package files produced by the yay build."
    [[ -n "$package_list" ]] || fail "The yay build did not produce a package list."
    mapfile -t built_packages <<< "$package_list"

    for package in "${built_packages[@]}"; do
        [[ -n "$package" ]] || continue
        if [[ "$package" != /* ]]; then
            package="$build_dir/yay/$package"
        fi
        [[ -f "$package" ]] || fail "Expected yay package was not created: $package"
        package_paths+=("$package")
    done
    ((${#package_paths[@]} > 0)) || fail "The yay build produced no installable package files."

    echo "[INFO] Installing the built yay package..."
    sudo "$PACMAN_BIN" -U --needed --noconfirm "${package_paths[@]}"

    YAY_BIN="$(command -v yay 2>/dev/null || true)"
    [[ -n "$YAY_BIN" ]] || fail "yay build finished but the yay command is still unavailable."
    echo "[OK] yay installed: $YAY_BIN"
}

install_aur_packages() {
    local yay_bin="$1"
    shift
    echo "[INFO] Installing required AUR packages with yay..."
    PACMAN="$PACMAN_BIN" "$yay_bin" --pacman "$PACMAN_BIN" -S --needed "$@"
}

# Install all dependencies before touching existing desktop configurations.
install_repo_packages "${REPO_PACKAGES[@]}"
ensure_yay
[[ -x "$YAY_BIN" ]] || fail "Could not locate the installed yay executable."
install_aur_packages "$YAY_BIN" "${AUR_PACKAGES[@]}"

# Save current desktop configs before deploying generated versions.
# The packaged helper may not carry its executable bit; invoke it via Bash.
echo "[INFO] Backing up current desktop configuration..."
if ! bash "$ROOT_DIR/scripts/backup-configs.sh"; then
    fail "Desktop configuration backup failed: $ROOT_DIR/scripts/backup-configs.sh"
fi

mkdir -p "$SHARE_ROOT/icon" "$SHARE_ROOT/wallpaper" "$DOTFILES_HOME" "$BIN_HOME"
cp -a "$ROOT_DIR/icon/." "$SHARE_ROOT/icon/"
cp -a "$ROOT_DIR/wallpaper/." "$SHARE_ROOT/wallpaper/"

# Replace only AlcorLand-managed files; personal monitor file is outside this tree.
rm -rf "$DOTFILES_HOME/config" "$DOTFILES_HOME/themes" "$DOTFILES_HOME/scripts" "$DOTFILES_HOME/packages" "$DOTFILES_HOME/lockscreen"
cp -a "$ROOT_DIR/config" "$ROOT_DIR/themes" "$ROOT_DIR/scripts" "$ROOT_DIR/lockscreen" "$DOTFILES_HOME/"

# Copy package data without carrying the legacy packages/arch symlink into the
# writable dotfiles tree. That symlink points back to REPO_LIST/AUR_LIST and
# would make the following install operations copy each file onto itself.
mkdir -p "$DOTFILES_HOME/packages"
if [[ -d "$ROOT_DIR/packages" ]]; then
    find "$ROOT_DIR/packages" -mindepth 1 -maxdepth 1 \
        ! -path "$ROOT_DIR/packages/arch" \
        -exec cp -a -- {} "$DOTFILES_HOME/packages/" \;
    if [[ -d "$ROOT_DIR/packages/arch" && ! -L "$ROOT_DIR/packages/arch" ]]; then
        mkdir -p "$DOTFILES_HOME/packages/arch"
        find "$ROOT_DIR/packages/arch" -mindepth 1 -maxdepth 1 \
            ! -name repository.txt ! -name aur.txt \
            -exec cp -a -- {} "$DOTFILES_HOME/packages/arch/" \;
    fi
fi

# Publish independent, user-editable manifest copies into the deployed tree.
mkdir -p "$DOTFILES_HOME/packages/arch"
install -m 0644 "$REPO_LIST" "$DOTFILES_HOME/packages/arch/repository.txt"
install -m 0644 "$AUR_LIST" "$DOTFILES_HOME/packages/arch/aur.txt"
cp -a "$ROOT_DIR/fix-alcorland-monitor-persistence.sh" "$DOTFILES_HOME/scripts/fix-alcorland-monitor-persistence.sh"

# Add the persistent monitor include to the writable deployed template, never
# to the immutable template under /usr/share/alcorland.
HYPR_TEMPLATE="$DOTFILES_HOME/config/hypr/hyprland.lua.in"
if ! grep -Fq 'require("./monitors")' "$HYPR_TEMPLATE"; then
    printf '\n-- Load the persistent user monitor layout (not theme-generated).\nrequire("./monitors")\n' >> "$HYPR_TEMPLATE"
    echo "[OK] Added persistent monitor include to the user template."
fi

chmod +x "$DOTFILES_HOME/scripts/"*.sh "$DOTFILES_HOME/scripts/render-configs.py"
chmod +x "$DOTFILES_HOME/lockscreen/scripts/hyprlock-music.sh"

# Legacy theme command remains available for existing scripts/users.
cat > "$BIN_HOME/alcorland-theme" <<'THEME_WRAPPER'
#!/usr/bin/env bash
exec "$HOME/.local/share/alcorland/dotfiles/scripts/theme-manager.sh" "$@"
THEME_WRAPPER
chmod +x "$BIN_HOME/alcorland-theme"

# Install the unified AlcorLand command-line interface.
cat > "$BIN_HOME/alcorland" <<'ALCORLAND_CLI'
#!/usr/bin/env bash
set -u

ALCORLAND_HOME="$HOME/.local/share/alcorland/dotfiles"
BIN_HOME="$HOME/.local/bin"
PACMAN_BIN="/usr/bin/pacman"
STATE_FILE="${XDG_STATE_HOME:-$HOME/.local/state}/alcorland/current-theme"
THEME_CMD="$BIN_HOME/alcorland-theme"

help() {
    cat <<'HELP'
AlcorLand — desktop profile manager

Usage:
  alcorland <command>

Commands:
  theme <pentest|daily|hybrid>   Change desktop theme
  theme current                 Show active theme
  theme list                    List available themes
  monitors                      Edit persistent monitor layout
  status                        Quick system health summary
  doctor                        Detailed system diagnostics
  ui restart                    Restart AlcorLand UI components
  -h, --help                    Show this help

Persistent monitor layout:
  File: ~/.config/hypr/monitors.lua
  Add your hl.monitor({...}) entries there, not to generated hyprland.lua.
  Run 'alcorland monitors' to edit it; Hyprland reloads when the session is active.
  Changes made with 'hyprctl keyword monitor' are temporary until saved here.
  Theme changes and AlcorLand reinstalls preserve this file.

  Example entry:
    hl.monitor({ output = "DP-1", mode = "1920x1080@60",
                 position = "0x0", scale = 1 })

Compatibility / shortcuts:
  alcorland-theme <theme>       Legacy direct theme command
  alcorland-help                Show this help
  alcorland-restart             Restart Waybar, VibePanel and wallpaper UI

Examples:
  alcorland theme pentest
  alcorland theme daily
  alcorland monitors
  alcorland status
  alcorland doctor
HELP
}

read_theme() {
    if [[ -r "$STATE_FILE" ]]; then
        tr -d '\n' < "$STATE_FILE"
    else
        printf 'unknown'
    fi
}

load_list() {
    local file="$1"
    if [[ -r "$file" ]]; then
        sed -e 's/#.*//' -e '/^[[:space:]]*$/d' "$file" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//'
    fi
}

run_diagnostics() {
    local detailed="$1"
    local repo_file="$ALCORLAND_HOME/packages/arch/repository.txt"
    local aur_file="$ALCORLAND_HOME/packages/arch/aur.txt"
    local theme theme_dir session_active=0
    local repo_total=0 repo_ok=0 aur_total=0 aur_ok=0
    local missing_repo=() missing_aur=() missing_configs=()
    local failures=0 warnings=0
    local -a repo_packages=() aur_packages=()

    theme="$(read_theme)"
    theme_dir="$ALCORLAND_HOME/themes/$theme"

    if [[ -r "$repo_file" ]]; then
        mapfile -t repo_packages < <(load_list "$repo_file")
    else
        ((failures+=1))
        [[ "$detailed" == "1" ]] && printf '[FAIL] Repository package manifest missing: %s\n' "$repo_file"
    fi
    if [[ -r "$aur_file" ]]; then
        mapfile -t aur_packages < <(load_list "$aur_file")
    else
        ((failures+=1))
        [[ "$detailed" == "1" ]] && printf '[FAIL] AUR package manifest missing: %s\n' "$aur_file"
    fi

    for pkg in "${repo_packages[@]}"; do
        [[ -n "$pkg" ]] || continue
        ((repo_total+=1))
        if "$PACMAN_BIN" -Q "$pkg" >/dev/null 2>&1; then
            ((repo_ok+=1))
        else
            missing_repo+=("$pkg")
        fi
    done
    for pkg in "${aur_packages[@]}"; do
        [[ -n "$pkg" ]] || continue
        ((aur_total+=1))
        if "$PACMAN_BIN" -Q "$pkg" >/dev/null 2>&1; then
            ((aur_ok+=1))
        else
            missing_aur+=("$pkg")
        fi
    done

    if [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]] || pgrep -u "$(id -u)" -x Hyprland >/dev/null 2>&1; then
        session_active=1
    fi

    if [[ "$detailed" == "1" ]]; then
        printf 'AlcorLand Doctor\n===============\n'
        printf 'System: %s\n' "$(. /etc/os-release 2>/dev/null; printf '%s' "${PRETTY_NAME:-unknown}")"
        printf 'Active theme: %s\n' "$theme"
        printf 'Project data: %s\n\n' "$ALCORLAND_HOME"
    else
        printf 'AlcorLand Status\n----------------\n'
        printf 'Theme: %s\n' "$theme"
    fi

    if [[ "$theme" =~ ^(pentest|daily|hybrid)$ ]] && [[ -d "$theme_dir" ]]; then
        [[ "$detailed" == "1" ]] && printf '[OK] Theme profile exists: %s\n' "$theme"
    else
        ((failures+=1))
        printf '[FAIL] Theme profile is missing or invalid: %s\n' "$theme"
    fi

    if [[ -x "$(command -v yay 2>/dev/null || true)" ]]; then
        [[ "$detailed" == "1" ]] && printf '[OK] yay: %s\n' "$(command -v yay)"
    elif ((${#aur_packages[@]} > 0)); then
        ((failures+=1))
        printf '[FAIL] yay is not installed, but AUR packages are required.\n'
    fi

    if ((${#missing_repo[@]} > 0)); then
        ((failures+=${#missing_repo[@]}))
        printf '[FAIL] Repository packages: %s/%s installed; missing: %s\n' "$repo_ok" "$repo_total" "${missing_repo[*]}"
    else
        printf '[OK] Repository packages: %s/%s installed\n' "$repo_ok" "$repo_total"
    fi
    if ((${#missing_aur[@]} > 0)); then
        ((failures+=${#missing_aur[@]}))
        printf '[FAIL] AUR packages: %s/%s installed; missing: %s\n' "$aur_ok" "$aur_total" "${missing_aur[*]}"
    else
        printf '[OK] AUR packages: %s/%s installed\n' "$aur_ok" "$aur_total"
    fi

    local monitor_file="$HOME/.config/hypr/monitors.lua"
    local hypr_config="$HOME/.config/hypr/hyprland.lua"
    if [[ -f "$monitor_file" ]] && [[ -f "$hypr_config" ]] && grep -Fq 'require("./monitors")' "$hypr_config"; then
        [[ "$detailed" == "1" ]] && printf '[OK] Persistent monitor config: %s\n' "$monitor_file"
    else
        ((warnings+=1))
        printf '[WARN] Persistent monitor configuration is not fully wired (monitors.lua / require).\n'
    fi

    local config
    for config in \
        "$HOME/.config/hypr/hyprland.lua" \
        "$HOME/.config/hypr/hyprlock.conf" \
        "$HOME/.config/hypr/hyprpaper.conf" \
        "$HOME/.config/waybar/config.jsonc" \
        "$HOME/.config/waybar/style.css" \
        "$HOME/.config/kitty/kitty.conf" \
        "$HOME/.config/wofi/style.css"; do
        [[ -f "$config" ]] || missing_configs+=("$config")
    done
    if ((${#missing_configs[@]} > 0)); then
        ((failures+=${#missing_configs[@]}))
        printf '[FAIL] Missing config files: %s\n' "${missing_configs[*]}"
    else
        [[ "$detailed" == "1" ]] && printf '[OK] Core desktop config files are present.\n'
    fi

    if [[ "$session_active" -eq 1 ]]; then
        [[ "$detailed" == "1" ]] && printf '[OK] Hyprland session is active.\n'
        if pgrep -u "$(id -u)" -x waybar >/dev/null 2>&1; then
            [[ "$detailed" == "1" ]] && printf '[OK] Waybar process is running.\n'
        else
            ((warnings+=1))
            printf '[WARN] Hyprland is active, but Waybar is not running.\n'
        fi
        if pgrep -u "$(id -u)" -f '[v]ibepanel' >/dev/null 2>&1; then
            [[ "$detailed" == "1" ]] && printf '[OK] VibePanel process is running.\n'
        else
            ((warnings+=1))
            printf '[WARN] Hyprland is active, but VibePanel is not running.\n'
        fi
        if command -v hyprctl >/dev/null 2>&1 && hyprctl monitors >/dev/null 2>&1; then
            local monitor_count
            monitor_count="$(hyprctl monitors 2>/dev/null | grep -c '^Monitor ' || true)"
            [[ "$detailed" == "1" ]] && printf '[OK] Hyprland reports %s connected monitor(s).\n' "$monitor_count"
        else
            ((warnings+=1))
            printf '[WARN] Could not query active Hyprland monitors.\n'
        fi
    else
        [[ "$detailed" == "1" ]] && printf '[INFO] No active Hyprland session; UI process checks skipped.\n'
    fi

    if command -v wofi >/dev/null 2>&1; then
        [[ "$detailed" == "1" ]] && printf '[OK] Wofi launcher is installed.\n'
    else
        ((failures+=1))
        printf '[FAIL] Wofi executable is missing.\n'
    fi

    printf '\nResult: %s error(s), %s warning(s).\n' "$failures" "$warnings"
    if ((failures > 0)); then
        printf 'AlcorLand needs attention.\n'
        return 1
    fi
    if ((warnings > 0)); then
        printf 'AlcorLand is installed; review the warnings above.\n'
    else
        printf 'AlcorLand checks passed.\n'
    fi
    return 0
}

case "${1:-help}" in
    -h|--help|help)
        help
        ;;
    theme)
        shift
        case "${1:-}" in
            pentest|daily|hybrid)
                [[ -x "$THEME_CMD" ]] || { echo '[ERROR] alcorland-theme command is missing.' >&2; exit 1; }
                exec "$THEME_CMD" "$1"
                ;;
            current)
                printf 'Current theme: %s\n' "$(read_theme)"
                ;;
            list)
                printf '%s\n' pentest daily hybrid
                ;;
            *)
                echo 'Usage: alcorland theme <pentest|daily|hybrid|current|list>' >&2
                exit 2
                ;;
        esac
        ;;
    pentest|daily|hybrid)
        exec "$THEME_CMD" "$1"
        ;;
    monitors)
        monitor_helper="$ALCORLAND_HOME/scripts/fix-alcorland-monitor-persistence.sh"
        [[ -x "$monitor_helper" ]] || {
            echo "[ERROR] Monitor helper is missing: $monitor_helper" >&2
            exit 1
        }
        exec "$monitor_helper" --edit
        ;;
    status)
        run_diagnostics 0
        ;;
    doctor)
        run_diagnostics 1
        ;;
    ui)
        shift
        case "${1:-}" in
            restart)
                [[ -x "$ALCORLAND_HOME/scripts/start-ui.sh" ]] || { echo '[ERROR] start-ui.sh is missing.' >&2; exit 1; }
                exec "$ALCORLAND_HOME/scripts/start-ui.sh" --restart
                ;;
            *)
                echo 'Usage: alcorland ui restart' >&2
                exit 2
                ;;
        esac
        ;;
    *)
        echo "[ERROR] Unknown command: $1" >&2
        help >&2
        exit 2
        ;;
esac
ALCORLAND_CLI
chmod +x "$BIN_HOME/alcorland"

cat > "$BIN_HOME/alcorland-help" <<'HELP_WRAPPER'
#!/usr/bin/env bash
exec "$HOME/.local/bin/alcorland" --help "$@"
HELP_WRAPPER
chmod +x "$BIN_HOME/alcorland-help"

# Add PATH and the requested help function to zsh without duplicating entries.
ZSHRC="$HOME/.zshrc"
touch "$ZSHRC"
if ! grep -Fq 'export PATH="$HOME/.local/bin:$PATH"' "$ZSHRC"; then
    {
        printf '\n# AlcorLand CLI path\n'
        printf '%s\n' 'export PATH="$HOME/.local/bin:$PATH"'
    } >> "$ZSHRC"
fi
if ! grep -Eq '^[[:space:]]*alcorland-help[[:space:]]*\(\)' "$ZSHRC"; then
    cat >> "$ZSHRC" <<'ZSH_HELP'

# AlcorLand help shortcut
alcorland-help() {
    command alcorland --help "$@"
}
ZSH_HELP
fi

# Convenient Zsh shortcut for restarting AlcorLand's desktop components.
if ! grep -Eq '^[[:space:]]*alcorland-restart[[:space:]]*\(\)' "$ZSHRC"; then
    cat >> "$ZSHRC" <<'ZSH_RESTART'

# Restart AlcorLand UI: Waybar, VibePanel and wallpaper daemon
alcorland-restart() {
    command alcorland ui restart "$@"
}
ZSH_RESTART
fi

# Render the selected theme into ~/.config.
python3 "$DOTFILES_HOME/scripts/render-configs.py" --root "$DOTFILES_HOME" --theme "$THEME"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/alcorland"
mkdir -p "$STATE_DIR"
printf '%s\n' "$THEME" > "$STATE_DIR/current-theme"

echo
echo "[OK] AlcorLand configs and assets installed. Theme: $THEME"
echo "[INFO] Backups: ${XDG_STATE_HOME:-$HOME/.local/state}/alcorland/backups/"
echo "[INFO] CLI: $BIN_HOME/alcorland"
echo "[INFO] Help: alcorland -h  (or alcorland-help)"
echo "[INFO] UI restart: alcorland ui restart  (or alcorland-restart)"
echo "[INFO] Theme command: alcorland-theme {pentest|daily|hybrid}"

if [[ ":$PATH:" != *":$BIN_HOME:"* ]]; then
    echo "[NOTE] ~/.local/bin was added to ~/.zshrc. Run 'source ~/.zshrc' or open a new terminal."
fi

if [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]]; then
    "$DOTFILES_HOME/scripts/start-ui.sh" --restart
    WALLPAPER_FILE="$(sed -n 's/^WALLPAPER_FILE=//p' "$DOTFILES_HOME/themes/$THEME/palette.env" | head -n 1 | tr -d '\"')"
    if [[ -n "$WALLPAPER_FILE" && -f "$SHARE_ROOT/wallpaper/$WALLPAPER_FILE" ]]; then
        hyprctl hyprpaper wallpaper ",${SHARE_ROOT}/wallpaper/${WALLPAPER_FILE},cover" >/dev/null 2>&1 || true
    fi
    hyprctl reload >/dev/null 2>&1 || true
else
    echo "[INFO] Log out and back into Hyprland to start AlcorLand UI components."
fi

echo "[SUCCESS] AlcorLand installation completed."
