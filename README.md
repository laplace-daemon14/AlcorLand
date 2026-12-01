# AlcorLand Dotfiles — Arch / Alcor first release

AlcorLand keeps one desktop layout and applies one of three appearance profiles:

- `pentest`: existing red / black identity
- `daily`: slightly dark, clear blue (not navy)
- `hybrid`: dark purple

Only colors, logo assets, and wallpaper change between profiles. Hyprland, Waybar, VibePanel, Kitty, Fastfetch, Wofi and Hyprlock share one configuration; only their theme appearance changes.

## Repository layout

```text
alcor-land/
├── install.sh
├── alcorland-theme                 # installed into ~/.local/bin
├── config/                         # shared templates
├── themes/{pentest,daily,hybrid}/palette.env
├── icon/                           # user-provided PNG logos
├── wallpaper/                      # user-provided PNG wallpapers
├── packages/arch/{repository,aur}.txt
└── scripts/
    ├── backup-configs.sh
    ├── render-configs.py
    ├── start-ui.sh
    ├── theme-manager.sh
    ├── package-manager.sh
    └── verify.sh
```

## Assets expected

Place these files in the repository before installing:

```text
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
```

The installer copies them to `~/.local/share/alcorland/{icon,wallpaper}`.

## Install on Arch / Alcor

Run as the normal user, not root:

```bash
cd ~/alcor-land
./install.sh pentest
```

The installer checks for Arch/Alcor, backs up the currently managed configs,
installs assets and templates, and renders the selected theme. It asks before
installing packages. To skip packages or request the package step explicitly:

```bash
./install.sh pentest --no-packages
./install.sh pentest --packages
```

## Switch themes

```bash
alcorland-theme pentest
alcorland-theme daily
alcorland-theme hybrid
alcorland-theme current
```

If `~/.local/bin` is not on PATH, add this to your shell profile:

```bash
export PATH="$HOME/.local/bin:$PATH"
```

The theme manager renders the shared templates, updates wallpaper through
Hyprpaper when the Hyprland session is active, reloads Hyprland, and restarts
Hyprpaper/Waybar/VibePanel so their new colors take effect. VibePanel uses `outputs = []` to adapt to all connected displays. Its bar stays hidden while its clock widget remains available to the Waybar calendar action.
Existing Kitty windows may need to be reopened; Fastfetch uses the updated logo
on the next run.

## Pacman / AUR routing safeguard

All native repository installs call `/usr/bin/pacman` by absolute path:

```bash
sudo /usr/bin/pacman -S --needed PACKAGE...
```

This deliberately bypasses the Alcor Router at `/usr/local/bin/pacman`.

For AUR packages, the installer configures yay's `pacman` backend to the
absolute `/usr/bin/pacman` path using yay’s config-only `-Y --save` operation (so configuration does not trigger yay’s default system-upgrade operation), and also passes it explicitly on each install call.
It exports `PACMAN=/usr/bin/pacman` so makepkg uses the system pacman for its
missing-dependency checks and syncdeps operations. No `--noconfirm` flag is
used; PKGBUILD review and install prompts remain interactive.

The relevant upstream options are documented in the yay manual (`--pacman`,
`--save`) and Arch's makepkg manual (`PACMAN` environment variable):

- https://github.com/Jguer/yay/blob/next/doc/yay.8
- https://man.archlinux.org/man/makepkg.8.en

## Backups and safety

Existing managed configuration files are backed up to:

```text
~/.local/state/alcorland/backups/<timestamp>/
```

Theme switches rewrite the managed generated config files from templates. Keep
custom edits in the repository templates or back up your changes before
reinstalling/updating the dotfiles.

## First release scope

This release targets Arch Linux / Alcor. Other distributions will be added
later with their own package-manager adapters. The default monitor rule is automatic and does not depend on connector names. Waybar and VibePanel adapt to connected displays.

## Monitor portability

The Hyprland template uses an empty-output fallback with preferred mode, automatic position and automatic scale. It does not assume `DP-2`, `HDMI-A-1` or `eDP-1`. Waybar has no fixed output restriction, and VibePanel uses `outputs = []` so it can appear on all connected displays and handle hot-plugging.

## Verify before installing

Run `./scripts/verify.sh` from the repository root. It checks all six artwork
files, shell syntax, Python syntax, and whether each theme can render every
config template without unresolved color/path tokens.
