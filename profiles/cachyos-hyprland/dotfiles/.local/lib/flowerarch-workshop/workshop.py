"""Steam Workshop catalog and the existing Hyprland wallpaper service."""

import argparse
from contextlib import contextmanager, suppress
from dataclasses import dataclass, field
from decimal import Decimal, InvalidOperation
import fcntl
import html
import json
import os
from pathlib import Path
import re
import select
import signal
import socket
import subprocess
import tempfile
import time

HOME = Path.home()
STEAM = Path(os.environ.get("FLOWER_WORKSHOP_STEAMAPPS", HOME / ".local/share/Steam/steamapps")).expanduser()
WORKSHOP = STEAM / "workshop/content/431960"
ASSETS = STEAM / "common/wallpaper_engine/assets"
RENDERER = Path(os.environ.get(
    "FLOWER_WORKSHOP_RENDERER", HOME / ".local/opt/linux-wallpaperengine/linux-wallpaperengine",
)).expanduser()
STATE = Path(os.environ.get("XDG_STATE_HOME", HOME / ".local/state")) / "flowerarch/workshop-wallpaper.json"
SERVICE = "flowerarch-workshop-wallpaper.service"
TYPES = {"scene": "Scene", "video": "Video", "web": "Web"}
SCALING = {"fill": "Fill", "fit": "Fit", "stretch": "Stretch", "default": "Original"}
DEFAULTS = {"fps": 30, "scaling": "fill", "monitor": "", "pause_fullscreen": True, "pause_gaming": True}
EVENTS = (b"workspacev2>>", b"activespecialv2>>", b"fullscreen>>", b"closewindow>>",
          b"movewindowv2>>", b"focusedmonv2>>", b"openwindow>>", b"changeworkspaceid>>")


@dataclass(frozen=True)
class Project:
    id: str
    directory: Path
    title: str
    kind: str
    publisher: str
    preview: Path | None
    metadata: dict = field(repr=False)

    @property
    def supported(self):
        return self.kind in TYPES

    @property
    def type_label(self):
        return TYPES.get(self.kind, "Preset" if "preset" in self.metadata else "Unsupported")


def get_project(item_id):
    if not isinstance(item_id, str) or not re.fullmatch(r"[0-9]+", item_id):
        raise ValueError("Invalid Workshop ID.")
    directory = WORKSHOP / item_id
    metadata = read_json(directory / "project.json")
    kind = str(metadata.get("type", "")).lower()
    title = " ".join(str(metadata.get("title") or item_id).split())
    publisher = next((metadata[key].strip() for key in ("publisher", "author")
                      if isinstance(metadata.get(key), str) and metadata[key].strip()), "")
    path = (directory / str(metadata.get("preview", ""))).resolve()
    preview = path if path.is_relative_to(directory.resolve()) and path.is_file() else None
    return Project(item_id, directory, title, kind, publisher, preview, metadata)


def catalog():
    projects = []
    for directory in WORKSHOP.iterdir():
        with suppress(OSError, ValueError):
            projects.append(get_project(directory.name))
    return sorted(projects, key=lambda project: (project.title.casefold(), project.id))


def plain(text):
    return " ".join(html.unescape(re.sub(r"<[^>]*>", " ", text)).split())


