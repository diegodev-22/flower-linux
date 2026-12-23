# Workspaces and Alt+Tab

`flower_grid` lays out ordinary tiled windows in a 2×2 grid, with one full-area window, two side-by-side windows, or three windows as one full-height left and two stacked right. Four windows fill the four grid cells. When a fifth ordinary tiled window would exceed the four-tile limit, the compositor moves the overflow window to the next available ordinary workspace on that monitor and follows it. Floating, fullscreen, grouped, pinned, and game windows do not count toward this limit and follow separate rules.

Workspace 1 remains available when empty. Ordinary numbered workspaces above it are released after the last open or restorable window goes away; a still-running process with no mapped window does not reserve one. Higher occupied ordinary workspaces compact downward with a native workspace-ID change, retaining window membership and focus. The Noctalia indicator receives `changeworkspaceid`, so the displayed number and `Super+number` stay aligned. Game slots and parked-window origin tags are updated in the same pass. The scratchpad and parking workspaces are special and excluded from compaction.

`Super+Down` unmaximizes if needed and parks an eligible window in `special:flowerarch-minimized`; it does not close the process. A tag records the original ordinary workspace and fullscreen state. The taskbar and both switchers restore that same window to its origin, including fullscreen state. A parked window still counts toward workspace occupancy. If restoring a tiled window would overflow a full grid or a fullscreen workspace, it is restored floating rather than displacing another window. Game windows and pinned windows are protected from the standard parking action. Game windows are also not candidates for normal window switching.

## Fast and precision switching

- **Fast (local)**: tap and release Alt+Tab to walk MRU application windows in the focused window's workspace; use Alt+Shift+Tab to go backward. Parked windows are eligible only when their recorded origin is the focused workspace. If no application window is focused or no other candidate is eligible, this path leaves focus alone.
- **Precision**: while holding Alt, press and release Tab, then press Tab again before releasing Alt to enter Noctalia's held global overview. Further Tab/Shift+Tab presses step through it; releasing Alt confirms the selection. `Alt+Esc` cancels. Noctalia's activation restores parked selections through the shared window activation handler.

Switching only selects application windows; it does not forward browser-tab shortcuts. The gesture and switcher integration live in `flowerarch_windows.lua` and `binds.lua`, with Noctalia configured for MRU ordering.
