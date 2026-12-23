# Wallpapers

Use `Super+Shift+W` for Noctalia's static wallpaper browser. The optional **Steam Workshop Wallpapers** desktop entry opens the Flower GTK manager. Its launcher, Python modules, and systemd user unit are included without artwork, local selection history, or subscriptions.

1. Install the optional GTK, FFmpeg, and LZ4 packages in `optional.txt`. From your own Steam installation, obtain Wallpaper Engine's assets and subscribe to the Workshop wallpapers you are entitled to use.
2. Build [Almamu/linux-wallpaperengine](https://github.com/Almamu/linux-wallpaperengine#build) with Wayland/layer-shell support, following upstream's dependency and submodule instructions. Record the source revision. The reference local binary did not expose a confirmed revision. Place the complete build output, including its runtime data, under `~/.local/opt/linux-wallpaperengine/` so the executable is `~/.local/opt/linux-wallpaperengine/linux-wallpaperengine`. Back up an existing renderer directory before replacing it. The manager expects the `--screen-root`, `--list-properties`, `--set-property`, `--window`, `--scaling`, and `--screenshot` options.
3. Enable the installed unit as your user, without starting or restarting anything in the current session:

   ```sh
   systemctl --user daemon-reload
   systemctl --user enable flowerarch-workshop-wallpaper.service
   ```

4. Pick a wallpaper from the manager (`~/.local/bin/flower-workshop-wallpaper pick`). It can preview a wallpaper in a separate window, set renderer properties, and return to static mode. The service loads only a selection created locally after installation.

The default Steam library root is `~/.local/share/Steam/steamapps`. Set `FLOWER_WORKSHOP_STEAMAPPS` in the host's UWSM environment if you use a different root with both the assets and Workshop files. `FLOWER_WORKSHOP_RENDERER` may point to a different executable. Use `FLOWER_WORKSHOP_HWDEC=auto` or `no` if the default device-detected decoder is unsuitable. Use the manager to choose an output, frame rate, scaling, and fullscreen/game workspace pause behavior. Its defaults are all outputs, 30 FPS, fill scaling, and pause options enabled. The renderer itself runs silently without mouse or parallax interaction; service logic handles pausing.