@dataclass
class Property:
    key: str
    kind: str
    fields: dict = field(default_factory=dict)
    choices: dict = field(default_factory=dict)
    raw_kind: str = ""

    @property
    def label(self):
        text = plain(self.fields.get("Text", "")) or self.key
        return "Scheme color" if text == "ui_browse_properties_scheme_color" else text

    @property
    def default(self):
        return self.fields.get("Value", "")

    def range(self):
        return tuple(Decimal(self.fields[key]) for key in ("Min", "Max", "Step"))

    @property
    def editable(self):
        if self.kind not in {"boolean", "slider", "combo", "color", "textinput"} or self.raw_kind == "usershortcut":
            return False
        try:
            self.validate(self.default)
        except (ValueError, InvalidOperation, KeyError):
            return False
        return True

    def validate(self, value):
        if not isinstance(value, str) or any(ord(char) < 32 for char in value) or len(value) > 1024:
            raise ValueError(f"Invalid value for {self.label}.")
        if self.kind == "boolean" and value in {"0", "1", "true", "false"}:
            return "1" if value in {"1", "true"} else "0"
        if self.kind == "slider":
            try:
                number = Decimal(value)
                lo, hi, step = self.range()
            except (InvalidOperation, KeyError) as exc:
                raise ValueError(f"Invalid range for {self.label}.") from exc
            if all(x.is_finite() for x in (number, lo, hi, step)) and lo <= number <= hi and step >= 0:
                if step and lo < number < hi and value != self.default:
                    number = min(hi, max(lo, lo + round((number - lo) / step) * step))
                return format(number, "f")
        if self.kind == "combo" and value in self.choices:
            return value
        if self.kind == "color":
            channels = [float(channel) for channel in value.replace(",", " ").split()]
            if len(channels) in (3, 4) and all(0 <= channel <= 1 for channel in channels):
                return " ".join(f"{channel:.6f}" for channel in (channels + [1])[:4])
        if self.kind == "textinput" and self.raw_kind != "usershortcut":
            return value
        raise ValueError(f"Invalid or unsupported value for {self.label}.")


def parse_properties(stdout, project):
    properties = []
    current = None
    general = project.metadata.get("general")
    raw = general.get("properties") if isinstance(general, dict) else None
    if not isinstance(raw, dict):
        raw = {}
    for line in stdout.splitlines():
        match = re.fullmatch(r"([^\s=][^=\r\n]*?) - (boolean|slider|combo|color|textinput|text|scene texture|file)", line)
        if match:
            key, kind = match.groups()
            spec = raw.get(key)
            current = Property(key, kind, raw_kind=spec.get("type", "") if isinstance(spec, dict) else "")
            properties.append(current)
        elif current and line.startswith("\t\t") and " = " in line:
            key, label = line.strip().split(" = ", 1)
            current.choices[key] = plain(label) or key
        elif current and line.startswith("\t") and ": " in line:
            key, value = line.strip("\t").split(": ", 1)
            current.fields[key] = value.rstrip()
        elif not line.strip():
            current = None
    # This build prints an empty placeholder for non-empty text defaults.
    for prop in properties:
        spec = raw.get(prop.key)
        value = spec.get("value") if isinstance(spec, dict) else None
        if prop.kind == "textinput" and not prop.default and isinstance(value, str):
            prop.fields["Value"] = value
    return properties


def terminate(process):
    if not process:
        return
    with suppress(ProcessLookupError):
        os.killpg(process.pid, signal.SIGCONT)
        os.killpg(process.pid, signal.SIGTERM)
    try:
        process.wait(timeout=3)
    except subprocess.TimeoutExpired:
        with suppress(ProcessLookupError):
            os.killpg(process.pid, signal.SIGKILL)
        process.wait()


def discover(project):
    if not project.supported:
        return []
    with subprocess.Popen(
        [str(RENDERER), "--assets-dir", str(ASSETS), "--list-properties", str(project.directory)],
        cwd=RENDERER.parent, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
        text=True, errors="replace", start_new_session=True,
    ) as proc:
        try:
            stdout, _ = proc.communicate(timeout=7)
        finally:
            terminate(proc)
        if proc.returncode:
            raise RuntimeError("The renderer could not read this wallpaper's properties.")
    return parse_properties(stdout, project)


def validate_properties(project, values, schema=None):
    if not values:
        return {}
    available = {prop.key: prop for prop in (discover(project) if schema is None else schema) if prop.editable}
    validated = {}
    for key, value in values.items():
        if key not in available:
            raise ValueError(f"The renderer no longer supports {key!r} for this wallpaper.")
        try:
            validated[key] = available[key].validate(value)
        except (InvalidOperation, KeyError) as exc:
            raise ValueError(f"Invalid value for {key!r}.") from exc
    return validated


