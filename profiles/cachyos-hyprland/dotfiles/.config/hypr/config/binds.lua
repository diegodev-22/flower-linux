local mainMod = "SUPER"
local noctCall = "noctalia msg "
local launchPrefix = "uwsm app -- " -- if you are not using UWSM, make this empty (e.g. "")
local flowerarch = require("config.flowerarch")
local windows = require("config.flowerarch_windows")

-- AZERTY fix: the number-row keys emit symbols (& é " ' ...) without Shift, so
-- binding to the digit characters fails. Bind by physical keycode instead.
-- Digit d -> evdev keycode: 1..9 => 10..18, 0 => 19
local function digitCode(d)
    return "code:" .. (d == 0 and 19 or (9 + d))
end

---------------------------
---- WINDOW MANAGEMENT ----
---------------------------

-- Window manipulation
hl.bind(mainMod .. " + Escape",      windows.dismiss_overlays)
hl.bind(mainMod .. " + Q",           function() windows.close() end)
hl.bind(mainMod .. " + SHIFT + Q",   windows.request_close_workspace)
hl.bind(mainMod .. " + Up",          function() windows.maximize() end)
hl.bind(mainMod .. " + Down",        windows.down)
hl.bind(mainMod .. " + ALT + Space", hl.dsp.window.float({ action = "toggle" }))
hl.bind(mainMod .. " + D",           flowerarch.toggle_desktop)
hl.bind(mainMod .. " + F",           hl.dsp.window.fullscreen())
hl.bind(mainMod .. " + J", function()
    local workspace = hl.get_active_workspace()
    if workspace and workspace.tiled_layout == "dwindle" then
        hl.dispatch(hl.dsp.layout("togglesplit"))
    end
end)

-- Change focus
hl.bind(mainMod .. " + Left",  hl.dsp.focus({ direction = "left" }))
hl.bind(mainMod .. " + Right", hl.dsp.focus({ direction = "right" }))
hl.bind(mainMod .. " + CONTROL + Up",   hl.dsp.focus({ direction = "up" }))
hl.bind(mainMod .. " + CONTROL + Down", hl.dsp.focus({ direction = "down" }))
hl.bind("ALT + Tab",           function() windows.alt_tab_press(1) end, { dont_inhibit = true })
hl.bind("ALT + SHIFT + Tab",   function() windows.alt_tab_press(-1) end, { dont_inhibit = true })
hl.bind("ALT + Escape",        windows.alt_tab_escape, { dont_inhibit = true, non_consuming = true })

-- Move active window around workspaces & monitors
hl.bind(mainMod .. " + SHIFT + Up",                   hl.dsp.window.move({ direction = "u" }))
hl.bind(mainMod .. " + SHIFT + Right",                hl.dsp.window.move({ direction = "r" }))
hl.bind(mainMod .. " + SHIFT + Left",                 hl.dsp.window.move({ direction = "l" }))
hl.bind(mainMod .. " + SHIFT + Down",                 hl.dsp.window.move({ direction = "d" }))
hl.bind(mainMod .. " + SHIFT + mouse_up",             hl.dsp.window.move({ monitor   = "-1" }))
hl.bind(mainMod .. " + SHIFT + mouse_down",           hl.dsp.window.move({ monitor   = "+1" }))
hl.bind(mainMod .. " + SHIFT + N",                   flowerarch.move_tile)

-- Move & Resize with mouse
hl.bind(mainMod .. " + mouse:272", hl.dsp.window.drag())
hl.bind(mainMod .. " + mouse:273", hl.dsp.window.resize())

-- The Spotify panel has no focus grab or click shield. Observe the press and
-- release without consuming either, so the underlying target gets the click.
for _, button in ipairs({ 272, 273, 274, 275, 276 }) do
    local key = "mouse:" .. button
    local outside
    hl.bind(key, function()
        outside = nil
        local cursor = hl.get_cursor_pos()
        for _, layer in ipairs(hl.get_layers()) do
            if layer.mapped and layer.namespace == "noctalia-panel" then
                -- Noctalia 5.8's default downward shadow adds 14 px around
                -- the panel body and 2 more below it, outside its input region.
                if cursor.x < layer.x + 14 or cursor.x >= layer.x + layer.w - 14
                        or cursor.y < layer.y + 14 or cursor.y >= layer.y + layer.h - 16 then
                    outside = layer
                end
                break
            end
        end
    end, { non_consuming = true, ignore_mods = true })
    hl.bind(key, function()
        local panel = outside
        outside = nil
        if not panel then return end
        hl.timer(function()
            if panel.mapped then hl.exec_cmd(noctCall .. "panel-close flowerarch/spotify:playback") end
        end, { timeout = 40, type = "oneshot" })
    end, { release = true, non_consuming = true, ignore_mods = true })
end

-- Zoom
local function zoomfunction(value)
    local zoomvalue = hl.get_config("cursor:zoom_factor")
    if (zoomvalue + value) > 3.0 then
        hl.config({ cursor = { zoom_factor = 3.0 } })
    elseif (zoomvalue + value) < 1.0 then
        hl.config({ cursor = { zoom_factor = 1.0 } })
    else
        hl.config({ cursor = { zoom_factor = zoomvalue + value } })
    end
end
hl.bind(mainMod .. " + Minus", function() zoomfunction(-0.3) end, { repeating = true})
hl.bind(mainMod .. " + Plus", function() zoomfunction(0.3) end, { repeating = true })

------------------
---- LAUNCHER ----
------------------

hl.bind(mainMod .. " + Return",     hl.dsp.exec_cmd(launchPrefix .. TERMINAL))
hl.bind(mainMod .. " + E",          hl.dsp.exec_cmd(launchPrefix .. FILE_MANAGER))
hl.bind(mainMod .. " + SHIFT + E",  hl.dsp.exec_cmd(launchPrefix .. TERMINAL .. " -e nano"))
hl.bind(mainMod .. " + T",          hl.dsp.exec_cmd(launchPrefix .. EDITOR))
hl.bind(mainMod .. " + C",          hl.dsp.exec_cmd(launchPrefix .. CALCULATOR))
hl.bind(mainMod .. " + B",          hl.dsp.exec_cmd(launchPrefix .. BROWSER))
hl.bind(mainMod .. " + W",          flowerarch.peek_bar)
hl.bind("CONTROL + SHIFT + Escape", hl.dsp.exec_cmd(launchPrefix .. TERMINAL .. " -e btop"))
hl.bind(mainMod .. " + Z",          hl.dsp.exec_cmd(noctCall .. "settings-toggle"))
hl.bind(mainMod .. " + X",          hl.dsp.exec_cmd(noctCall .. "panel-toggle control-center"))
hl.bind(mainMod .. " + Space",      hl.dsp.exec_cmd(noctCall .. "panel-toggle launcher"))
hl.bind(mainMod .. " + period",     hl.dsp.exec_cmd(noctCall .. "panel-toggle launcher /emo"))
hl.bind(mainMod .. " + L",          hl.dsp.exec_cmd(noctCall .. "session lock"))
hl.bind(mainMod .. " + ALT + C",    hl.dsp.exec_cmd(noctCall .. "panel-toggle session"))

---------------------------
---- HARDWARE CONTROLS ----
---------------------------

-- Audio
hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd(noctCall .. "volume-up"),   { locked = true, repeating = true })
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd(noctCall .. "volume-down"), { locked = true, repeating = true })
hl.bind("XF86AudioMute",        hl.dsp.exec_cmd(noctCall .. "volume-mute"), { locked = true })
hl.bind("XF86AudioMicMute",     hl.dsp.exec_cmd(noctCall .. "mic-mute"),    { locked = true })

