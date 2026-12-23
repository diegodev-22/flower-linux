#!/usr/bin/env bash
set -euo pipefail

exec python3 - "$@" <<'PY'
import argparse
import os
from pathlib import Path
import subprocess

parser = argparse.ArgumentParser(description="Plan or prepare Flower user-session integration")
mode = parser.add_mutually_exclusive_group()
mode.add_argument("--dry-run", action="store_true", help="show changes without writing (default)")
mode.add_argument("--apply", action="store_true", help="enable selected user-session integration")
parser.add_argument("--workshop", action="store_true", help="enable the optional Workshop user service")
parser.add_argument("--home", type=Path, help="existing destination home (default: current user's home)")
args = parser.parse_args()


def safe_path(home, relative, allow_leaf_symlink=False):
    path = home
    parts = relative.parts
    for index, part in enumerate(parts):
        path /= part
        if path.is_symlink() and not (allow_leaf_symlink and index == len(parts) - 1):
            raise ValueError(f"refusing symlinked path component: {path}")
    return path


try:
    if args.apply and os.geteuid() == 0:
        raise ValueError("run session setup as your desktop user, without sudo")
    home = (args.home or Path.home()).expanduser().resolve(strict=True)
    if not home.is_dir() or home == Path("/"):
        raise ValueError(f"invalid destination home: {home}")

    autostart_rel = Path(".config/autostart/flowerarch-session-apps.desktop")
    autostart = safe_path(home, autostart_rel)
    if not autostart.is_file():
        raise ValueError(f"install the dotfiles first; missing {autostart}")
    if "require('config.autostart').start_minimized_apps()" not in autostart.read_text(encoding="utf-8"):
        raise ValueError(f"unexpected Flower session autostart entry: {autostart}")

    hypr_startup = safe_path(home, Path(".config/hypr/config/autostart.lua"))
    if not hypr_startup.is_file():
        raise ValueError(f"install the Hyprland profile first; missing {hypr_startup}")
    startup_text = hypr_startup.read_text(encoding="utf-8")
    if "pgrep -u" not in startup_text or "FLOWERARCH_STARTUP_MINIMIZED=1" not in startup_text:
        raise ValueError(f"session autostart is missing its duplicate-process guard: {hypr_startup}")

    print(f"KEEP   {autostart} (UWSM discovers it at the next Hyprland login)")
    print("GUARD  Discord and Spotify launch only when their process is not already running")
    if args.workshop:
        unit = safe_path(home, Path(".config/systemd/user/flowerarch-workshop-wallpaper.service"))
        if not unit.is_file():
            raise ValueError(f"install the dotfiles first; missing {unit}")
        custom_renderer = os.environ.get("FLOWER_WORKSHOP_RENDERER") if args.home is None else None
        if custom_renderer:
            renderer = Path(custom_renderer).expanduser()
        else:
            renderer = safe_path(home, Path(".local/opt/linux-wallpaperengine/linux-wallpaperengine"))
        if not renderer.is_file() or not os.access(renderer, os.X_OK):
            raise ValueError(f"build the optional renderer first; missing executable {renderer}")
        wants_rel = Path(".config/systemd/user/graphical-session.target.wants/"
                         "flowerarch-workshop-wallpaper.service")
        wants = safe_path(home, wants_rel, allow_leaf_symlink=True)
        expected_target = "../flowerarch-workshop-wallpaper.service"
        link_target = expected_target
        if wants.is_symlink():
            link_target = os.readlink(wants)
            if link_target not in (expected_target, str(unit)):
                raise ValueError(f"refusing unexpected service link: {wants}")
            link_action = "KEEP "
        elif wants.exists():
            raise ValueError(f"refusing to replace an existing service entry: {wants}")
        else:
            link_action = "ENABLE"
        print(f"{link_action} {wants} -> {link_target} (no service will be started)")
    else:
        wants = None
        print("SKIP   Optional Workshop service; pass --workshop after installing its renderer")

    if not args.apply:
        print("Dry run: no files, applications, or services were changed.")
        raise SystemExit(0)

    if wants is not None:
        if not wants.is_symlink():
            wants.parent.mkdir(parents=True, exist_ok=True)
            safe_path(home, wants_rel)
            wants.symlink_to(expected_target)
            print(f"Enabled {wants}.")
        else:
            print(f"Already enabled: {wants}")
        if args.home is None:
            subprocess.run(["systemctl", "--user", "daemon-reload"], check=True)
            print("Reloaded user unit definitions only; no service or desktop application was started.")
        else:
            print("Disposable home: skipped the live systemd user-manager reload.")
    else:
        print("Session setup is already up to date; no applications or services were started.")
except (OSError, ValueError, subprocess.SubprocessError) as error:
    parser.exit(1, f"Session setup stopped: {error}\n")
PY
