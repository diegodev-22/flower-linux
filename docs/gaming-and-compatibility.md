# Gaming and compatibility

The compositor identifies supported game windows using application IDs and compositor tags, Steam/Proton and Epic association metadata, and matching process identity for related windows. Each detected game identity gets a dedicated persistent dwindle workspace slot; related windows and dialogs are kept with that game rather than tiled into the ordinary grid. Steam helpers, overlays, launchers, Epic helpers, and compatibility processes are excluded as game seeds. Normal windows continue to use `flower_grid`. When the final mapped game window closes, its slot retires and ordinary workspace numbers compact; surviving game layouts and slot tags follow their workspace objects. The taskbar uses gamepad indicators for these slots.

## Steam

Install Steam from Arch `multilib` on a configured system. The shipped user `steam.desktop` mirrors the active client workaround: `-cef-disable-gpu` is applied to the desktop launch and its actions. This was added after `steamwebhelper` reported a GL compositor failure and the effective XWayland GLX extension list did not include `GLX_EXT_texture_from_pixmap`. It scopes the workaround to the Steam web UI, without changing system NVIDIA settings. A terminal launch must pass that flag explicitly if needed. Removing the local desktop override reveals the distro entry again.

The Workshop manager and Steam game entries use public app IDs and generic installed icons. Bring your own game licenses, clients, Proton settings, and libraries. The optional Epic entry expects a vendor-provided executable AppImage in `~/.local/opt/epic-games-launcher-preview/EpicGamesLauncher-x86_64.AppImage`. Its wrapper scopes `VKD3D_DISABLE_EXTENSIONS=VK_NV_raw_access_chains` to that launcher, matching the reference rendering workaround. If the preview is unavailable, leave that entry unused.

## Manual laptop and game setup

- **CachyOS and updates:** install CachyOS and maintain it with the supported coherent full-system update procedure. The profile package script does not update or refresh repositories; do not use a partial upgrade.
- **Display and GPU:** identify each monitor and its mode/scale with `hyprctl monitors`; put host-specific outputs in the ignored `~/.config/hypr/host.lua`. Choose the correct GPU driver, Vulkan/OpenGL libraries, and Steam multilib/32-bit packages for the actual laptop. If needed, keep vendor session environment in ignored `~/.config/uwsm/env-hyprland`. No boot, GPU, or driver settings are automated.
- **Secure Boot:** if Secure Boot is enabled, follow CachyOS/firmware documentation to establish a trusted signed boot chain and sign/enroll the relevant kernel modules using your chosen supported method. Do not disable Secure Boot or enroll/replace keys blindly; confirm recovery access before changing boot trust.
- **TPM:** configure firmware TPM and any intended measured-boot or disk-encryption integration manually. Do not clear or reprovision a TPM that may protect existing credentials or encrypted data.
- **Easy Anti-Cheat:** support is title- and publisher-dependent. Install or enable the game's supported Proton EAC runtime only when the publisher documents it, then enable the matching title/runtime in Steam. Linux compatibility is not guaranteed and this profile does not alter anti-cheat or kernel policy.

Any game-specific compatibility or launch flags should be set manually in the relevant client. The profile does not configure Secure Boot, TPM, kernel/boot options, or EAC.
