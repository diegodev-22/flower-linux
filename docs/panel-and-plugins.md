# Panel and plugins

Noctalia 5.8.0 hosts a reserved, non-auto-hiding 40 px top bar (verified on the active layer). The left capsule contains the launcher and settings; the taskbar and workspace/game indicators follow it. Spotify anchors the center group with weather immediately to its right. The right capsule contains the tray, keyboard-layout indicator, network, volume, battery, clock, and session menu. Weather uses approximate IP-based location by default. The bar itself is transparent without compositor blur or bar shadow; its rounded capsules have solid Flower palette fills.

The Flower Windows plugin centers 18 px app icons in 24×27 px buttons with 3 px gaps. Active apps and workspaces use a rounded soft-pink fill; inactive entries are muted and urgent workspaces retain their alert style. The taskbar does not use an underline. The app context panel provides focus/restore, minimize, maximize, move, and close actions. Workspace indicators refresh from compositor events and snapshots. The keyboard-layout widget hides with a single layout. Focused windows have a 2 px pastel-pink border; inactive windows have a 1 px muted border, with no glow.

The Spotify plugin targets only Spotify's MPRIS service. The optional waveform records the uniquely identified Spotify PipeWire stream and has no default-output fallback. The group stays available while Spotify is paused. A bounded title viewport keeps the slow marquee clear of the adjacent weather widget; the control order stays previous, play/pause, next. The popup updates elapsed time while playing, commits seeking on release, and uses a non-consuming outside-click observer without taking keyboard focus. The tray opens in a detached, rounded, opaque drawer and leaves icon colors unchanged.

## Optional system capsule build

The reference session runs `~/.local/bin/noctalia-system-bar`. The local patch implements `center_ink` for optical centering of the system group and keeps slider refreshes separate from user changes. Packaged Noctalia is the fallback; the Spotify plugin filters the stock slider's value echoes. If stock validation reports `center_ink` as unknown, remove that line from the installed config for a stock-only setup.

Use the pinned and checked [Noctalia build workflow](local-builds.md#noctalia-v580-with-system-group-ink-alignment) for dependencies, commit verification, patch application, build, validation, and rollback. Installing the local binary does not replace `/usr/bin/noctalia` or restart the running shell.

Native config validation and plugin lint cover the schema and entries. Test the rendered capsule centering and tray clipping at laptop scale, long Spotify titles, music controls with another app focused, and the popup's outside-click pass-through during a planned session.