def read_json(path):
    value = json.loads(path.read_text(encoding="utf-8-sig"))
    if not isinstance(value, dict):
        raise ValueError(f"Invalid format: {path.name}")
    return value


def read_selection():
    try:
        return read_json(STATE)
    except FileNotFoundError:
        return {}


def atomic_json(path, value):
    path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    temp = None
    try:
        with tempfile.NamedTemporaryFile(mode="w", dir=path.parent, delete=False, encoding="utf-8") as file:
            temp = Path(file.name)
            json.dump(value, file, ensure_ascii=False, indent=2)
            file.write("\n")
            file.flush()
            os.fsync(file.fileno())
        os.replace(temp, path)
        fd = os.open(path.parent, os.O_RDONLY | os.O_DIRECTORY)
        try:
            os.fsync(fd)
        finally:
            os.close(fd)
    finally:
        if temp:
            temp.unlink(missing_ok=True)


def runtime_dir():
    return Path(os.environ["XDG_RUNTIME_DIR"]) / "flowerarch-workshop"


@contextmanager
def apply_lock():
    directory = runtime_dir()
    directory.mkdir(mode=0o700, exist_ok=True)
    with (directory / "lock").open("a") as file:
        fcntl.flock(file, fcntl.LOCK_EX)
        stage = directory / "pending.json"
        stage.unlink(missing_ok=True)
        try:
            yield stage
        finally:
            stage.unlink(missing_ok=True)


def take_pending():
    if not os.environ.get("NOTIFY_SOCKET"):
        return None
    directory = runtime_dir()
    stage = directory / "pending.json"
    if not stage.is_file():
        return None
    with (directory / "lock").open("a") as file:
        try:
            fcntl.flock(file, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            # The Apply caller holds the lock while waiting for service startup.
            try:
                return read_json(stage)
            finally:
                stage.unlink(missing_ok=True)
        # An interrupted Apply must not make an abandoned draft live at login.
        stage.unlink(missing_ok=True)
    return None


def hypr_json(command):
    return json.loads(subprocess.check_output(["hyprctl", "-j", command], timeout=2))


def renderer_running():
    try:
        return any(surface.get("namespace") == "linux-wallpaperengine"
                   for display in hypr_json("layers").values()
                   for layer in display.get("levels", {}).values() for surface in layer)
    except (OSError, subprocess.SubprocessError, ValueError):
        return False


def renderer_options(selection):
    saved = selection.get("renderer", {})
    if not isinstance(saved, dict):
        raise ValueError("Invalid renderer options.")
    options = DEFAULTS | saved
    if (type(options["fps"]) is not int or not 1 <= options["fps"] <= 120
            or not isinstance(options["scaling"], str) or options["scaling"] not in SCALING
            or not isinstance(options["monitor"], str)
            or any(type(options[key]) is not bool for key in ("pause_fullscreen", "pause_gaming"))):
        raise ValueError("Invalid renderer options.")
    return {key: options[key] for key in DEFAULTS}


def output_names(options, timeout=0):
    deadline = time.monotonic() + timeout
    while True:
        try:
            outputs = [monitor["name"] for monitor in hypr_json("monitors")]
        except (OSError, subprocess.SubprocessError, ValueError):
            outputs = []
        if outputs and not options["monitor"]:
            return outputs
        if options["monitor"] in outputs:
            return [options["monitor"]]
        if time.monotonic() >= deadline:
            raise RuntimeError("The selected Hyprland outputs are unavailable.")
        time.sleep(0.25)


def should_pause(options):
    if not (options["pause_fullscreen"] or options["pause_gaming"]):
        return False
    visible = {
        area["name"]
        for display in hypr_json("monitors")
        for area in (display["activeWorkspace"], display["specialWorkspace"])
        if area["name"]
    }
    return any(
        client["mapped"] and not client["hidden"] and client["workspace"]["name"] in visible
        and ((options["pause_fullscreen"] and client["fullscreen"] >= 2)
             or (options["pause_gaming"] and any(tag.startswith("flowerarch-game-slot-") for tag in client["tags"])))
        for client in hypr_json("clients")
    )


def command_for(project, options, properties):
    default_decoder = "nvdec-copy" if project.kind == "video" and Path("/dev/nvidia0").exists() else "auto"
    decoder = os.environ.get("FLOWER_WORKSHOP_HWDEC", default_decoder)
    command = [str(RENDERER), "--assets-dir", str(ASSETS), "--fps", str(options["fps"]),
               "--disable-mouse", "--disable-parallax", "--silent", "--hwdec", decoder,
               "--no-fullscreen-pause"]
    for key, value in properties.items():
        command += ["--set-property", f"{key}={value}"]
    return command


def notify_ready():
    address = os.environ.get("NOTIFY_SOCKET")
    if address:
        with socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM) as notify:
            notify.sendto(b"READY=1", "\0" + address[1:] if address.startswith("@") else address)


