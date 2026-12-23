# Installation on CachyOS

Start with a working, coherently maintained CachyOS installation and a user session that can run Hyprland via UWSM. Use a clone outside `~/.config` and `~/.local`. Check out the branch or release that contains the profile.

## Packages

Review the official, AUR, and optional lists before installing. Package installation is independent of dotfile deployment and session setup:

```bash
profile=profiles/cachyos-hyprland/scripts/install-packages.sh
"$profile" --dry-run --sets official,optional,aur
"$profile" --apply --sets official
```

The script's default is a no-write plan; `--apply` is mandatory to install. It never runs `pacman -Sy`, `pacman -Syu`, `pacman -Su`, or an AUR helper as root. Before applying any selected package list it refuses when `pacman -Qu` reports pending upgrades. This only checks the existing sync database: first maintain CachyOS with its supported **coherent full-system update** procedure, then install profile packages. Do not use a partial upgrade to resolve dependencies.

`optional` includes extra repository packages, including Discord, Spotify, Steam, and the Workshop manager dependencies. Review that list and select it separately if wanted:

```bash
"$profile" --dry-run --sets optional
"$profile" --apply --sets optional
```

The AUR list is separate. Install and trust an interactive AUR helper yourself, review the `google-chrome` PKGBUILD and its sources, then request only that list:

```bash
"$profile" --dry-run --sets aur
"$profile" --apply --sets aur
```

The script uses `yay` interactively with edit and diff menus and refuses to run as root. It does not refresh repositories or automatically install an AUR helper. For Steam, configure `multilib` and select the correct graphics/32-bit driver packages for the laptop first.

## Install user files

On a machine with custom configurations, review replacements in the dry run. Prefer applying from a TTY or when the affected graphical applications are not running; they may watch files for changes.

```sh
bash profiles/cachyos-hyprland/scripts/install.sh --dry-run
bash profiles/cachyos-hyprland/scripts/install.sh --apply
```

Changed files are backed up beneath `~/.local/state/flower-linux/backups/`. The installer uses traditional `~/.config` and `~/.local` paths, refuses symlinked destination components, and never removes extra files or changes packages or services. `--home /path/to/existing/directory` previews or installs into a separate user tree. For a custom XDG directory layout, review and adapt the targets manually before applying.

## User-session integration

After user files are installed, inspect the session plan:

```sh
profiles/cachyos-hyprland/scripts/setup-session.sh --dry-run
```

UWSM automatically discovers `flowerarch-session-apps.desktop` at the next Hyprland login. Its Hyprland handler starts installed Discord and Spotify launchers on workspace 1 and parks their windows; it skips missing executables and checks for an already-running process before launching. Hyprland starts Noctalia from the compositor config, preferring the optional user-local patched binary and otherwise using the package-managed `noctalia`. The setup script does not launch or reload any desktop application.

The Workshop service is optional and is not enabled by the dotfile installer. Build/install its renderer first, then explicitly plan and apply its enablement:

```sh
profiles/cachyos-hyprland/scripts/setup-session.sh --dry-run --workshop
profiles/cachyos-hyprland/scripts/setup-session.sh --apply --workshop
```

This creates only the user systemd wants link and reloads unit definitions; it does not start/restart the wallpaper service or any desktop application. The unit runs on a future graphical-session start only when a local wallpaper selection or pending selection exists. Without `--workshop`, the setup script leaves service enablement unchanged. See [session setup and rollback](session-setup.md).

## Per-laptop settings

1. Select the Hyprland UWSM session at login. Verify `localectl status`; use `en_US.UTF-8` for the reference English UI. The official package list includes the reference `en_US` and `es_PE` Hunspell dictionaries. Select English and Spanish in each application's spell-check settings where supported; the UI locale and US/Right Alt Compose keyboard setting do not need to change. Browser dictionaries and preferences remain account- or application-local.
2. Leave the default monitor selector empty for the preferred mode and automatic scale. For a dedicated laptop panel or specific refresh rate, use `hyprctl monitors` and create the ignored, host-local `~/.config/hypr/host.lua`, for example:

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
4. For pixel-level system capsule alignment, follow the pinned [Noctalia build steps](local-builds.md). For animated wallpapers, follow the pinned [renderer and service setup](wallpapers.md).
5. At the next planned login, verify the correct output, cursor, portals, tray, and optional autostart applications. Sign in to apps with your own accounts. Follow the [manual CachyOS, Secure Boot, TPM, and anti-cheat checklist](gaming-and-compatibility.md#manual-laptop-and-game-setup); none of those machine-specific steps are automated.
