# Keybindings

The authoritative list is `dotfiles/.config/hypr/config/binds.lua` in the profile. `Super` is the logo key. The default keyboard layout is US and Right Alt is Compose (`compose:ralt`); use a host override for a different laptop layout. Number-row workspace bindings use physical positions so they also work on layouts such as AZERTY.

| Binding | Action |
| --- | --- |
| `Super+Enter`, `Super+E`, `Super+Shift+E` | Alacritty, Dolphin, Nano in Alacritty |
| `Super+T`, `Super+C`, `Super+B` | GNOME Text Editor, calculator, browser |
| `Super+Space`, `Super+.`, `Super+Z`, `Super+X` | Launcher, emoji launcher, Settings, Control Center |
| `Super+Q`, `Super+Shift+Q`, `Super+Esc` | Close window, confirm closing windows in this workspace, dismiss overlays |
| `Super+Up`, `Super+Down`, `Super+F` | Maximize, unmaximize or park, fullscreen |
| `Super+Left/Right`, `Super+Ctrl+Up/Down` | Directional focus |
| `Super+Shift+Arrows`, `Super+Shift+N` | Move directionally; move tile to the next workspace with room |
| `Super+Alt+Space` | Toggle floating |
| `Super+1…0`, `Super+Shift+1…9` | Focus workspaces 1–10; move the focused window to 1–9 |
| `Super+Ctrl+Left/Right`, `Super+wheel` | Cycle occupied workspaces on the monitor |
| `Super+S`, `Super+Alt+S`, `Super+D` | Toggle scratchpad, send window to scratchpad, show desktop |
| `Alt+Tab`, `Alt+Shift+Tab`, `Alt+Esc` | Forward or reverse [window switching](workspaces-and-alt-tab.md); cancel precision mode |
| `Super+W`, `Super+Shift+W`, `Super+V`, `Super+A` | Peek bar, wallpaper picker, clipboard, notifications |
| `Super+P`, `Super+Shift+S`, `Print` | Color picker, region to clipboard, fullscreen screenshot via configured tool |
| `Super+Alt+Left/Enter/Right` | Spotify previous, play/pause, next |
| `Super+L`, `Super+Alt+C`, `Ctrl+Shift+Esc` | Lock, session menu, btop |

Media, volume, and brightness hardware keys go to Noctalia. `Super+mouse drag` and `Super+right-mouse drag` move and resize. The touchpad uses four fingers horizontally to switch workspaces and three fingers down/up/left for close/fullscreen/float. The default `capitaine-cursors` theme is exported through the user environment at 24 px; override it locally if the laptop needs a different pointer theme or size. Alacritty is the default terminal (100×30, 80% opacity, 10,000-line scrollback, system monospace at 12 pt); Kitty remains configured as an alternative. Both import Noctalia-generated colors. `Super+Shift+E` opens Nano in Alacritty.
