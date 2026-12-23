# Reproducible local builds

Both workflows pin upstream source, keep source and build output outside the repository, validate before install, and install only to the desktop user's home. They do not change the package-managed Noctalia or renderer, start applications, enable services, or commit downloaded source/binaries.

## Noctalia v5.8.0 with system-group ink alignment

The profile pins tag `v5.8.0` to commit `102ad37c506cfa11607b041bb1f32e9c1cac1b36` and applies `scripts/noctalia-5.8.0-system-ink.patch`. The patch covers system capsule alignment and makes declarative slider refreshes silent so Spotify can distinguish them from seeks. The build script verifies the checked-out commit, submodule gitlinks, and patch applicability, then builds the release `noctalia` target with tests disabled and validates the profile TOML using that executable. The default cache directory is `noctalia-v5.8.0-parity` under the Flower cache so it can coexist with a checkout containing just the earlier alignment patch.

On CachyOS/Arch, install the build dependencies from a coherently updated system. The list follows the upstream v5.8.0 `BUILDING.md` Arch section:

```text
gcc (13 or newer), meson, ninja, pkgconf, wayland, wayland-protocols,
libglvnd, freetype2, fontconfig, cairo, pango, harfbuzz, libxkbcommon,
glib2, libsecret, libsodium, sdbus-cpp, libpipewire, wireplumber,
polkit, pam, curl, libwebp, libjxl, libsndfile, librsvg, libqalculate,
libxml2, md4c, tomlplusplus, libical, nlohmann-json, stb, jemalloc
```

Review the plan first. `--build` compiles and validates without changing the installed profile; `--install` does the same and installs only `~/.local/bin/noctalia-system-bar`:

```sh
profiles/cachyos-hyprland/scripts/build-noctalia.sh --dry-run
profiles/cachyos-hyprland/scripts/build-noctalia.sh --build
profiles/cachyos-hyprland/scripts/build-noctalia.sh --install
```

The build uses the system-installed Noctalia assets under `/usr/share/noctalia`; keep the matching v5.8.0 package installed. The local binary has a distinct name and path, so `/usr/bin/noctalia` remains package-managed. Hyprland prefers the local build on a future compositor start. Installing it does not restart the currently running shell.

If replacing a previous local binary, the installer preserves it under `~/.local/state/flower-linux/backups/noctalia-system-bar.*`. To roll back, copy that saved executable back to `~/.local/bin/noctalia-system-bar`, or move the local binary out of the way to use packaged Noctalia on a future login. For an update, review and pin a new upstream ref/commit, update the patch and manifest, verify patch applicability, then use a new version-specific build directory. Do not apply a v5.8.0 patch to a different upstream release without review.

## Steam Workshop renderer

The original active renderer had no recorded Git revision. This profile therefore does **not** claim to reproduce that binary. It selects the real upstream `linux-wallpaperengine` commit `a0ddce586e9ff12e9d31ca6b103f6036cc1b68fe`, checked against the upstream repository. The build verifies that exact checkout and every build-input recursive submodule gitlink. Upstream's nested QuickJS `test262` test-data submodule is intentionally left uninitialized because this release build disables tests. The commit pins the CEF version in upstream CMake; CMake downloads the corresponding runtime and checks the upstream-provided archive checksum.

Build dependencies for this upstream commit include CMake, a C++20 compiler, make, pkg-config, OpenGL/GLVND, GLEW, GLUT/freeglut, SDL2, LZ4, zlib, FFmpeg, X11/XRandR/Xinerama/XCursor/Xi/Xxf86vm development files, GLM, GLFW, MPV, PulseAudio, FFTW, FreeType, and DBus. The build plan for Flower requires Wayland, `wayland-protocols`, `wayland-scanner`, and EGL/Wayland EGL development files; the script refuses an X11-only build. Install distro package equivalents on a coherently updated CachyOS host. Keep the linked graphics, codec, audio and Wayland libraries installed at runtime, plus the CEF resources from the install directory and licensed Wallpaper Engine assets. See [compatibility and test coverage](wallpapers.md#artwork-and-compatibility).

```sh
profiles/cachyos-hyprland/scripts/build-workshop-renderer.sh --dry-run
profiles/cachyos-hyprland/scripts/build-workshop-renderer.sh --build
profiles/cachyos-hyprland/scripts/build-workshop-renderer.sh --install
```

The install stages the complete CMake output, including CEF runtime files, under `~/.local/opt/linux-wallpaperengine/`. It checks the CLI help path without opening a wallpaper. It never replaces a system package binary and does not enable or start the Workshop unit. The manager passes the Steam Wallpaper Engine assets directory explicitly; obtain those assets through a Steam installation you own. Artwork, subscriptions, and renderer selection remain local.

An existing local renderer directory is moved intact to `~/.local/state/flower-linux/backups/linux-wallpaperengine.*` before replacement. Restore that directory to `~/.local/opt/linux-wallpaperengine/` to roll back. The upstream source revision and submodule commits are pinned, but a build is not promised to be bit-for-bit identical across compiler, system-library, or CEF-CDN changes. Update by reviewing a real upstream commit and its dependencies, changing the manifest and script pin together, then building and testing before installing.
