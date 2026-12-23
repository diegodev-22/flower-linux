# Panel and plugins

Noctalia 5.8.0 hosts a 40 px top bar. The left contains launchers, open apps, and workspaces; Spotify and weather are centered; the tray, keyboard layout, network, volume, battery, clock, and session menu form the right capsule group. Weather uses IP-based location by default; disable auto-location or configure a local override if preferred.

The Flower Windows plugin shows 18 px app icons in 24×27 px buttons with 3 px gaps. Active apps and workspaces use a rounded translucent pink fill, inactive entries are muted, and urgent workspaces retain their alert style. The app context panel provides focus/restore, minimize, maximize, move, and close actions. The workspace list is refreshed from live compositor events and snapshots.

The Spotify plugin targets only Spotify's MPRIS service. It uses `pw-dump`, `pw-record`, and Python for the optional waveform; it can show controls without waveform capture. The floating playback panel includes local play state, metadata, and approved artwork URLs. The detached tray drawer uses an opaque surface; this setting is supported by the packaged Noctalia 5.8.0.

## Optional system capsule build

The reference session runs `~/.local/bin/noctalia-system-bar`. Only that build implements `center_ink`, which centers the glyph and text ink of the system group. The repo includes the source patch and MIT notice, not the binary. Packaged Noctalia is the fallback; the rest of the panel works without this alignment option. If stock validation reports `center_ink` as unknown, remove that line from the installed config for a stock-only setup.

Keep the matching packaged Noctalia assets installed. Follow the [v5.8.0 build dependency list](https://github.com/noctalia-dev/noctalia/blob/v5.8.0/BUILDING.md), then use a separate build directory:

```sh
# Run from the Flower Linux checkout; use a new checkout for upstream sources.
profile="$PWD/profiles/cachyos-hyprland"
git clone --branch v5.8.0 --depth 1 --recurse-submodules \
  https://github.com/noctalia-dev/noctalia.git noctalia-upstream
cd noctalia-upstream
git apply --check "$profile/scripts/noctalia-5.8.0-system-ink.patch"
git apply "$profile/scripts/noctalia-5.8.0-system-ink.patch"
meson setup build --buildtype=release --prefix=/usr -Dtests=disabled
meson compile -C build noctalia
install -D -m 755 build/noctalia "$HOME/.local/bin/noctalia-system-bar"
```

Back up any existing local `noctalia-system-bar` binary before installing over it. The Hyprland session chooses the local binary at the next start. To return to stock, move the local binary out of that path before a planned login. Recheck the patch before upgrading the base Noctalia version.
