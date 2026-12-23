# Troubleshooting

| Symptom | Check |
| --- | --- |
| Unexpected monitor mode or scale | Compare `hyprctl monitors` with `~/.config/hypr/host.lua`. Empty `MONITOR1` uses the wildcard output rule. |
| Hyprland or workspace plugin error | Check `hyprctl configerrors`; ensure the profile files are loaded from the active Lua configuration. On the bar, check both `hyprctl -j workspaces` and the widget snapshot before assuming an indicator is stale. |
| No taskbar, weather, or local plugins | Check the running Noctalia version, configured plugin IDs, `noctalia plugins lint ~/.local/share/noctalia/plugins`, network access for weather, and user overrides in Noctalia settings. |
| System text looks vertically offset | Packaged Noctalia lacks the optional patched `center_ink` renderer. Follow the version-matched build instructions. |
| No Spotify controls or waveform | Confirm Spotify is running, `busctl --user list` exposes `org.mpris.MediaPlayer2.spotify`, and PipeWire/WirePlumber are ready. The source requires `pw-dump` and `pw-record` for the waveform. |
| Discord or Spotify did not start minimized | Check the UWSM graphical session, the generated XDG autostart unit and its user journal, and that the native launchers exist. An already-running app is deliberately not relaunched. |
| Steam starts with a black UI | Verify that the desktop entry points to `/usr/bin/steam -cef-disable-gpu`. Check `~/.local/share/Steam/logs/webhelper.txt` and `console-linux.txt` locally; redact personal details before sharing. |
| Workshop manager shows no items or no frame | Verify the Steam library root, Wallpaper Engine `assets`, renderer build, and `journalctl --user -u flowerarch-workshop-wallpaper.service`. Return to the static picker if a project cannot render. |

Report the exact versions and commands checked, including whether an issue happens in a new login. Do not attach raw user-state files or account logs.