def wait_first_frame(proc, marker, outputs):
    deadline = time.monotonic() + 10
    while time.monotonic() < deadline and proc.poll() is None:
        if marker.exists() and marker.stat().st_size > 0:
            layers = hypr_json("layers")
            if all(any(surface.get("pid") == proc.pid and surface.get("namespace") == "linux-wallpaperengine"
                       and surface["w"] > 0 and surface["h"] > 0
                       for layer in layers.get(output, {}).get("levels", {}).values() for surface in layer)
                   for output in outputs):
                return
        time.sleep(0.15)
    raise RuntimeError("The renderer did not produce a valid frame on the requested outputs.")


def show(selection, commit=False):
    project = get_project(selection["id"])
    if not project.supported:
        raise ValueError("This item cannot run as a wallpaper on Linux.")
    options = renderer_options(selection)
    properties = validate_properties(project, selection.get("wallpapers", {}).get(project.id, {}))
    outputs = output_names(options, timeout=8 if not commit else 0)
    command = command_for(project, options, properties) + ["--layer", "bottom"]
    for output in outputs:
        command += ["--screen-root", output, "--bg", str(project.directory), "--scaling", options["scaling"]]
    socket_path = Path(os.environ["XDG_RUNTIME_DIR"]) / "hypr" / os.environ["HYPRLAND_INSTANCE_SIGNATURE"] / ".socket2.sock"
    with socket.socket(socket.AF_UNIX) as events, tempfile.TemporaryDirectory(
        dir=os.environ["XDG_RUNTIME_DIR"], prefix="flower-frame-"
    ) as scratch:
        events.connect(str(socket_path))
        marker = Path(scratch) / "ready.png"
        proc = subprocess.Popen(command + ["--screenshot", str(marker)], cwd=RENDERER.parent, start_new_session=True)
        try:
            wait_first_frame(proc, marker, outputs)
            marker.unlink(missing_ok=True)
            if commit:
                atomic_json(STATE, selection)
            notify_ready()
            paused, refresh, pending = False, True, b""
            next_refresh = 0
            while proc.poll() is None:
                now = time.monotonic()
                if refresh or now >= next_refresh:
                    # A game tag can change after its move event; a periodic
                    # refresh also recovers from transient IPC errors.
                    try:
                        pause = should_pause(options)
                    except (OSError, subprocess.SubprocessError, ValueError):
                        pause = paused
                    if pause != paused:
                        os.killpg(proc.pid, signal.SIGSTOP if pause else signal.SIGCONT)
                        paused = pause
                        print("Wallpaper paused" if paused else "Wallpaper resumed", flush=True)
                    refresh = False
                    next_refresh = now + 1
                if not select.select([events], [], [], 1)[0]:
                    continue
                data = events.recv(8192)
                if not data:
                    return
                *rest, pending = (pending + data).split(b"\n")
                refresh = any(line.startswith(EVENTS) for line in rest)
            raise RuntimeError(f"The renderer exited with status {proc.returncode}.")
        finally:
            terminate(proc)


