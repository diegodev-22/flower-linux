"""Read-only Workshop artwork and a small, source-validated thumbnail cache."""

from contextlib import suppress
import ctypes
from dataclasses import dataclass
from functools import lru_cache
import hashlib
from html.parser import HTMLParser
import json
import os
from pathlib import Path
import re
import struct
import subprocess
import tempfile
from urllib.parse import unquote, urlsplit

import gi
gi.require_version("GdkPixbuf", "2.0")
from gi.repository import GdkPixbuf, Gio, GLib


IMAGES = {".png", ".jpg", ".jpeg", ".webp", ".bmp", ".gif", ".avif"}
VIDEOS = {".mp4", ".webm", ".mkv", ".mov", ".m4v"}
# Keep some room to crop wide or tall art into a 72×46 card at 2× scale.
THUMBNAIL = (256, 256)
PREVIEW = (2560, 1600)
CACHE_VERSION = 4
CACHE_OPTION = "tEXt::WorkshopArtwork"
MAX_PIXELS = 48_000_000
MAX_BYTES = 128 * 1024**2
READ_ERRORS = (OSError, ValueError, TypeError, KeyError, AttributeError, struct.error, GLib.Error,
               subprocess.SubprocessError)


@dataclass
class Artwork:
    pixbuf: GdkPixbuf.Pixbuf
    kind: str
    width: int
    height: int


def image_bounds(width, height, frame_width, frame_height, scale_factor, *, cover):
    if cover:
        scale = max(frame_width / width, frame_height / height)
    else:
        scale = min(frame_width / width, frame_height / height, 1 / scale_factor)
    width, height = width * scale, height * scale
    return (frame_width - width) / 2, (frame_height - height) / 2, width, height


def local_file(root, reference, relative_to=None):
    if not isinstance(reference, str) or not reference.strip():
        return None
    url = urlsplit(reference.strip())
    if url.scheme or url.netloc:
        return None
    name = unquote(url.path)
    base = root if name.startswith("/") or relative_to is None else relative_to
    path = (base / name.lstrip("/")).resolve()
    return path if path.is_relative_to(root) and path.is_file() else None


class WebArtwork(HTMLParser):
    """Recognize explicitly referenced background media without running the page."""

    def __init__(self):
        super().__init__()
        self.in_video = False
        self.media = []
        self.stylesheets = []

    def handle_starttag(self, tag, attrs):
        attributes = dict(attrs)
        if tag == "video":
            self.in_video = True
            self.media.extend((attributes.get("src"), attributes.get("poster")))
        elif tag == "source" and self.in_video:
            self.media.append(attributes.get("src"))
        elif tag == "link" and "stylesheet" in (attributes.get("rel") or "").lower().split():
            self.stylesheets.append(attributes.get("href"))
        elif tag == "img" and any(
            marker in {"bg", "background", "wallpaper"}
            for key in ("class", "id") for marker in (attributes.get(key) or "").lower().split()
        ):
            self.media.append(attributes.get("src"))

    def handle_endtag(self, tag):
        if tag == "video":
            self.in_video = False


def read_text(path):
    with path.open("rb") as source:
        return source.read(1024**2).decode("utf-8-sig", errors="replace")


def web_sources(root, entry):
    html = read_text(entry)
    parser = WebArtwork()
    parser.feed(html)
    paths = {entry}
    media = {local_file(root, path, entry.parent) for path in parser.media}
    styles = [(entry, html)]
    for reference in parser.stylesheets:
        path = local_file(root, reference, entry.parent)
        if path:
            paths.add(path)
            styles.append((path, read_text(path)))
    for style, text in styles:
        for selector, declarations in re.findall(r"([^{}]+)\{([^{}]*)\}", text):
            if not set(re.split(r"[\s,]+", selector.strip())) & {"body", "html", "#background", ".background"}:
                continue
            for declaration in re.findall(r"(?:^|;)\s*background(?:-image)?\s*:\s*([^;]+)", declarations, re.I):
                for reference in re.findall(r"""url\(\s*["']?([^"')]+)["']?\s*\)""", declaration, re.I):
                    media.add(local_file(root, reference, style.parent))
    return sorted(path for path in media if path and path.suffix.lower() in IMAGES | VIDEOS), paths


