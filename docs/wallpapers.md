# Wallpapers

Use `Super+Shift+W` for Noctalia's static wallpaper browser. The optional **Steam Workshop Wallpapers** desktop entry opens the Flower GTK manager. Its launcher, Python modules, and systemd user unit are included without artwork, local selection history, or subscriptions. The static browser works without Steam or the renderer.

1. Install the optional GTK, FFmpeg, and LZ4 packages in `optional.txt`. From a Steam installation you own, install Wallpaper Engine and obtain its assets; subscribe only to wallpapers you are entitled to use.
2. Follow the pinned [renderer build workflow](local-builds.md#steam-workshop-renderer). It installs the full CMake output, including CEF runtime files, under `~/.local/opt/linux-wallpaperengine/`. This selected upstream commit is verifiable, but it is not claimed to match the unrecorded revision of the reference machine's local renderer.
3. Plan and explicitly enable the user service after the build:

   ```sh
   profiles/cachyos-hyprland/scripts/setup-session.sh --dry-run --workshop
   profiles/cachyos-hyprland/scripts/setup-session.sh --apply --workshop
   ```

   This enables a future `graphical-session.target` start only. It does not start or restart the service now, and the unit's conditions require a local selection or pending selection before the renderer runs.
4. Pick a wallpaper from the manager (`~/.local/bin/flower-workshop-wallpaper pick`). It can preview a wallpaper in a separate window, set renderer properties, and return to static mode. The service loads only a selection created locally after installation.

The default Steam library root is `~/.local/share/Steam/steamapps`. Set `FLOWER_WORKSHOP_STEAMAPPS` in the host's UWSM environment if you use a different root with both the assets and Workshop files. `FLOWER_WORKSHOP_RENDERER` may point to a different executable. Use `FLOWER_WORKSHOP_HWDEC=auto` or `no` if the default device-detected decoder is unsuitable. The manager passes the Steam Wallpaper Engine assets path explicitly and uses the renderer's `--screen-root`, `--list-properties`, `--set-property`, `--window`, `--scaling`, and `--screenshot` options. Its defaults are all outputs, 30 FPS, fill scaling, and pause options enabled. The renderer itself runs silently without mouse or parallax interaction; service logic handles pausing while fullscreen apps or configured game workspaces are active.

The manager's per-user selections and Steam subscriptions are not part of this repository. For unit disablement and recovery, see [session setup](session-setup.md#recovery).
