# Gaming and compatibility

The compositor identifies supported game windows using application IDs and compositor tags, Steam/Proton and Epic association metadata, and matching process identity for related windows. It keeps the game's windows and dialogs in a dedicated dwindle slot while normal windows use `flower_grid`. When the last game window has closed, the ordinary workspace numbers compact and the game layout and slot tags follow the surviving workspace objects. The taskbar uses gamepad indicators for those slots.

## Steam

Install Steam from Arch `multilib` on a configured system. The shipped user `steam.desktop` mirrors the active client workaround: `-cef-disable-gpu` is applied to the desktop launch and its actions. This was added after `steamwebhelper` reported a GL compositor failure and the effective XWayland GLX extension list did not include `GLX_EXT_texture_from_pixmap`. It scopes the workaround to the Steam web UI, without changing system NVIDIA settings. A terminal launch must pass that flag explicitly if needed. Removing the local desktop override reveals the distro entry again.

The Workshop manager and Steam game entries use public app IDs and generic installed icons. Bring your own game licenses, clients, Proton settings, and libraries. The optional Epic entry expects a vendor-provided executable AppImage in `~/.local/opt/epic-games-launcher-preview/EpicGamesLauncher-x86_64.AppImage`. Its wrapper scopes `VKD3D_DISABLE_EXTENSIONS=VK_NV_raw_access_chains` to that launcher, matching the reference rendering workaround. If the preview is unavailable, leave that entry unused.

Select the correct GPU drivers and multilib graphics packages for the laptop. Any game-specific compatibility or launch flags should be set manually in the relevant client. This profile does not configure Secure Boot, TPM, kernel/boot options, or EAC.
