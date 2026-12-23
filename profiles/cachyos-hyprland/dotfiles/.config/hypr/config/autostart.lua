-- Auto-start config
-- if you dont use UWSM add your auto start programs here, otherwise use XDG autostart https://wiki.archlinux.org/title/XDG_Autostart

local autostart = {}
local launched = false
local pending = {}
local launch_marker = "FLOWERARCH_STARTUP_MINIMIZED=1"
local startup_apps = {
    discord = { process = "discord", binary = "/usr/bin/discord", command = "/usr/bin/discord --url --" },
    spotify = {
        -- pgrep without -f reads the kernel's 15-character command name.
        process = "spotify|spotify-launche",
        binary = "/usr/bin/spotify-launcher",
        command = "/usr/bin/spotify-launcher",
    },
}

-- Called by UWSM's XDG autostart, after the Wayland session is ready.
function autostart.start_minimized_apps()
    if launched then return end
    launched = true
    for name, app in pairs(startup_apps) do
        pending[name] = true
        hl.exec_cmd(("if [ -x '%s' ] && ! pgrep -u \"$(id -u)\" -ix '%s' >/dev/null; then exec env %s %s; fi")
            :format(app.binary, app.process, launch_marker, app.command),
            { workspace = "1 silent", no_initial_focus = true })
    end
end

function autostart.is_pending_window(window)
    if not window or not window.mapped then return false end
    local app = window.class:lower()
    if not pending[app] or not window.pid or window.pid <= 0 then return false end
    local file = io.open("/proc/" .. window.pid .. "/environ", "rb")
    if not file then return false end
    local env = file:read("*a") or ""
    file:close()
    return ("\0" .. env):find("\0" .. launch_marker .. "\0", 1, true) ~= nil
end

local function park_startup_window(window)
    if not autostart.is_pending_window(window) or not window.workspace then return end
    local app = window.class:lower()
    -- Discord's updater splash is a separate window from the one to restore.
    if app == "discord" and (window.title == "" or window.title == "Discord Updater"
            or window.initial_title == "Discord Updater") then return end

    -- Enforce the origin even if the launcher forked or mapped after its exec rule.
    if window.workspace.id ~= 1 then
        hl.dispatch(hl.dsp.window.move({ window = window, workspace = 1, follow = false }))
    end
    if window.workspace and window.workspace.id == 1 then
        pending[app] = nil
        require("config.flowerarch_windows").minimize(window)
    end
end

hl.on("window.open", park_startup_window)
hl.on("window.title", park_startup_window)
hl.on("window.class", park_startup_window)

hl.on("hyprland.start", function ()
    hl.exec_cmd("dbus-update-activation-environment --systemd --all")
    hl.exec_cmd([[
        if [ -x "$HOME/.local/bin/noctalia-system-bar" ]; then
            exec "$HOME/.local/bin/noctalia-system-bar"
        else
            exec noctalia
        fi
    ]])
    hl.exec_cmd("xhost +SI:localuser:root")
end)

return autostart
