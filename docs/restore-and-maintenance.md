# Restore and maintenance

`install.sh --dry-run` lists changes; `--apply` creates a private timestamped record in `~/.local/state/flower-linux/backups/`. Each run stores previous files under `files/` with paths relative to the selected home, plus `replaced.txt` and `created.txt`. Nothing is backed up when all files are already identical.

To roll back, review the printed backup, compare each saved file with the installed version, and copy the approved replacements from `files/` back to the same home-relative paths. The backup retains original permissions. Review `created.txt` and remove only files that you do not want to keep and have not edited since. Review both lists after a partial install. If you enabled the Workshop service only for this profile, you can disable it with `systemctl --user disable flowerarch-workshop-wallpaper.service`; use a later planned login to change the running session.

Keep machine settings in `host.lua`, `90-host.toml`, or the host UWSM environment. Before updating a profile, review upstream changes, run another dry run, and apply only when you are ready for the affected programs to pick up changes.

Run `profiles/cachyos-hyprland/scripts/validate.sh` with Python 3.11+, Lua's `luac`, Luau's `luau-compile`, and `desktop-file-utils`. When available, the script also uses Noctalia's native config/plugin checks and GTK introspection to parse the CSS imports. Static validation does not test graphics, hardware, app logins, or every aspect of a Wayland session.
