# Installation on CachyOS

Start with a working CachyOS installation and a user session that can run Hyprland via UWSM. Use a clone outside `~/.config` and `~/.local`. Check out the branch or release that contains the profile.

## Packages

See `profiles/cachyos-hyprland/packages/` for the official, AUR, and optional sources. On a coherently maintained system, you can install the required list from the **existing** pacman sync database:

```bash
profile=profiles/cachyos-hyprland
mapfile -t packages < <(grep -E '^[[:alnum:]@._+-]+$' "$profile/packages/official.txt")
sudo pacman -S --needed "${packages[@]}"
```

The script does not refresh repositories or run a system upgrade. If pacman cannot resolve the list, resolve the package database/system version separately using CachyOS's maintenance instructions; do not do a partial upgrade with `pacman -Sy`. Install `google-chrome` from the AUR after reviewing the PKGBUILD, or pick a browser in a host override. Discord, Spotify, Steam, and the wallpaper renderer are optional. For Steam, configure the appropriate `multilib` packages and GPU drivers separately.

## Install user files

On a machine with custom configurations, review replacements in the dry run. Prefer applying from a TTY or when the affected graphical applications are not running; they may watch files for changes.

```sh
bash profiles/cachyos-hyprland/scripts/install.sh --dry-run
bash profiles/cachyos-hyprland/scripts/install.sh --apply
```

Changed files are backed up beneath `~/.local/state/flower-linux/backups/`. The installer uses traditional `~/.config` and `~/.local` paths, refuses symlinked destination components, and never removes extra files or changes packages or services. `--home /path/to/existing/directory` previews or installs into a separate user tree. For a custom XDG directory layout, review and adapt the targets manually before applying.

## Per-laptop settings

1. Select the Hyprland UWSM session at login. Verify `localectl status`; set the system locale manually if you want the reference `en_US.UTF-8`.
2. Leave the default monitor selector empty for the preferred mode and automatic scale. For a dedicated laptop panel or specific refresh rate, use `hyprctl monitors` and create `~/.config/hypr/host.lua`, for example:

   ```lua
   MONITOR1 = "eDP-1"
   MONITOR_MODE = "preferred"
   MONITOR_POSITION = "auto"
   MONITOR_SCALE = 1.25
   BROWSER = "firefox"
   -- Enable these only on hardware that benefits from the reference values:
   -- hl.config({ misc = { vrr = 3 }, render = { direct_scanout = 2 } })
   -- hl.config({ input = { kb_layout = "us", kb_options = "compose:ralt" } })
   ```

   Add additional `hl.monitor` rules there for other outputs. If a vendor driver needs a session-specific EGL/GBM override, configure it manually in UWSM's `~/.config/uwsm/env-hyprland`. No shared NVIDIA overrides, GPU driver pins, or boot settings are applied.
3. To select a specific UPower device rather than the laptop's default battery, create `~/.config/noctalia/90-host.toml` with `[widget.battery]` and `device = "your device name"`.
4. For pixel-level system capsule alignment, follow the optional [Noctalia build steps](panel-and-plugins.md). For animated wallpapers, follow the [renderer and service setup](wallpapers.md).
5. At the next planned login, verify the correct output, cursor, portals, the tray and any optional autostart applications. Sign in to apps with your own accounts. Secure Boot, TPM, and anti-cheat setup are outside the installer.