-- Media
hl.bind("XF86AudioPlay",  hl.dsp.exec_cmd(noctCall .. "media toggle"),   { locked = true })
hl.bind("XF86AudioPause", hl.dsp.exec_cmd(noctCall .. "media pause"),    { locked = true })
hl.bind("XF86AudioNext",  hl.dsp.exec_cmd(noctCall .. "media next"),     { locked = true })
hl.bind("XF86AudioPrev",  hl.dsp.exec_cmd(noctCall .. "media previous"), { locked = true })

-- Target Spotify directly; keep the existing universal hardware media keys.
local spotify = "busctl --user --auto-start=no --quiet call org.mpris.MediaPlayer2.spotify "
    .. "/org/mpris/MediaPlayer2 org.mpris.MediaPlayer2.Player "
hl.bind(mainMod .. " + ALT + Left",  hl.dsp.exec_cmd(spotify .. "Previous"))
hl.bind(mainMod .. " + ALT + Return", hl.dsp.exec_cmd(spotify .. "PlayPause"))
hl.bind(mainMod .. " + ALT + Right", hl.dsp.exec_cmd(spotify .. "Next"))

-- Brightness
hl.bind("XF86MonBrightnessUp",   hl.dsp.exec_cmd(noctCall .. "brightness-up"),   { locked = true, repeating = true })
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd(noctCall .. "brightness-down"), { locked = true, repeating = true })

-------------------
---- UTILITIES ----
-------------------

-- Screen Capture
hl.bind(mainMod .. " + P",     hl.dsp.exec_cmd("hyprpicker -a -n"))
hl.bind(mainMod .. " + SHIFT + S", hl.dsp.exec_cmd(noctCall .. "screenshot-region --copy-to-clipboard --no-pipe-to-command"))
hl.bind("Print",                   hl.dsp.exec_cmd(noctCall .. "screenshot-fullscreen"))

-- Theming and Wallpaper
hl.bind(mainMod .. " + SHIFT + W", hl.dsp.exec_cmd(noctCall .. "panel-toggle wallpaper"))

-- Clipboard
hl.bind(mainMod .. " + V", hl.dsp.exec_cmd(noctCall .. "panel-toggle clipboard"))

-- Notifications
hl.bind(mainMod .. " + A", hl.dsp.exec_cmd(noctCall .. "panel-toggle control-center notifications"))

-------------------------------
---- WORKSPACES & MONITORS ----
-------------------------------

hl.bind(mainMod .. " + " .. digitCode(0), hl.dsp.focus({ workspace = 10 }))
for i = 1, 9 do
    hl.bind(mainMod .. " + " .. digitCode(i), hl.dsp.focus({ workspace = i }))
    hl.bind(mainMod .. " + SHIFT + " .. digitCode(i), function()
        flowerarch.move_to(hl.get_active_window(), i)
    end)
end

-- Cycle occupied workspaces, including those containing only minimized windows.
hl.bind(mainMod .. " + CONTROL + Right", function() windows.cycle_workspace(1) end)
hl.bind(mainMod .. " + CONTROL + Left",  function() windows.cycle_workspace(-1) end)
hl.bind(mainMod .. " + mouse_down",     function() windows.cycle_workspace(1) end)
hl.bind(mainMod .. " + mouse_up",       function() windows.cycle_workspace(-1) end)

-- Special workspace (scratchpad)
hl.bind(mainMod .. " + ALT + S", function()
    local window = hl.get_active_window()
    if window and not flowerarch.is_game(window) then
        hl.dispatch(hl.dsp.window.move({ window = window, workspace = "special" }))
    end
end)
hl.bind(mainMod .. " + S",         windows.toggle_scratchpad)