def sources(project):
    root = project.directory.resolve()
    name = project.metadata.get("file")
    entry = local_file(root, name)
    paths = {root / "project.json"}
    if project.preview:
        paths.add(project.preview)
    if project.kind == "scene":
        package_name = str(Path(name).with_suffix(".pkg")) if isinstance(name, str) and name else "scene.pkg"
        package = local_file(root, package_name) or local_file(root, "scene.pkg")
        primary = [path for path in (package, entry) if path]
    elif project.kind == "web" and entry:
        primary, web_dependencies = web_sources(root, entry)
        paths.update(web_dependencies)
    else:
        primary = [entry] if entry else []
    paths.update(primary)
    return primary, paths


def source_stamp(paths):
    items = []
    for path in sorted(paths):
        with suppress(OSError):
            stat = path.stat()
            items.append((str(path), stat.st_size, stat.st_mtime_ns, stat.st_ctime_ns))
    return hashlib.blake2s(repr((CACHE_VERSION, THUMBNAIL, items)).encode(), digest_size=16).hexdigest()


class ScenePackage:
    """Index a PKGV package without unpacking or interpreting its scripts."""

    def __init__(self, stream):
        self.stream = stream
        size = os.fstat(stream.fileno()).st_size
        if not self.string().startswith(b"PKGV"):
            raise ValueError("Unsupported scene package")
        count = self.number()
        if count > 30_000:
            raise ValueError("Too many scene package entries")
        self.index = {self.string().decode(): (self.number(), self.number()) for _ in range(count)}
        self.data_offset = stream.tell()
        if any(offset + length > size - self.data_offset for offset, length in self.index.values()):
            raise ValueError("Invalid scene package offsets")

    def number(self):
        return struct.unpack("<I", self.stream.read(4))[0]

    def string(self):
        size = self.number()
        if not 0 < size <= 4096:
            raise ValueError("Invalid scene package string")
        return self.stream.read(size)

    def read(self, name, limit=MAX_BYTES, prefix=False):
        offset, length = self.index[name]
        if not prefix and length > limit:
            raise ValueError("Scene asset is too large")
        self.stream.seek(self.data_offset + offset)
        return self.stream.read(min(length, limit))

    def document(self, name):
        return json.loads(self.read(name, 16 * 1024**2))


def vector(value, default):
    if isinstance(value, dict):
        value = value.get("value")
    return tuple(map(float, value.split())) if isinstance(value, str) else default


def scene_layers(document, names, scene_name, header):
    scene = document(scene_name)
    projection = scene.get("general", {}).get("orthogonalprojection") or {}
    canvas = (float(projection.get("width") or 0), float(projection.get("height") or 0))
    layers = {}
    for layer in scene.get("objects", []):
        with suppress(*READ_ERRORS, IndexError):
            visibility = layer.get("visible", True)
            if not layer.get("image") or (visibility.get("value", True) if isinstance(visibility, dict) else visibility) is False:
                continue
            model = document(layer["image"])
            if model.get("solidlayer") or model.get("passthrough") or model.get("cropoffset"):
                continue
            material = document(model["material"])
            textures = material["passes"][0].get("textures", [])
            if not textures or not isinstance(textures[0], str):
                continue
            name = f"materials/{textures[0]}.tex"
            if name not in names or f"{name}-json" in names:
                continue
            form, flags, width, height = tex_info(header(name))
            if flags & (4 | 64) or not valid_size(width, height) or form not in (0, 4, 6, 7, 12):
                continue
            w, h = vector(layer.get("size"), (width, height))[:2]
            sx, sy = vector(layer.get("scale"), (1, 1))[:2]
            x, y = vector(layer.get("origin"), (-1, -1))[:2]
            cw, ch = canvas
            covers = (cw > 0 and ch > 0 and w * abs(sx) >= cw * .85 and h * abs(sy) >= ch * .85
                      and abs(x - cw / 2) <= cw * .15 and abs(y - ch / 2) <= ch * .15)
            named = bool(re.fullmatch(r"(?:main )?(?:background|backdrop|wallpaper|fondo|背景)",
                                      str(layer.get("name", "")).strip(), re.I))
            if covers or (named and w * abs(sx) >= cw * .65 and h * abs(sy) >= ch * .65):
                layers[name] = (width * height, w * abs(sx) * h * abs(sy))
    return sorted(layers, key=layers.get, reverse=True)


