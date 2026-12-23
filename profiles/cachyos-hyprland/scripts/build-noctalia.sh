#!/usr/bin/env bash
set -euo pipefail

profile=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
source_url=https://github.com/noctalia-dev/noctalia.git
source_ref=v5.8.0
source_commit=102ad37c506cfa11607b041bb1f32e9c1cac1b36
mode=dry-run
work=${XDG_CACHE_HOME:-"$HOME/.cache"}/flower-linux/noctalia-v5.8.0-parity

usage() {
    cat <<'EOF'
Usage: build-noctalia.sh [--dry-run | --build | --install] [--work-dir PATH]

The default prints the pinned source and build plan. --build compiles and
validates without installing. --install also installs the user-local
noctalia-system-bar, preserving any previous local binary in the backup area.
EOF
}

while (($#)); do
    case "$1" in
        --dry-run) mode=dry-run ;;
        --build) mode=build ;;
        --install) mode=install ;;
        --work-dir)
            (($# >= 2)) || { usage >&2; exit 2; }
            work=$2
            shift
            ;;
        --help|-h) usage; exit 0 ;;
        *) usage >&2; exit 2 ;;
    esac
    shift
done

patch="$profile/scripts/noctalia-5.8.0-system-ink.patch"
config="$profile/dotfiles/.config/noctalia/config.toml"
printf 'Source: %s at %s (%s)\n' "$source_url" "$source_ref" "$source_commit"
printf 'Patch:  %s\n' "$patch"
printf 'Build:  %s/build (release, tests disabled)\n' "$work"
printf 'Target: %s/.local/bin/noctalia-system-bar\n' "$HOME"
if [[ "$mode" == dry-run ]]; then
    printf 'Dry run: no source was fetched, no build was run, and no file was installed.\n'
    exit 0
fi
if ((EUID == 0)); then
    printf 'Run this build as your desktop user, without sudo.\n' >&2
    exit 1
fi
for tool in git meson ninja c++ python3; do
    command -v "$tool" >/dev/null || { printf 'Missing build tool: %s\n' "$tool" >&2; exit 1; }
done

if [[ -L "$work" ]]; then
    printf 'Refusing symlinked build directory: %s\n' "$work" >&2
    exit 1
fi
work=$(realpath -m -- "$work")
repo_root=$(cd -- "$profile/../.." && pwd -P)
if [[ "$work" == "$repo_root" || "$work" == "$repo_root/"* ]]; then
    printf 'Keep downloaded sources and build output outside the repository: %s\n' "$work" >&2
    exit 1
fi
mkdir -p "$work"
source_dir="$work/source"
build_dir="$work/build"

if [[ -L "$source_dir" ]]; then
    printf 'Refusing symlinked source checkout: %s\n' "$source_dir" >&2
    exit 1
elif [[ -e "$source_dir" ]]; then
    [[ -d "$source_dir" && ! -L "$source_dir" ]] || {
        printf 'Refusing existing non-directory or symlink: %s\n' "$source_dir" >&2
        exit 1
    }
    [[ "$(git -C "$source_dir" remote get-url origin 2>/dev/null || true)" == "$source_url" ]] || {
        printf 'Unexpected source checkout or origin: %s\n' "$source_dir" >&2
        exit 1
    }
else
    git clone --depth 1 --recurse-submodules --shallow-submodules \
        --branch "$source_ref" "$source_url" "$source_dir"
fi

actual_commit=$(git -C "$source_dir" rev-parse 'HEAD^{commit}')
[[ "$actual_commit" == "$source_commit" ]] || {
    printf 'Noctalia source mismatch: expected %s, got %s\n' "$source_commit" "$actual_commit" >&2
    exit 1
}
submodules=$(git -C "$source_dir" submodule status --recursive)
if grep -Eq '^[-+U]' <<<"$submodules"; then
    printf 'Noctalia submodule checkout does not match its pinned gitlinks:\n%s\n' "$submodules" >&2
    exit 1
