# Workspaces and Alt+Tab

`flower_grid` lays out up to four ordinary tiled windows and finds room on a following workspace when a window would exceed that limit. Floating windows, fullscreen windows, groups, and game slots have separate rules.

Workspace 1 remains available when empty. Ordinary numbered workspaces above it are released after the last open or restorable window goes away. Closing an app window whose process remains alive does not reserve that workspace indefinitely. Higher occupied workspaces are compacted with a native ID change, retaining their windows and focus. The Noctalia indicator receives `changeworkspaceid`, so the displayed number and `Super+number` refer to the same workspace. Game slots and park-origin tags are updated in the same pass. The scratchpad and parking workspaces are special and excluded from compaction.

`Super+Down` parks an eligible window in `special:flowerarch-minimized` after unmaximizing if needed. The park tag records the original workspace and fullscreen state. The taskbar and switcher restore the same window to that workspace. A parked window still counts toward occupancy; restoring into a full grid can float the window instead of displacing another window. Game windows and pinned windows are protected from the standard parking action.

## Fast and precision switching

- **Fast**: tap and release Alt+Tab to walk MRU windows in the focused window's workspace; add Shift to go backward. Only parked windows whose original workspace matches are eligible. If no application window is focused or no other candidate is eligible, the fast path leaves focus alone.
- **Precision**: while holding Alt, press and release Tab, then press Tab again before releasing Alt to enter Noctalia's held global overview. Further Tab/Shift+Tab presses step through it; releasing Alt confirms the selection. `Alt+Esc` cancels. Noctalia's activation restores parked selections through the shared window activation handler.

Switching only selects application windows; it does not forward browser-tab shortcuts. The gesture and switcher integration live in `flowerarch_windows.lua` and `binds.lua`, with Noctalia configured for MRU ordering.
