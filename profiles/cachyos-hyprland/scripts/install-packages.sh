#!/usr/bin/env bash
set -euo pipefail

profile=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
mode=dry-run
sets=official,optional,aur

usage() {
    cat <<'EOF'
Usage: install-packages.sh [--dry-run | --apply] [--sets LIST]

LIST is a comma-separated selection from official, optional, and aur.
The default only prints the plan for all three lists. Applying official
packages never refreshes repositories or upgrades the system.
EOF
}

while (($#)); do
    case "$1" in
        --dry-run) mode=dry-run ;;
        --apply) mode=apply ;;
        --sets)
            (($# >= 2)) || { usage >&2; exit 2; }
            sets=$2
            shift
            ;;
        --help|-h) usage; exit 0 ;;
        *) usage >&2; exit 2 ;;
    esac
    shift
done

declare -a selected=()
IFS=, read -r -a requested <<<"$sets"
for name in "${requested[@]}"; do
    case "$name" in
        official|optional|aur) ;;
        *) printf 'Unknown package set: %s\n' "$name" >&2; exit 2 ;;
    esac
    for existing in "${selected[@]:-}"; do
        [[ "$existing" != "$name" ]] || {
            printf 'Duplicate package set: %s\n' "$name" >&2
            exit 2
        }
    done
    selected+=("$name")
done
((${#selected[@]})) || { printf 'Select at least one package set.\n' >&2; exit 2; }

read_list() {
    local file=$1 destination=$2 line
    local -n output=$destination
    while IFS= read -r line || [[ -n "$line" ]]; do
        line=${line%%#*}
        [[ "$line" =~ ^[[:space:]]*$ ]] && continue
        if [[ "$line" =~ ^[[:space:]]*([A-Za-z0-9@_+][A-Za-z0-9@._+-]*)[[:space:]]*$ ]]; then
            output+=("${BASH_REMATCH[1]}")
        else
            printf 'Invalid package name in %s: %s\n' "$file" "$line" >&2
            exit 1
        fi
    done <"$file"
}

declare -a official=() optional=() aur=() pacman_packages=()
read_list "$profile/packages/official.txt" official
read_list "$profile/packages/optional.txt" optional
read_list "$profile/packages/aur.txt" aur

for name in "${selected[@]}"; do
    case "$name" in
        official) printf 'OFFICIAL (%d): %s\n' "${#official[@]}" "${official[*]}" ;;
        optional) printf 'OPTIONAL (%d): %s\n' "${#optional[@]}" "${optional[*]}" ;;
        aur) printf 'AUR (%d): %s\n' "${#aur[@]}" "${aur[*]}" ;;
    esac
done

if [[ "$mode" == dry-run ]]; then
    printf 'Dry run only. Review the lists, then rerun with --apply to install packages.\n'
    exit 0
fi

if ((EUID == 0)); then
    printf 'Run this script as your desktop user, not as root; AUR builds must never run as root.\n' >&2
    exit 1
fi

for name in "${selected[@]}"; do
    case "$name" in
        official) pacman_packages+=("${official[@]}") ;;
        optional) pacman_packages+=("${optional[@]}") ;;
    esac
done

if ((${#pacman_packages[@]})) || [[ " ${selected[*]} " == *" aur "* ]]; then
    command -v pacman >/dev/null || { printf 'pacman is required for package installation.\n' >&2; exit 1; }
    query_status=0
    updates=$(pacman -Qu 2>&1) || query_status=$?
    # pacman returns 1 without output when no installed package is upgradable.
    if ((query_status != 0)) && { ((query_status != 1)) || [[ -n "$updates" ]]; }; then
        printf 'Could not check the existing pacman sync database; refusing to install.\n%s\n' "$updates" >&2
        exit 1
    fi
    if [[ -n "$updates" ]]; then
        printf 'Pending system updates were found. Refusing a partial package install.\n' >&2
        printf 'First perform a coherent CachyOS system update separately, then rerun this plan.\n' >&2
        exit 1
    fi
fi

if ((${#pacman_packages[@]})); then
    command -v sudo >/dev/null || { printf 'sudo is required for official packages.\n' >&2; exit 1; }
    printf 'Installing official repository packages without refreshing repositories or upgrading the system.\n'
    sudo pacman -S --needed "${pacman_packages[@]}"
fi

if [[ " ${selected[*]} " == *" aur "* ]]; then
    command -v yay >/dev/null || {
        printf 'The AUR list requires yay. Install and review your AUR helper separately.\n' >&2
        exit 1
    }
    printf 'Building AUR packages as the current user; yay remains interactive for PKGBUILD review.\n'
    yay -S --needed --editmenu --diffmenu "${aur[@]}"
fi

printf 'Selected package sets completed. No desktop applications or user services were started by this script.\n'
