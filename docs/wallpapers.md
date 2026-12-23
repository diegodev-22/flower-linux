# Wallpapers

Use `Super+Shift+W` for Noctalia's static wallpaper browser. The optional **Steam Workshop Wallpapers** desktop entry opens the Flower GTK manager. Its launcher, Python modules, and systemd user unit are included without artwork, local selection history, or subscriptions. The static browser works without Steam or the renderer.

1. Install the optional GTK, PyGObject, GdkPixbuf, FFmpeg (`ffmpeg` and `ffprobe`), and LZ4 packages in `optional.txt`. From a Steam installation you own, install Wallpaper Engine and obtain its assets; subscribe only to wallpapers you are entitled to use.
2. Follow the pinned [renderer build workflow](local-builds.md#steam-workshop-renderer). It installs the full CMake output, including CEF runtime files, under `~/.local/opt/linux-wallpaperengine/`. This selected upstream commit is verifiable, but it is not claimed to match the unrecorded revision of the reference machine's local renderer.
3. Plan and explicitly enable the user service after the build:

   ```sh
   profiles/cachyos-hyprland/scripts/setup-session.sh --dry-run --workshop
   profiles/cachyos-hyprland/scripts/setup-session.sh --apply --workshop
   ```

   This enables a future `graphical-session.target` start only. It does not start or restart the service now, and the unit's conditions require a local selection or pending selection before the renderer runs.
4. Open the manager (`~/.local/bin/flower-workshop-wallpaper pick`). Search the downloaded library by title, Workshop ID, or author and filter by type. The settings tab shows properties supported by the renderer; renderer settings cover output, frame rate, scaling, and pausing. Windowed preview tests the selected draft without changing the desktop. Apply waits for renderer readiness before saving that wallpaper's draft. Cancel discards unsaved drafts, and a failed Apply keeps the last saved selection. The static entry returns to Noctalia mode.

The default Steam library root is `~/.local/share/Steam/steamapps`. Set `FLOWER_WORKSHOP_STEAMAPPS` in the host's UWSM environment if you use a different root with both the assets and Workshop files. `FLOWER_WORKSHOP_RENDERER` may point to a different executable. Use `FLOWER_WORKSHOP_HWDEC=auto` or `no` if the default device-detected decoder is unsuitable. The manager passes the Steam Wallpaper Engine assets path explicitly and uses the renderer's `--screen-root`, `--list-properties`, `--set-property`, `--window`, `--scaling`, and `--screenshot` options. Its defaults are all outputs, 30 FPS, fill scaling, and pause options enabled. The renderer itself runs silently without mouse or parallax interaction; service logic handles pausing while fullscreen apps or configured game workspaces are active.

The manager's per-user selections and Steam subscriptions are not part of this repository. For unit disablement and recovery, see [session setup](session-setup.md#recovery).

## Artwork and compatibility

Library cards center-crop proportionally to fill their frames. The large preview loads its own image from the original video, a usable scene layer, or a locally referenced web background. It preserves the whole image and avoids physical-pixel upscaling. A listing image is a fallback; the preview reports its source, native dimensions, and limited resolution where applicable. Windowed preview is the way to check animation or effects.

| Type | Verified in the audit | Remaining check |
| --- | --- | --- |
| Video | A generated H.264/MP4 frame decoded at 1280×720; the reference service journal records successful `nvdec-copy` hardware decoding on its existing NVIDIA renderer. | Playback, codec coverage, frame pacing, decode path on the laptop, and software fallback if needed. The pinned build was not run on the reference GPU. |
| Scene | A generated base texture decoded at its native size; a scene with a missing base asset fell back to the listing thumbnail. | Layer compositing, animation, particles, shaders, and dependencies with owned items. The renderer can skip unrecognized objects or passes; float/string shader combos are unsupported in the pinned code. |
| Web | A generated project used its locally referenced background instead of its smaller listing image. The thumbnail reader does not execute the page. | CEF rendering, JavaScript and codec support, and local/external resources with an owned item. |
| Preset | A preset-only fixture was listed as unsupported. | The renderer accepts standalone `video`, `scene`, and `web` projects. A preset that refers to another Workshop item is not resolved into a standalone project by this manager. |

The audit simulated readiness failure and rollback, rejection of an abandoned draft at login, and pause decisions for visible fullscreen windows and tagged game slots. Verify actual pause/resume and restoration after a fresh UWSM login on the laptop. Wallpaper Engine compatibility depends on the item and renderer; passing the artwork checks does not imply it will render.
