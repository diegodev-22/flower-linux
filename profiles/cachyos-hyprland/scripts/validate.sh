#!/usr/bin/env bash
set -euo pipefail

profile=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
dotfiles="$profile/dotfiles"
for tool in python3 luac luau-compile desktop-file-validate; do
    command -v "$tool" >/dev/null || { printf 'Missing validator: %s\n' "$tool" >&2; exit 1; }
done

while IFS= read -r -d '' file; do
    case "$file" in
        *.lua) luac -p "$file" ;;
        *.luau) luau-compile --null "$file" >/dev/null ;;
        *.sh) bash -n "$file" ;;
        *.desktop)
            if ! messages=$(desktop-file-validate "$file" 2>&1); then
                # desktop-file-utils does not yet list Hyprland. UWSM uses
                # the actual XDG_CURRENT_DESKTOP value, which is Hyprland.
                expected="$file: error: value \"Hyprland;\" for key \"OnlyShowIn\" in group \"Desktop Entry\" contains an unregistered value \"Hyprland\"; values extending the format should start with \"X-\""
                if [[ "$file" != */.config/autostart/flowerarch-session-apps.desktop || "$messages" != "$expected" ]]; then
                    printf '%s\n' "$messages" >&2
                    exit 1
                fi
            fi
            ;;
    esac
done < <(find "$profile" -type f -print0)
sh -n "$dotfiles/.config/uwsm/env"
sh -n "$dotfiles/.local/bin/flowerarch-epic-games-launcher"

python3 - "$profile" <<'PY'
import ast
import configparser
import json
from pathlib import Path
import re
import sys
import tomllib

try:
    import tinycss2
except ImportError:
    tinycss2 = None

root = Path(sys.argv[1])
manifest = tomllib.loads((root / "manifest.toml").read_text(encoding="utf-8"))
package_files = manifest["packages"]
package_sets = {}
for name in ("official", "optional", "aur"):
    relative = package_files[name]
    path = root / relative
    if not path.is_file() or path.is_symlink():
        sys.exit(f"Invalid package list path: {relative}")
    packages = []
    for line_number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        package = line.partition("#")[0].strip()
        if not package:
            continue
        if not re.fullmatch(r"[A-Za-z0-9@_+][A-Za-z0-9@._+-]*", package):
            sys.exit(f"{relative}:{line_number}: invalid package name: {package}")
        if package in packages:
            sys.exit(f"{relative}:{line_number}: duplicate package: {package}")
        packages.append(package)
    if not packages:
        sys.exit(f"Empty package list: {relative}")
    package_sets[name] = set(packages)
if package_sets["official"] & package_sets["optional"]:
    sys.exit("Packages must not be repeated between official.txt and optional.txt")
if package_sets["aur"] & (package_sets["official"] | package_sets["optional"]):
    sys.exit("AUR packages must not be repeated in repository package lists")

noctalia = manifest["noctalia_center_ink"]
renderer = manifest["workshop_renderer"]
if noctalia["ref"] != "v5.8.0" or not re.fullmatch(r"[0-9a-f]{40}", noctalia["commit"]):
    sys.exit("Noctalia must pin v5.8.0 to an exact Git commit")
if not re.fullmatch(r"[0-9a-f]{40}", renderer["commit"]):
    sys.exit("Workshop renderer must pin an exact Git commit")
if "has no recorded Git revision" not in renderer["provenance"]:
    sys.exit("Renderer provenance must disclose that the active build is unrecorded")
noctalia_build = (root / "scripts/build-noctalia.sh").read_text(encoding="utf-8")
renderer_build = (root / "scripts/build-workshop-renderer.sh").read_text(encoding="utf-8")
for expected in (noctalia["source"], f"source_ref={noctalia['ref']}",
                 f"source_commit={noctalia['commit']}", noctalia["patch"]):
    if expected not in noctalia_build:
        sys.exit(f"Noctalia build script does not match manifest pin: {expected}")
