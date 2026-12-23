# Flower Linux

A reproducible CachyOS desktop profile for Hyprland and Noctalia. The profile includes the Flower grid, local and global window switching, workspace compaction, a compact taskbar, and optional Steam Workshop wallpaper integration.

| Start here | Details |
| --- | --- |
| [Installation](docs/installation.md) | Package plans, user files, session setup, and laptop-specific settings |
| [Local builds](docs/local-builds.md) | Pinned Noctalia patch and Workshop renderer workflows |
| [Architecture and source inventory](docs/architecture.md) | Active files, services, runtime names, and software provenance |
| [Keybindings](docs/keybindings.md) | Keyboard, pointer, and touchpad controls |
| [Workspaces and Alt+Tab](docs/workspaces-and-alt-tab.md) | Layout, parking, compaction, and switcher behavior |
| [Panel and plugins](docs/panel-and-plugins.md) | Noctalia, Spotify, weather, and the system group patch |
| [Gaming](docs/gaming-and-compatibility.md) and [wallpapers](docs/wallpapers.md) | Optional applications and renderer setup |
| [Troubleshooting](docs/troubleshooting.md) and [maintenance](docs/restore-and-maintenance.md) | Diagnostics, backups, and upgrades |

From a checkout containing this profile:

```sh
bash profiles/cachyos-hyprland/scripts/install.sh --dry-run
```

The installer copies user files only. It does not install packages, enable services, start applications, or reload the desktop. It does not export user accounts, subscriptions, libraries, or live state.

The existing [MIT license](LICENSE) covers this project. The Noctalia build patch includes the [upstream MIT notice](profiles/cachyos-hyprland/scripts/noctalia-LICENSE). No upstream binaries or wallpaper artwork are distributed.
