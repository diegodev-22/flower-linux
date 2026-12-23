# Keybindings

The compositor bindings below are from `profiles/cachyos-hyprland/dotfiles/.config/hypr/config/binds.lua` and were compared with the active Hyprland 0.57.2 binding table. `Super` is the logo key. The 95 registered entries include individual number-row binds and ten non-consuming pointer observers for Spotify (press and release on buttons 272–276); no exact duplicate triggers were found.

| Binding | Action |
| --- | --- |
| `Super+Enter`, `Super+E`, `Super+Shift+E` | Alacritty, Dolphin, Nano in Alacritty |
| `Super+T`, `Super+C`, `Super+B` | GNOME Text Editor (new window), GNOME Calculator, Google Chrome Stable (overridable) |
| `Super+Space`, `Super+.`, `Super+Z`, `Super+X` | Launcher, emoji launcher, Settings, Control Center |
| `Super+Q`, `Super+Shift+Q`, `Super+Esc` | Close window, confirm closing windows in this workspace, dismiss overlays |
| `Super+Up`, `Super+Down`, `Super+F` | Maximize, unmaximize or park, fullscreen |
| `Super+Left/Right`, `Super+Ctrl+Up/Down` | Directional focus |
| `Super+Shift+Arrows`, `Super+Shift+N` | Move directionally; move tile to the next workspace with room |
| `Super+Shift+wheel up/down` | Move the focused window to the previous/next monitor |
| `Super+left/right mouse drag` | Move/resize a window |
| `Super+Alt+Space` | Toggle floating |
| `Super+J` | Toggle split direction in a dwindle workspace |
| `Super+1…0`, `Super+Shift+1…9` | Focus workspaces 1–10; move the focused window to 1–9 |
| `Super+Ctrl+Left/Right`, `Super+wheel up/down` | Cycle previous/next occupied workspace on the monitor |
| `Super+S`, `Super+Alt+S`, `Super+D` | Toggle scratchpad, send window to scratchpad, show desktop |
| `Alt+Tab`, `Alt+Shift+Tab`, `Alt+Esc` | Forward or reverse [window switching](workspaces-and-alt-tab.md); cancel precision mode |
| `Super+W`, `Super+Shift+W`, `Super+V`, `Super+A` | Peek bar for 4.5 seconds over fullscreen, wallpaper picker, clipboard, notifications |
| `Super+P`, `Super+Shift+S`, `Print` | Color picker, region to clipboard, fullscreen screenshot via configured tool |
| `Super+-`, `Super++` | Decrease/increase compositor zoom (1×–3×) |
| `Super+Alt+Left/Enter/Right` | Spotify previous, play/pause, next |
| `Super+L`, `Super+Alt+C`, `Ctrl+Shift+Esc` | Lock, session menu, btop |
| `XF86AudioRaiseVolume`, `XF86AudioLowerVolume`, `XF86AudioMute`, `XF86AudioMicMute` | Raise/lower output volume, mute output, mute microphone |
| `XF86AudioPlay`, `XF86AudioPause`, `XF86AudioNext`, `XF86AudioPrev` | Noctalia media toggle, pause, next, previous (general media keys) |
| `XF86MonBrightnessUp/Down` | Raise/lower brightness |

Number-row bindings use physical positions. Games are launched from the application launcher, Steam, or their shipped desktop entries. Go to a live game slot with its current `Super+number`, the gamepad indicator, or workspace cycling; there is no separate fixed game shortcut. Restore parked windows through their taskbar buttons or a switcher. The session menu has its own `1`–`5` actions: lock, log out, lock and suspend, reboot, and shut down.

The touchpad uses four fingers horizontally to switch workspaces and three fingers down/up/left for close/fullscreen/float. The verified US layout maps Right Alt to Compose (`compose:ralt`): tap it, then `'` and `a/e/i/o/u` for `á/é/í/ó/ú`, `"` and `u` for `ü`, or `~` and `n` for `ñ`. This is independent of spell-check language.

The dark XCursor theme is `capitaine-cursors` at 24 px, with Hyprcursor disabled. Alacritty is the default terminal (100×30, 10,000-line scrollback, system monospace at 12 pt). Its 0.8 opacity supplies the transparency; Hyprland uses full window opacity and disables blur for Alacritty only. Kitty retains its own appearance as an optional alternative. Both import Noctalia-generated colors.
