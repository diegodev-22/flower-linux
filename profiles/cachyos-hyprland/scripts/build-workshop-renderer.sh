#!/usr/bin/env bash
set -euo pipefail

profile=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
source_url=https://github.com/Almamu/linux-wallpaperengine.git
source_commit=a0ddce586e9ff12e9d31ca6b103f6036cc1b68fe
mode=dry-run
work=${XDG_CACHE_HOME:-"$HOME/.cache"}/flower-linux/linux-wallpaperengine-a0ddce586e9f

usage() {
    cat <<'EOF'
Usage: build-workshop-renderer.sh [--dry-run | --build | --install] [--work-dir PATH]

The default prints the immutable source revision and plan. --build compiles
and checks the renderer without installing. --install also deploys the full
user-local CEF runtime directory and preserves any existing local directory.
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

printf 'Source: %s at immutable commit %s\n' "$source_url" "$source_commit"
printf 'Build:  %s/build (Release, source submodules at recorded gitlinks)\n' "$work"
printf 'Target: %s/.local/opt/linux-wallpaperengine/\n' "$HOME"
if [[ "$mode" == dry-run ]]; then
    printf 'Dry run: no source was fetched, no build was run, and no file was installed.\n'
    exit 0
fi
if ((EUID == 0)); then
    printf 'Run this build as your desktop user, without sudo.\n' >&2
    exit 1
fi
for tool in git cmake c++ make pkg-config wayland-scanner; do
    command -v "$tool" >/dev/null || { printf 'Missing build tool: %s\n' "$tool" >&2; exit 1; }
done
if ! pkg-config --exists wayland-cursor wayland-protocols egl wayland-egl; then
    printf 'Wayland/layer-shell is required: install wayland, wayland-protocols, and EGL development files.\n' >&2
    exit 1
fi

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
    git clone --filter=blob:none --no-checkout "$source_url" "$source_dir"
    git -C "$source_dir" checkout --detach "$source_commit"
fi

actual_commit=$(git -C "$source_dir" rev-parse 'HEAD^{commit}')
[[ "$actual_commit" == "$source_commit" ]] || {
    printf 'Renderer source mismatch: expected %s, got %s\n' "$source_commit" "$actual_commit" >&2
    exit 1
}
git -C "$source_dir" submodule update --init --recursive --depth 1
submodules=$(git -C "$source_dir" submodule status --recursive)
quickjs_testdata=$(git -C "$source_dir/src/External/quickjs" ls-tree HEAD test262 | awk '$1 == "160000" { print $3 }')
bad_submodules=$(awk -v testdata="$quickjs_testdata" \
    '$1 ~ /^[-+U]/ && !($1 == "-" testdata && $2 == "src/External/quickjs/test262") { print }' \
    <<<"$submodules")
if [[ -n "$bad_submodules" ]]; then
    printf 'Renderer build submodules do not match their pinned gitlinks:\n%s\n' "$bad_submodules" >&2
    exit 1
fi
[[ -z "$(git -C "$source_dir" status --porcelain --untracked-files=all)" ]] || {
    printf 'Renderer source checkout has local modifications; refusing to build.\n' >&2
    exit 1
}

if [[ -L "$build_dir" ]]; then
    printf 'Refusing symlinked build directory: %s\n' "$build_dir" >&2
    exit 1
elif [[ -f "$build_dir/CMakeCache.txt" ]]; then
    cmake -S "$source_dir" -B "$build_dir" -DCMAKE_BUILD_TYPE=Release -DBUILD_TESTING=OFF
elif [[ -e "$build_dir" ]] && [[ -n "$(find "$build_dir" -mindepth 1 -maxdepth 1 -print -quit)" ]]; then
    printf 'Build path exists but is not a CMake build; refusing to overwrite: %s\n' "$build_dir" >&2
    exit 1
else
    cmake -S "$source_dir" -B "$build_dir" -DCMAKE_BUILD_TYPE=Release -DBUILD_TESTING=OFF
fi
cmake --build "$build_dir" --parallel
test -x "$build_dir/output/linux-wallpaperengine"
"$build_dir/output/linux-wallpaperengine" --help >/dev/null

[[ "$mode" == install ]] || {
    printf 'Build and CLI validation passed. No installed renderer or running service was changed.\n'
    exit 0
}

opt="$HOME/.local/opt"
target="$opt/linux-wallpaperengine"
state="$HOME/.local/state/flower-linux/backups"
for path in "$HOME/.local" "$opt" "$target" "$HOME/.local/state" "$HOME/.local/state/flower-linux" "$state"; do
    [[ ! -L "$path" ]] || { printf 'Refusing symlinked install path: %s\n' "$path" >&2; exit 1; }
done
[[ ! -e "$target" || -d "$target" ]] || { printf 'Not a directory: %s\n' "$target" >&2; exit 1; }
mkdir -p "$opt" "$state"
stage=$(mktemp -d "$opt/.linux-wallpaperengine-stage.XXXXXXXX")
cmake --install "$build_dir" --prefix "$stage"
test -x "$stage/linux-wallpaperengine"
"$stage/linux-wallpaperengine" --help >/dev/null

backup=
if [[ -e "$target" ]]; then
    backup=$(mktemp -d "$state/linux-wallpaperengine.XXXXXXXX")
    mv -- "$target" "$backup/linux-wallpaperengine"
fi
if ! mv -- "$stage" "$target"; then
    if [[ -n "$backup" ]]; then
        mv -- "$backup/linux-wallpaperengine" "$target"
    fi
    printf 'Could not install the new renderer; restored the previous local directory when available.\n' >&2
    exit 1
fi
if ! "$target/linux-wallpaperengine" --help >/dev/null; then
    failed_parent=$(mktemp -d "$state/linux-wallpaperengine-failed.XXXXXXXX")
    failed="$failed_parent/linux-wallpaperengine"
    mv -- "$target" "$failed"
    if [[ -n "$backup" ]]; then
        mv -- "$backup/linux-wallpaperengine" "$target"
        printf 'Validation failed; restored the previous renderer. Failed build retained at %s\n' "$failed" >&2
    else
        printf 'Validation failed; failed build retained at %s\n' "$failed" >&2
    fi
    exit 1
fi
if [[ -n "$backup" ]]; then
    printf 'Previous local renderer directory backed up at %s\n' "$backup"
fi
printf 'Installed and validated %s; package-managed binaries were not changed.\n' "$target/linux-wallpaperengine"
printf 'The wallpaper service was not enabled, started, or restarted.\n'
