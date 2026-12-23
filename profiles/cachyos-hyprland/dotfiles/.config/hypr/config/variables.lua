-- Hyprland default apps

TERMINAL     = "alacritty"
FILE_MANAGER = "dolphin"
BROWSER      = "/usr/bin/google-chrome-stable"
EDITOR       = "gnome-text-editor --new-window"
CALCULATOR   = "gnome-calculator"

-- Monitors
MONITOR1 = ""
MONITOR2 = ""
MONITOR3 = ""
MONITOR_MODE = "preferred"
MONITOR_POSITION = "auto"
MONITOR_SCALE = "auto"

-- Host overrides are local and are not managed by the installer.
local config_home = os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") .. "/.config")
local host = config_home .. "/hypr/host.lua"
local file = io.open(host, "r")
if file then
    file:close()
    dofile(host)
end
PRIMARY_MONITOR = MONITOR1

-- Workspaces
NUM_WPM = 3 -- Number of workspaces per monitor (Max 10)