def valid_size(width, height):
    return 0 < width and 0 < height and width * height <= MAX_PIXELS


def tex_info(data):
    if not data.startswith(b"TEXV0005\0TEXI0001\0"):
        raise ValueError("Unsupported texture")
    form, flags, _pad_w, _pad_h, width, height = struct.unpack_from("<6I", data, 18)
    return form, flags, width, height


@lru_cache(maxsize=1)
def lz4_decoder():
    decode = ctypes.CDLL("liblz4.so.1").LZ4_decompress_safe
    decode.argtypes = (ctypes.c_char_p, ctypes.c_void_p, ctypes.c_int, ctypes.c_int)
    decode.restype = ctypes.c_int
    return decode


def video_image(arguments, payload=None):
    result = subprocess.run(
        ["ffmpeg", "-nostdin", "-v", "error", "-protocol_whitelist", "file,pipe",
         "-threads", "1", *arguments, "-map", "0:v:0", "-frames:v", "1", "-threads", "1",
         "-f", "image2pipe", "-c:v", "png", "pipe:1"],
        input=payload, capture_output=True, check=True, timeout=8,
    )
    return pixbuf_from_bytes(result.stdout)


def pixbuf_from_bytes(data):
    loader = Gio.MemoryInputStream.new_from_bytes(GLib.Bytes.new(data))
    return GdkPixbuf.Pixbuf.new_from_stream(loader, None)


def dds_header(form, width, height, length):
    tag = {4: b"DXT5", 6: b"DXT3", 7: b"DXT1", 12: b"DX10"}[form]
    fields = [124, 0x81007, height, width, length, 0, 0, *([0] * 11), 32, 4]
    header = b"DDS " + struct.pack("<20I4s10I", *fields, tag, *([0] * 5), 0x1000, *([0] * 4))
    return header + (struct.pack("<5I", 98, 3, 0, 1, 0) if form == 12 else b"")


