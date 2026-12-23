# User-session setup and recovery

Dotfile deployment and session integration are separate. The dotfile installer copies the XDG autostart entry and systemd user unit but does not enable units or launch applications.

## What happens automatically

- At a future Hyprland login, UWSM discovers `~/.config/autostart/flowerarch-session-apps.desktop`.
- Its Hyprland handler starts Discord and Spotify on workspace 1 only when the corresponding executable exists and an exact-name process check finds no instance for the current user. Marked startup windows bypass ordinary overflow until they can be parked, and Discord's updater is not parked in place of its main window. The parked window's origin is workspace 1; restore it from the taskbar or a switcher.
- Hyprland starts Noctalia as part of the compositor session. It selects `~/.local/bin/noctalia-system-bar` when present and otherwise uses the package-managed `noctalia`.
- The Workshop wallpaper service is **not** enabled by the dotfile installer.

## Plan and apply the optional Workshop service

After installing the profile files and building the user-local renderer, review the plan and explicitly opt in:

```sh
profiles/cachyos-hyprland/scripts/setup-session.sh --dry-run --workshop
profiles/cachyos-hyprland/scripts/setup-session.sh --apply --workshop
```

The script creates the `graphical-session.target.wants/flowerarch-workshop-wallpaper.service` link and reloads unit definitions for the real user home. It accepts an existing link created by `systemctl enable` and honors `FLOWER_WORKSHOP_RENDERER` when set in that user's environment. The setup script does not use `--now`, `start`, or `restart`. At a later graphical login the service uses the saved wallpaper selection; pending drafts without a live Apply caller are discarded. Without `--workshop`, the script leaves service enablement unchanged. An explicit `--home` is offline and never reloads the live user manager.

For the manual systemd equivalent, after copying files and when ready to enable only future-session behavior:

```sh
systemctl --user daemon-reload
systemctl --user enable flowerarch-workshop-wallpaper.service
```

Do not add `--now`. If the service is no longer wanted, `systemctl --user disable flowerarch-workshop-wallpaper.service` removes future-session enablement without stopping the current session.

## Recovery

The setup script refuses symlinked parent paths and unexpected existing entries; it will not replace them. To undo only its enablement, remove the link with `systemctl --user disable flowerarch-workshop-wallpaper.service` or remove the exact `graphical-session.target.wants/flowerarch-workshop-wallpaper.service` link after verifying its target. Reload definitions with `systemctl --user daemon-reload`. This does not stop a currently running wallpaper service; let it end at logout or stop it separately when changing the live session is intended.

The session-apps desktop entry itself is a managed dotfile. Restore its previous version using the backup created by `install.sh`; review `created.txt` before removing newly installed files. See [restore and maintenance](restore-and-maintenance.md).
