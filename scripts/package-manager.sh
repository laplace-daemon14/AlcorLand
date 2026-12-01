
#!/usr/bin/env bash
set -Eeuo pipefail

PACMAN_BIN="/usr/bin/pacman"
YAY_BIN=""

usage() {
    cat <<'EOF'
Usage:
  package-manager.sh repo <package...>
  package-manager.sh aur <package...>
  package-manager.sh configure-yay
  package-manager.sh repo-list <file>
  package-manager.sh aur-list <file>
EOF
}

if [[ ! -x "$PACMAN_BIN" ]]; then
    echo "[ERROR] System pacman not found: $PACMAN_BIN" >&2
    exit 1
fi

install_repo() {
    (($# > 0)) || {
        echo "[ERROR] No repository packages specified" >&2
        return 2
    }

    sudo "$PACMAN_BIN" -S --needed "$@"
}

ensure_yay() {
    YAY_BIN="$(command -v yay 2>/dev/null || true)"

    [[ -n "$YAY_BIN" ]] && return 0

    if [[ $EUID -eq 0 ]]; then
        echo "[ERROR] Do not build yay as root." >&2
        return 1
    fi

    echo "[INFO] yay is missing. Bootstrapping AUR support..."

    # Build prerequisites must exist before building yay.
    install_repo base-devel git

    local cache_root="${XDG_CACHE_HOME:-$HOME/.cache}/alcorland"
    local build_dir

    mkdir -p "$cache_root"
    build_dir="$(mktemp -d "$cache_root/yay-bootstrap.XXXXXX")"

    echo "[INFO] Cloning yay AUR build files..."
    git clone --depth 1 https://aur.archlinux.org/yay.git "$build_dir/yay"

    echo "[INFO] Building and installing yay..."
    echo "[INFO] Build directory: $build_dir/yay"

    (
        cd "$build_dir/yay"
        PACMAN="$PACMAN_BIN" makepkg -si
    )

    YAY_BIN="$(command -v yay 2>/dev/null || true)"

    [[ -n "$YAY_BIN" ]] || {
        echo "[ERROR] yay installation failed." >&2
        return 1
    }

    echo "[OK] AUR helper installed: $YAY_BIN"
}

configure_yay() {
    ensure_yay

    PACMAN="$PACMAN_BIN" \
        "$YAY_BIN" -Y --save --pacman "$PACMAN_BIN"
}

install_aur() {
    (($# > 0)) || {
        echo "[ERROR] No AUR packages specified" >&2
        return 2
    }

    ensure_yay

    PACMAN="$PACMAN_BIN" \
        "$YAY_BIN" --pacman "$PACMAN_BIN" -S --needed "$@"
}

install_list() {
    local kind="$1"
    local file="$2"
    local -a packages=()

    [[ -r "$file" ]] || {
        echo "[ERROR] Cannot read package list: $file" >&2
        return 2
    }

    mapfile -t packages < <(
        sed -e 's/#.*//' -e '/^[[:space:]]*$/d' "$file"
    )

    if ((${#packages[@]} == 0)); then
        echo "[INFO] No packages listed in $file"
        return 0
    fi

    if [[ "$kind" == repo ]]; then
        install_repo "${packages[@]}"
    else
        install_aur "${packages[@]}"
    fi
}

case "${1:-}" in
    repo)
        shift
        install_repo "$@"
        ;;
    aur)
        shift
        install_aur "$@"
        ;;
    configure-yay)
        configure_yay
        ;;
    repo-list)
        [[ $# -eq 2 ]] || {
            usage >&2
            exit 2
        }
        install_list repo "$2"
        ;;
    aur-list)
        [[ $# -eq 2 ]] || {
            usage >&2
            exit 2
        }
        install_list aur "$2"
        ;;
    -h|--help|help|"")
        usage
        ;;
    *)
        echo "[ERROR] Unknown operation: $1" >&2
        usage >&2
        exit 2
        ;;
esac