for expected in (renderer["source"], f"source_commit={renderer['commit']}"):
    if expected not in renderer_build:
        sys.exit(f"Renderer build script does not match manifest pin: {expected}")
if renderer["install_binary"] != ".local/opt/linux-wallpaperengine/linux-wallpaperengine":
    sys.exit("Renderer install path does not match the profile manager")

dotfiles = root / "dotfiles"
for path in root.rglob("*"):
    if path.is_symlink():
        sys.exit(f"Unexpected symlink: {path}")
    if not path.is_file():
        continue
    if path.suffix == ".toml":
        tomllib.loads(path.read_text(encoding="utf-8"))
    elif path.suffix == ".json":
        json.loads(path.read_text(encoding="utf-8"))
    elif path.suffix in {".ini", ".service", ".desktop"}:
        # systemd supports repeated directives, including OR-ed conditions.
        parser = configparser.ConfigParser(
            interpolation=None, delimiters=("=",), strict=path.suffix != ".service",
        )
        parser.read_string(path.read_text(encoding="utf-8"), source=str(path))
    elif path.suffix == ".py" or path.name == "flower-workshop-wallpaper":
        ast.parse(path.read_text(encoding="utf-8"), filename=str(path))
    elif path.suffix == ".css" and tinycss2:
        rules = tinycss2.parse_stylesheet(path.read_text(encoding="utf-8"))
        for rule in rules:
            if rule.type == "error":
                sys.exit(f"{path}:{rule.source_line}: {rule.message}")
            if rule.type == "qualified-rule":
                for declaration in tinycss2.parse_declaration_list(rule.content):
                    if declaration.type == "error":
                        sys.exit(f"{path}:{declaration.source_line}: {declaration.message}")

plugins = dotfiles / ".local/share/noctalia/plugins"
config = tomllib.loads((dotfiles / ".config/noctalia/config.toml").read_text(encoding="utf-8"))
installed = set()
entry_types = set()
for plugin in plugins.iterdir():
    manifest = tomllib.loads((plugin / "plugin.toml").read_text(encoding="utf-8"))
    installed.add(manifest["id"])
    for kind in ("widget", "panel"):
        for entry in manifest.get(kind, []):
            assert (plugin / entry["entry"]).is_file(), f"Missing {plugin.name} entry: {entry['entry']}"
            entry_types.add(f"{manifest['id']}:{entry['id']}")
assert set(config["plugins"]["enabled"]) == installed
for widget in config["widget"].values():
    widget_type = widget.get("type")
    if widget_type and widget_type.startswith("flowerarch/"):
        assert widget_type in entry_types, f"Unknown widget type: {widget_type}"
palette = config["theme"]["custom_palette"]
assert (dotfiles / ".config/noctalia/palettes" / f"{palette}.json").is_file()
PY

if command -v noctalia >/dev/null; then
    noctalia config validate "$dotfiles/.config/noctalia/config.toml"
    noctalia plugins lint "$dotfiles/.local/share/noctalia/plugins"
else
    printf 'Noctalia CLI unavailable; skipped native config and plugin lint.\n'
fi

for gtk in 3 4; do
    python3 - "$gtk" "$dotfiles/.config/gtk-$gtk.0/gtk.css" <<'PY'
import sys

version, path = sys.argv[1:]
try:
    import gi
    gi.require_version("Gtk", f"{version}.0")
except (ImportError, ValueError):
    print(f"GTK{version} introspection unavailable; skipped native CSS validation.")
    sys.exit(0)

from gi.repository import Gtk

if version == "4" and Gtk.get_minor_version() < 16:
    print("GTK4 is too old for theme custom properties; skipped native CSS validation.")
    sys.exit(0)

provider = Gtk.CssProvider()
errors = []
provider.connect("parsing-error", lambda _, section, error: errors.append(error.message))
provider.load_from_path(path)
if errors:
    sys.exit(f"{path}: {'; '.join(errors)}")
PY
done
printf 'Static profile validation passed.\n'
