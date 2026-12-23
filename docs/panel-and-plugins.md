# Panel and plugins

Noctalia 5.8.0 hosts a reserved, non-auto-hiding 40 px transparent top bar. The left capsule contains the launcher and settings; the taskbar and workspaces follow it. Spotify controls and weather are centered. The right capsule contains the tray, keyboard-layout indicator, network, volume, battery, clock, and session menu. Weather uses approximate IP-based location by default; disable auto-location or configure a local override if preferred. The capsule uses the Flower palette, rounded translucent fills, and no compositor blur or bar shadow.

The Flower Windows plugin shows 18 px app icons in 24×27 px buttons with 3 px gaps. Active apps and workspaces use a rounded translucent pink fill, inactive entries are muted, and urgent workspaces retain their alert style. The app context panel provides focus/restore, minimize, maximize, move, and close actions. The workspace list is refreshed from live compositor events and snapshots. The keyboard-layout widget hides when there is only one layout and shows no glyph; it remains visible alongside the network, volume, battery, clock, and session controls.

The Spotify plugin targets only Spotify's MPRIS service. It uses `pw-dump`, `pw-record`, and Python for the optional playback waveform; the controls still work when waveform capture is unavailable. Its anchored bar control and floating playback panel display local play state and metadata and use the service's artwork URL. Previous, play/pause, and next also have Hyprland shortcuts. The tray opens in a detached, opaque floating drawer and leaves icon colors unchanged.

## Optional system capsule build

The reference session runs `~/.local/bin/noctalia-system-bar`. Only that build implements `center_ink`, which centers the glyph and text ink of the system group. The repository includes the source patch and MIT notice, not the binary. Packaged Noctalia is the fallback; the rest of the panel works without this alignment option. If stock validation reports `center_ink` as unknown, remove that line from the installed config for a stock-only setup.

Use the pinned and checked [Noctalia build workflow](local-builds.md#noctalia-v580-with-system-group-ink-alignment) for dependencies, commit verification, patch application, build, validation, and rollback. Installing the local binary does not replace `/usr/bin/noctalia` or restart the running shell.