def decode_texture(data, bounds):
    form, flags, width, height = tex_info(data)
    container = data[46:55]
    if flags & (4 | 64) or container not in (b"TEXB0001\0", b"TEXB0002\0", b"TEXB0003\0", b"TEXB0004\0"):
        raise ValueError("Animated or unsupported texture")
    images, = struct.unpack_from("<I", data, 55)
    position = 59
    if images != 1:
        raise ValueError("Texture has multiple images")
    if container in (b"TEXB0003\0", b"TEXB0004\0"):
        position += 4
    video = False
    if container == b"TEXB0004\0":
        video = struct.unpack_from("<I", data, position)[0] == 1
        position += 4
    levels, = struct.unpack_from("<I", data, position)
    position += 4
    if video:
        # Video mip headers include editor metadata before their geometry.
        position = data.index(b"\0", position + 8, min(len(data), position + 64 * 1024)) + 5
    mip_w, mip_h = struct.unpack_from("<2I", data, position)
    position += 8
    if not levels or not valid_size(mip_w, mip_h):
        raise ValueError("Invalid texture dimensions")
    compressed = decoded_size = 0
    if container != b"TEXB0001\0":
        compressed, decoded_size = struct.unpack_from("<2I", data, position)
        position += 8
    length, = struct.unpack_from("<I", data, position)
    payload = data[position + 4:position + 4 + length]
    if not length or len(payload) != length or (compressed and not 0 < decoded_size <= MAX_BYTES):
        raise ValueError("Invalid texture data")
    if compressed == 1:
        output = ctypes.create_string_buffer(decoded_size)
        if lz4_decoder()(payload, output, length, decoded_size) != decoded_size:
            raise ValueError("Invalid LZ4 texture")
        payload = output.raw
    elif compressed:
        raise ValueError("Unsupported texture compression")

    if payload[4:8] == b"ftyp":
        with tempfile.NamedTemporaryFile(suffix=".mp4") as media:
            media.write(payload)
            media.flush()
            art = video_frame(Path(media.name), bounds)
            art.kind = "scene-video"
            return art
    if payload.startswith((b"\xff\xd8", b"\x89PNG", b"RIFF", b"GIF8", b"BM")):
        picture = pixbuf_from_bytes(payload)
    elif form == 0 and len(payload) == mip_w * mip_h * 4:
        picture = GdkPixbuf.Pixbuf.new_from_bytes(GLib.Bytes.new(payload), GdkPixbuf.Colorspace.RGB,
                                                  True, 8, mip_w, mip_h, mip_w * 4)
    else:
        block_size = {4: 16, 6: 16, 7: 8, 12: 16}.get(form)
        if not block_size or len(payload) != ((mip_w + 3) // 4) * ((mip_h + 3) // 4) * block_size:
            raise ValueError("Unsupported texture pixels")
        dds = dds_header(form, mip_w, mip_h, len(payload)) + payload
        picture = video_image(["-f", "image2pipe", "-frame_size", str(len(dds)), "-c:v", "dds", "-i", "pipe:0"], dds)
    if (0 < width <= picture.get_width() and 0 < height <= picture.get_height()
            and (width, height) != (picture.get_width(), picture.get_height())):
        # Remove unused texture padding only; the header gives the authored image dimensions.
        picture = picture.new_subpixbuf(0, 0, width, height)
    return Artwork(picture, "scene", picture.get_width(), picture.get_height())


def usable_layer(art):
    sample = art.pixbuf.scale_simple(24, 24, GdkPixbuf.InterpType.HYPER)
    data, stride, channels = sample.get_pixels(), sample.get_rowstride(), sample.get_n_channels()
    pixels = [data[row * stride + column * channels:row * stride + column * channels + channels]
              for row in range(24) for column in range(24)]
    opaque = [pixel for pixel in pixels if channels == 3 or pixel[3] >= 224]
    if len(opaque) < len(pixels) * .8:
        return False
    # Flat fill layers and mostly transparent masks are not representative artwork.
    return any(max(pixel[channel] for pixel in opaque) - min(pixel[channel] for pixel in opaque) > 9
               for channel in range(3))


def scene_image(path, entry, bounds):
    if path.suffix.lower() == ".pkg":
        with path.open("rb") as stream:
            package = ScenePackage(stream)
            layers = scene_layers(package.document, package.index, entry,
                                  lambda name: package.read(name, 46, prefix=True))
            for name in layers:
                with suppress(*READ_ERRORS):
                    art = decode_texture(package.read(name), bounds)
                    if usable_layer(art):
                        return art
    else:
        root = path.parent.resolve()

        def asset(name):
            found = local_file(root, name)
            if not found:
                raise ValueError("Missing scene asset")
            return found

        def document(name):
            return json.loads(read_text(asset(name)))

        def header(name):
            with asset(name).open("rb") as stream:
                return stream.read(46)

        class LooseFiles:
            def __contains__(self, name):
                return bool(local_file(root, name))

        for name in scene_layers(document, LooseFiles(), path.name, header):
            with suppress(*READ_ERRORS):
                texture = asset(name)
                if texture.stat().st_size <= MAX_BYTES:
                    art = decode_texture(texture.read_bytes(), bounds)
                    if usable_layer(art):
                        return art
    return None


def file_image(path):
    _format, width, height = GdkPixbuf.Pixbuf.get_file_info(str(path))
    if not valid_size(width, height):
        raise ValueError("Invalid image dimensions")
    return GdkPixbuf.Pixbuf.new_from_file(str(path)).apply_embedded_orientation()


def video_frame(path, bounds):
    container = "matroska" if path.suffix.lower() in {".webm", ".mkv"} else "mov"
    probe = subprocess.run(
        ["ffprobe", "-v", "error", "-protocol_whitelist", "file,pipe", "-f", container, "-select_streams", "v:0",
         "-show_entries", "stream=width,height,sample_aspect_ratio,duration:stream_side_data=rotation:format=duration",
         "-of", "json", str(path)],
        capture_output=True, check=True, timeout=4,
    )
    info = json.loads(probe.stdout)
    video = info["streams"][0]
    width, height = video["width"], video["height"]
    if not valid_size(width, height):
        raise ValueError("Invalid video dimensions")
    duration = 0
    with suppress(TypeError, ValueError):
        duration = float(video.get("duration") or info.get("format", {}).get("duration", 0))
    seek = min(2, max(0, duration * 0.15))
    with suppress(ValueError, ZeroDivisionError):
        n, d = map(int, (video.get("sample_aspect_ratio") or "1:1").split(":"))
        ratio = n / d if n else 1
        width, height = max(1, round(width * min(1, ratio))), max(1, round(height / max(1, ratio)))
    if any(abs(int(side.get("rotation", 0))) % 180 == 90 for side in video.get("side_data_list", [])):
        width, height = height, width
    target_w, target_h = min(bounds[0], width), min(bounds[1], height)
    arguments = ["-f", container, "-i", str(path), "-vf", f"scale={target_w}:{target_h}:"
                 "force_original_aspect_ratio=decrease:reset_sar=1:flags=lanczos"]
    if seek:
        with suppress(*READ_ERRORS):
            return Artwork(video_image(["-ss", str(seek), *arguments]), "video", width, height)
    return Artwork(video_image(arguments), "video", width, height)


def original_art(project, primary, bounds):
    best = None
    for path in primary:
        with suppress(*READ_ERRORS, IndexError):
            if path.suffix.lower() in VIDEOS:
                candidate = video_frame(path, bounds)
            elif project.kind == "scene" and path.suffix.lower() in {".pkg", ".json"}:
                entry = project.metadata.get("file") or "scene.json"
                candidate = scene_image(path, entry, bounds)
                if candidate is None:
                    continue
            elif path.suffix.lower() in IMAGES and path != project.preview:
                picture = file_image(path)
                candidate = Artwork(picture, "image", picture.get_width(), picture.get_height())
            else:
                continue
            if best is None or candidate.width * candidate.height > best.width * best.height:
                best = candidate
    if best is None and project.preview:
        with suppress(*READ_ERRORS):
            picture = file_image(project.preview)
            best = Artwork(picture, "listing", picture.get_width(), picture.get_height())
    return best


def cache_directory():
    return Path(os.environ.get("XDG_CACHE_HOME") or Path.home() / ".cache") / "flowerarch-workshop" / "thumbnails"


def load(project, *, preview=False):
    """Decode off the GTK thread. Only small derived images are cached on disk."""
    try:
        primary, paths = sources(project)
    except READ_ERRORS:
        primary, paths = [], {project.directory / "project.json"}
        if project.preview:
            paths.add(project.preview)
    path = cache_directory() / f"{project.id}.png"
    stamp = source_stamp(paths)
    # Unpacked scenes may have independently changing files referenced by their JSON.
    cacheable = not preview and not (project.kind == "scene" and any(p.suffix == ".json" for p in primary))
    if cacheable:
        with suppress(*READ_ERRORS):
            cached = file_image(path)
            key, kind, width, height = json.loads(cached.get_option(CACHE_OPTION) or "null")
            if (key == stamp and kind in {"scene", "scene-video", "video", "image", "listing"}
                    and type(width) is int and type(height) is int and valid_size(width, height)):
                return Artwork(cached, kind, width, height)
    bounds = PREVIEW if preview else THUMBNAIL
    art = original_art(project, primary, bounds)
    if art is None:
        return None
    width, height = art.pixbuf.get_width(), art.pixbuf.get_height()
    factor = min(bounds[0] / width, bounds[1] / height, 1)
    if factor < 1:
        art.pixbuf = art.pixbuf.scale_simple(max(1, round(width * factor)), max(1, round(height * factor)),
                                             GdkPixbuf.InterpType.HYPER)
    if cacheable and stamp == source_stamp(paths):
        with suppress(*READ_ERRORS):
            path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
            fd, name = tempfile.mkstemp(dir=path.parent, suffix=".png")
            os.close(fd)
            try:
                art.pixbuf.savev(name, "png", [CACHE_OPTION], [json.dumps([stamp, art.kind, art.width, art.height])])
                # Keep one cache entry per item, and never expose a partly written PNG.
                os.replace(name, path)
            finally:
                Path(name).unlink(missing_ok=True)
    return art