fi

if git -C "$source_dir" apply --reverse --check "$patch" >/dev/null 2>&1; then
    printf 'Patch is already applied to the pinned source.\n'
elif git -C "$source_dir" apply --check "$patch"; then
    git -C "$source_dir" apply --index "$patch"
else
    printf 'Patch does not apply cleanly to Noctalia %s (%s).\n' "$source_ref" "$source_commit" >&2
    exit 1
fi
expected_paths=$(git -C "$source_dir" apply --numstat "$patch" | cut -f3 | sort)
actual_paths=$(git -C "$source_dir" diff --cached --name-only HEAD | sort)
untracked=$(git -C "$source_dir" ls-files --others --exclude-standard)
if ! git -C "$source_dir" diff --quiet; then
    printf 'Noctalia source checkout contains unstaged changes; refusing to build.\n' >&2
    exit 1
fi
[[ "$actual_paths" == "$expected_paths" && -z "$untracked" ]] || {
    printf 'Source checkout contains changes beyond the recorded patch; refusing to build.\n' >&2
    exit 1
}

if [[ -L "$build_dir" ]]; then
    printf 'Refusing symlinked build directory: %s\n' "$build_dir" >&2
    exit 1
elif [[ -f "$build_dir/meson-private/coredata.dat" ]]; then
    meson setup --reconfigure "$build_dir" "$source_dir" \
        --buildtype=release --prefix=/usr -Dtests=disabled
elif [[ -e "$build_dir" ]] && [[ -n "$(find "$build_dir" -mindepth 1 -maxdepth 1 -print -quit)" ]]; then
    printf 'Build path exists but is not a Meson build; refusing to overwrite: %s\n' "$build_dir" >&2
    exit 1
else
    meson setup "$build_dir" "$source_dir" --buildtype=release --prefix=/usr -Dtests=disabled
fi
meson compile -C "$build_dir" noctalia
"$build_dir/noctalia" config validate "$config"

[[ "$mode" == install ]] || {
    printf 'Build and config validation passed. No installed binary or running session was changed.\n'
    exit 0
}

local_bin="$HOME/.local/bin"
target="$local_bin/noctalia-system-bar"
state="$HOME/.local/state/flower-linux/backups"
for path in "$HOME/.local" "$local_bin" "$target" "$HOME/.local/state" "$HOME/.local/state/flower-linux" "$state"; do
    [[ ! -L "$path" ]] || { printf 'Refusing symlinked install path: %s\n' "$path" >&2; exit 1; }
done
[[ ! -e "$target" || -f "$target" ]] || { printf 'Not a regular file: %s\n' "$target" >&2; exit 1; }
mkdir -p "$local_bin" "$state"
temporary=$(mktemp "$local_bin/.noctalia-system-bar.XXXXXXXX")
install -m 755 "$build_dir/noctalia" "$temporary"
backup=
if [[ -e "$target" ]]; then
    backup=$(mktemp -d "$state/noctalia-system-bar.XXXXXXXX")
    cp -p "$target" "$backup/noctalia-system-bar"
fi
mv -f -- "$temporary" "$target"
if ! "$target" config validate "$config"; then
    if [[ -n "$backup" ]]; then
        cp -p "$backup/noctalia-system-bar" "$target"
        printf 'Validation failed; restored the previous local binary from %s\n' "$backup" >&2
    else
        rm -f -- "$target"
        printf 'Validation failed; removed the newly installed local binary.\n' >&2
    fi
    exit 1
fi
if [[ -n "$backup" ]]; then
    printf 'Previous local binary backed up at %s\n' "$backup"
fi
printf 'Installed and validated %s. The package-managed /usr/bin/noctalia was not changed.\n' "$target"
printf 'The current Noctalia process was not restarted; use a planned future login to select the local binary.\n'
