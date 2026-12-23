# Architecture and active source inventory

The reference machine ran CachyOS with Hyprland's Lua configuration, UWSM, PipeWire, and Noctalia. The inventory was taken from the active files and running session on 2026-12-23. Package versions are recorded in the [manifest](../profiles/cachyos-hyprland/manifest.toml); they are observations rather than a rolling-system lockfile.

In this table, all `~` paths are relative to the desktop user's home. The shipped files keep the same relative paths inside `profiles/cachyos-hyprland/dotfiles/`.

| Feature | Active source and runtime integration |
| --- | --- |
| Compositor, layout, rules, and shortcuts | `~/.config/hypr/hyprland.lua` loads `config/flowerarch.lua`, `windowrules.lua`, `workspaces.lua`, and `binds.lua`. `flower_grid` tiles ordinary workspaces. |
| Parking, workspace cleanup and switchers | `~/.config/hypr/config/flowerarch_windows.lua` keeps stable window IDs and park-origin tags. `flowerarch_games.lua` owns game slots and renumbers them alongside desktop workspaces. |
| Panel, theme, weather, system group, tray | `~/.config/noctalia/config.toml` and `palettes/FLowerArch.json`. Hyprland startup uses `~/.local/bin/noctalia-system-bar` if present, otherwise packaged `noctalia`. The system alignment source is a commit-pinned upstream patch; no binary is shipped. |
| Open apps and workspace indicators | `~/.local/share/noctalia/plugins/windows/`, plugin ID `flowerarch/windows`. Uses compositor-side snapshots through `hyprctl repl`; task and workspace actions target stable IDs/selectors. |
| Spotify controls, popup, and waveform | `~/.local/share/noctalia/plugins/spotify/`, plugin ID `flowerarch/spotify`. MPRIS for Spotify only, PipeWire for the playback waveform, and compositor mouse binds for outside-click dismissal. |
| Keyboard, cursor, language and terminals | `~/.config/hypr/config/{inputs,environment,binds}.lua`, `~/.config/uwsm/env`, `~/.config/environment.d/90-cursor.conf`, `~/.config/gtk-3.0/settings.ini`, Alacritty and Kitty configs and generated palette outputs. Active locale: `en_US.UTF-8`; US layout with Right Alt Compose. |
| Session apps | `~/.config/autostart/flowerarch-session-apps.desktop` calls the Hyprland handler in `config/autostart.lua` through UWSM. It skips missing Discord/Spotify executables and running duplicate processes. |
| Steam, game launchers, desktop entries | `~/.local/share/applications/steam.desktop` has the per-client CEF workaround. Other entries cover the Workshop manager, Steam games, and the optional Epic launcher. Icons come from installed icon themes. |
| Workshop wallpapers | `~/.local/bin/flower-workshop-wallpaper` loads the Python/GTK source in `~/.local/lib/flowerarch-workshop`. Its optional user unit is enabled for a future graphical session by `scripts/setup-session.sh --apply --workshop`; setup never starts it. The pinned renderer and CEF runtime live under `~/.local/opt/linux-wallpaperengine/`. |

The active profile files were regular files; the Workshop service enablement link was the only in-scope symlink. Noctalia's runtime settings had the same enabled plug-ins as the shared config plus an inactive, output-specific lockscreen layout. Noctalia state and its lockscreen geometry were not exported. The active shell had a single HDMI output at 1920×1080 around 144 Hz, a host-specific mouse battery selection, and NVIDIA userspace. The shared profile uses automatic output defaults and the laptop's default UPower battery. Display, GPU, UPower, and UWSM environment overrides stay host-local.

Package sources on the reference host included CachyOS's optimized and regular repositories and Arch `core`, `extra`, and `multilib`. Chrome was an AUR build. The Workshop renderer and patched Noctalia were local builds. The renderer's active source revision is unknown; the profile chooses and verifies a separate upstream commit and does not claim byte-for-byte identity. Epic Games Launcher was a vendor AppImage outside pacman. The optional Flower editor is a separate project, not needed for the shipped launcher shortcuts.
