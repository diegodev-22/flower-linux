#!/usr/bin/env bash
set -euo pipefail

profile=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
exec python3 - "$profile/dotfiles" "$@" <<'PY'
import argparse
import os
from pathlib import Path
import shutil
import stat
import tempfile
import time

parser = argparse.ArgumentParser(description="Plan or install the Flower Linux user profile")
parser.add_argument("source", type=Path, help=argparse.SUPPRESS)
mode = parser.add_mutually_exclusive_group()
mode.add_argument("--dry-run", action="store_true", help="show the plan without writing (default)")
mode.add_argument("--apply", action="store_true", help="back up existing files and apply the plan")
parser.add_argument("--home", type=Path, help="existing destination home (default: current user's home)")
args = parser.parse_args()


def safe_path(root, relative):
    path = root
    for part in relative.parts:
        path /= part
        if path.is_symlink():
            raise ValueError(f"refusing symlink: {path}")
        if path != root / relative and path.exists() and not path.is_dir():
            raise ValueError(f"not a directory: {path}")
    return path


def replace(source, destination, permissions):
    destination.parent.mkdir(parents=True, exist_ok=True)
    fd, temporary = tempfile.mkstemp(prefix=".flower-linux-", dir=destination.parent)
    try:
        with os.fdopen(fd, "wb") as handle, source.open("rb") as content:
            shutil.copyfileobj(content, handle)
            os.fchmod(handle.fileno(), permissions)
        os.replace(temporary, destination)
    finally:
        Path(temporary).unlink(missing_ok=True)


backup = None
try:
    if args.apply and os.geteuid() == 0:
        raise ValueError("run the profile installer as your desktop user, without sudo")

    home = (args.home or Path.home()).expanduser().resolve(strict=True)
    if not home.is_dir() or home == Path("/"):
        raise ValueError(f"invalid destination home: {home}")
    source_root = args.source.resolve(strict=True)
    if any(source_root.is_relative_to(home / name) for name in (".config", ".local")):
        raise ValueError("keep the profile checkout outside live configuration directories")

    plan = []
    for source in sorted(source_root.rglob("*")):
        relative = source.relative_to(source_root)
        if source.is_symlink():
            raise ValueError(f"refusing source symlink: {relative}")
        if source.is_dir():
            continue
        if not source.is_file() or relative.parts[0] not in {".config", ".local"}:
            raise ValueError(f"unexpected profile file: {relative}")
        destination = safe_path(home, relative)
        exists = destination.exists()
        if exists and not destination.is_file():
            raise ValueError(f"not a regular file: {destination}")
        permissions = 0o755 if relative.parts[:2] == (".local", "bin") else 0o644
        if exists and stat.S_IMODE(destination.stat().st_mode) == permissions:
            if destination.read_bytes() == source.read_bytes():
                continue
        plan.append((source, relative, permissions, exists))
        print(f"{'REPLACE' if exists else 'CREATE ':7} {destination}")

    if not plan:
        print("Already up to date.")
    elif not args.apply:
        print(f"Dry run: {len(plan)} change(s). Run with --apply to install.")
    else:
        state = safe_path(home, Path(".local/state/flower-linux/backups"))
        state.mkdir(parents=True, exist_ok=True)
        backup = Path(tempfile.mkdtemp(prefix=time.strftime("%Y%m%d-%H%M%S-"), dir=state))
        print(f"Backup and change lists: {backup}", flush=True)
        for _, relative, _, exists in plan:
            if exists:
                saved = backup / "files" / relative
                saved.parent.mkdir(parents=True, exist_ok=True)
                shutil.copy2(safe_path(home, relative), saved)
        for existed, name in ((True, "replaced.txt"), (False, "created.txt")):
            (backup / name).write_text(
                "".join(f"{relative}\n" for _, relative, _, exists in plan if exists == existed),
                encoding="utf-8",
            )
        for source, relative, permissions, existed in plan:
            destination = safe_path(home, relative)
            if destination.exists() != existed or (existed and not destination.is_file()):
                raise ValueError(f"destination changed while installing: {destination}")
            if existed and destination.read_bytes() != (backup / "files" / relative).read_bytes():
                raise ValueError(f"destination changed after backup: {destination}")
            replace(source, destination, permissions)
        print(f"Installed {len(plan)} file(s). No packages or services were changed.")
except (OSError, ValueError) as error:
    if backup:
        parser.exit(1, f"Install stopped: {error}\nEarlier replacements may have succeeded. Backup: {backup}\n")
    parser.exit(1, f"Install stopped: {error}\n")
PY