def service(action, unit=SERVICE):
    call = subprocess.run(["systemctl", "--user", action, unit], text=True, capture_output=True)
    if call.returncode:
        raise RuntimeError(call.stderr.strip() or f"Could not {action} the wallpaper service.")


def apply(project, options, values, unit=SERVICE):
    with apply_lock() as stage:
        previous = read_selection()
        existed = STATE.exists()
        candidate = previous.copy()
        if project:
            if not project.supported:
                raise ValueError("This item cannot run as a wallpaper on Linux.")
            options = renderer_options({"renderer": options})
            output_names(options)
            values = validate_properties(project, values)
            candidate.update(id=project.id, enabled=True, renderer=options,
                             wallpapers=previous.get("wallpapers", {}) | {project.id: values})
        else:
            candidate["enabled"] = False

        if candidate == previous:
            if candidate.get("enabled"):
                service("start", unit)
            return candidate

        try:
            if project:
                atomic_json(stage, candidate)
                service("restart", unit)
                if read_selection() != candidate:
                    raise RuntimeError("The service did not confirm the new wallpaper.")
            else:
                service("stop", unit)
                atomic_json(STATE, candidate)
        except (OSError, RuntimeError, ValueError) as error:
            stage.unlink(missing_ok=True)
            if read_selection() != previous:
                if existed:
                    atomic_json(STATE, previous)
                else:
                    STATE.unlink(missing_ok=True)
            try:
                service("restart" if previous.get("enabled") else "stop", unit)
            except RuntimeError as rollback:
                raise RuntimeError(f"Could not apply the wallpaper or restart the previous one: {rollback}") from error
            raise RuntimeError(f"Could not apply the wallpaper. The previous selection was kept.\n{error}") from error
        return candidate


def start_preview(project, options, values, schema=None):
    if not project.supported:
        raise ValueError("This item does not support windowed preview.")
    values = validate_properties(project, values, schema)
    arguments = command_for(project, options, values)
    return subprocess.Popen(arguments + ["--window", "0x0x640x360", "--scaling", options["scaling"],
                                        str(project.directory)], cwd=RENDERER.parent, start_new_session=True,
                            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def stop(_signal, _frame):
    raise SystemExit(0)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("pick", "set", "preview", "static", "restore"), nargs="?", default="pick")
    parser.add_argument("id", nargs="?")
    args = parser.parse_args()
    if args.action in ("set", "preview") and not args.id:
        parser.error("a Workshop ID is required")
    if args.action == "restore":
        signal.signal(signal.SIGTERM, stop)
        draft = take_pending()
        selection = draft if draft is not None else read_selection()
        if selection.get("enabled"):
            show(selection, commit=draft is not None)
        else:
            notify_ready()
    elif args.action == "preview":
        signal.signal(signal.SIGTERM, stop)
        project = get_project(args.id)
        saved = read_selection()
        preview = start_preview(project, renderer_options(saved), saved.get("wallpapers", {}).get(project.id, {}))
        try:
            if preview.wait():
                raise RuntimeError("The renderer could not open a windowed preview.")
        finally:
            terminate(preview)
    elif args.action == "set":
        saved = read_selection()
        apply(get_project(args.id), renderer_options(saved), saved.get("wallpapers", {}).get(args.id, {}))
    elif args.action == "static":
        apply(None, {}, {})
        subprocess.run(["noctalia", "msg", "panel-open", "wallpaper"], check=True)
    else:
        from manager import launch
        launch()
