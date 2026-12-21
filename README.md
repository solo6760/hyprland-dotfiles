# solo6760 Hyprland

This bundle captures the VM’s current black Waybar, Rofi, and Kitty theme, with the earlier Tokyo Night alternatives included. It contains Hyprland’s Lua configuration, JetBrainsMono Nerd Font settings, the Waybar scripts, and both wallpapers.

## Install

Extract the ZIP, open a terminal inside `arch-hyprland-dotfiles`, then run these commands as your regular desktop user.

```bash
chmod +x install.sh
./install.sh
```

The installer supports Arch and Arch-derived distributions (such as CachyOS, EndeavourOS, Garuda, and Manjaro) via Pacman, Fedora and Fedora-derived distributions (such as Nobara and Ultramarine) via DNF, and immutable Fedora-family systems (such as Bazzite, Silverblue, and Kinoite) via `rpm-ostree` or config-only installs. The Lua config requires Hyprland 0.57 or newer. Use `./install.sh --config-only` to copy just the user configuration and wallpapers, leaving packages and SDDM untouched.

On Arch-derived systems that already ship `power-profiles-daemon` or `tuned-ppd` (such as CachyOS), the installer skips `tlp` and `tlp-pd` to avoid package conflicts; Waybar's battery module supports both `tlpctl` and `powerprofilesctl`.

### Fedora and derivatives (including Bazzite)

On Fedora 44 or 45 x86_64 (or Fedora-derived distros based on them), if you do not already have a compatible Hyprland installation, run:

```bash
./install.sh --enable-hyprland-copr
```

This opts into the community [AshBuk Hyprland COPR](https://github.com/AshBuk/Hyprland-Fedora). If Hyprland is already installed, plain `./install.sh` uses it without adding a repository.

On immutable/atomic systems like Bazzite, Silverblue, or Kinoite, plain `./install.sh` installs your user configs, wallpapers, JetBrainsMono Nerd Font, and Impala without touching read-only `/usr`, and prints the `rpm-ostree install` command for any missing host packages. Pass `--layer-packages` to have it run `rpm-ostree install --idempotent` automatically (a reboot is required afterward), or use `--config-only` to skip package checks entirely.

The Fedora installer uses checksum-verified upstream releases for [JetBrainsMono Nerd Font](https://github.com/ryanoasis/nerd-fonts/releases/tag/v3.5.1) and [Impala](https://github.com/pythops/impala/releases/tag/v0.9.0) when needed. These are installed for your user. For the workspace app hover, use Waybar 0.16 or newer. Fedora 44’s stock Waybar 0.15 keeps the other modules but lacks that custom workspace tooltip.

On a minimal Fedora install, the installer adds the Xorg server for SDDM’s greeter and Mesa’s DRI drivers. If SDDM is the display manager and the system boots to `multi-user.target`, the installer changes the default to `graphical.target`. Reboot and select Hyprland at the VM’s SDDM login screen. If Hyprland still reports that `/dev/dri/card0` is busy, check the active local session with `loginctl list-sessions` and identify processes using the device with `sudo fuser -v /dev/dri/card0`.

Files with matching names are replaced after they are backed up. The installer prints the backup directory and leaves other configuration files in place. It merges the GTK font settings and updates the KDE font keys if KDE’s configuration tool is installed. The bundled Hyprland config uses the preferred monitor mode and automatic scaling. Set per-monitor overrides in `hypr/hyprland.lua` if needed. Waybar’s CPU hover is generated from the target machine’s topology at install time.

## Laptop services

For password-free battery profile switching, enable TLP and its desktop service once. If you already use another power-profile daemon, check the pacman conflict prompt before replacing it. [TLP on Arch Linux](https://linrunner.de/tlp/installation/arch.html)

```bash
sudo systemctl enable --now tlp.service tlp-pd.service
```

On Fedora, the installer leaves your existing power manager in place. To enable the TLP click action, run the following first and review DNF’s proposed replacements. Battery readings are available through UPower either way. [TLP on Fedora](https://linrunner.de/tlp/installation/fedora.html)

```bash
sudo dnf install --allowerasing tlp tlp-pd
sudo systemctl enable --now tlp.service tlp-pd.service
```

Impala manages Wi-Fi through iwd. Use it with an active iwd service or an existing network manager configured to use iwd. The installer leaves network services alone. Waybar gets battery readings from UPower and uses PipeWire/WirePlumber for audio. [ArchWiki iwd guide](https://wiki.archlinux.org/title/Iwd)

Log out and back into Hyprland after installing, or reload the running session and refresh Waybar.

```bash
hyprctl reload
pkill -USR2 -u "$USER" -x waybar
```

Logging back in starts Waybar and the wallpaper. Reopen Kitty to pick up its configuration. If your GTK session overrides the font with GSettings, use:

```bash
gsettings set org.gnome.desktop.interface font-name 'JetBrainsMono Nerd Font 10'
gsettings set org.gnome.desktop.interface monospace-font-name 'JetBrainsMono Nerd Font Mono 10'
```

## Desktop controls

Swipe left or right with three or four fingers on a touchpad to switch workspaces.

- **Super+Space** opens Rofi. **Super+Q** opens Kitty. **Super+W** or **Super+C** closes the focused window. **Super+E** opens Dolphin if installed.
- Hover the clock for the calendar, the cloud for local weather in °F, or a workspace number for its open apps.
- Click the coffee mug to toggle Wayland idle inhibition and click the network indicator to open Impala.
- Click the battery icon to cycle Battery Saver, Balanced, and Performance. Its tooltip shows the active profile, battery state, and drain in watts while discharging if UPower provides a rate.
- The active wallpaper is `creation-of-adam-github-2560.jpeg`. The alternate Tokyo photo is included as `tokyo-night-bobbi-wu.jpg`. Select it by changing the filename in Hyprland’s `swaybg` startup command. [Bobbi Wu’s original on Unsplash](https://unsplash.com/photos/vibrant-tokyo-cityscape-illuminated-at-night-Wqk9qsZDp1c)
- To switch the terminal and launcher back to Tokyo Night, change the theme references in `kitty/kitty.conf` and `rofi/config.rasi`. [Tokyo Night Kitty palette](https://github.com/folke/tokyonight.nvim/blob/main/extras/kitty/tokyonight_night.conf)
- Weather conditions and temperature are provided by [Open-Meteo](https://open-meteo.com/). The script estimates your location from your public IP through [ipapi.co](https://ipapi.co/) and caches it for one day. Set a more precise location in `~/.config/waybar/weather-location.json`, for example `{"latitude": 40.4, "longitude": -86.9, "name": "My area"}`.

## SDDM login theme

Monochrome uses the desktop wallpaper with slight soft focus, a centered sign-in form, and a 12-hour clock with the date beneath it at bottom right. It includes the required fonts so the system greeter can use them independently of the desktop user's font settings. The theme needs a Qt 6 SDDM greeter and Qt Quick Controls.

A normal `./install.sh` installs SDDM and the Monochrome theme on Arch and Fedora. It enables SDDM for the next graphical boot if no other display manager is configured. If another display manager is already enabled, the installer leaves it in place.

From the extracted bundle, you can preview the theme in an existing graphical session:

```bash
sddm-greeter-qt6 --test-mode --theme "$PWD/sddm/monochrome"
```

If your distribution names its Qt 6 greeter `sddm-greeter`, use that command in place of `sddm-greeter-qt6`.

If you used `--config-only` and want to install the theme manually, install your distro’s `sddm` package first, then run these commands from the extracted bundle:

```bash
sudo install -d -m 0755 /usr/share/sddm/themes/monochrome /etc/sddm.conf.d
sudo install -m 0644 sddm/monochrome/* /usr/share/sddm/themes/monochrome/
printf '[Theme]\nCurrent=monochrome\n' | sudo tee /etc/sddm.conf.d/90-monochrome.conf
```

If `/etc/sddm.conf` already sets `[Theme]` → `Current`, update that value as well because the main file takes precedence. The new theme appears the next time SDDM starts. To undo the selection, remove the drop-in and restore any previous `Current` value you changed. In the installed `theme.conf`, increase `detail` toward `1.0` for a sharper wallpaper or lower it for a softer one. [SDDM theme documentation](https://github.com/sddm/sddm/blob/develop/docs/THEMING.md)

## Undo

Run `./uninstall.sh` as the user who installed the bundle. It uses the latest pending backup by default. Pass `--backup DIRECTORY` to select a specific backup. If you ran the installer multiple times, undo those runs newest first.

The uninstaller restores backed up files, removes files added by the installer, and reverses recorded SDDM and boot target changes. To also remove packages and the Fedora COPR recorded for that install, run:

```bash
./uninstall.sh --remove-packages --remove-copr
```

Review the package manager’s proposed removals. Automatically installed dependencies are left for separate package manager review. If you already restored the files, pass the same backup directory to remove packages or COPR later. Backups are retained.

For older installs, the uninstaller restores saved user files and removes unchanged copies of bundled user files. Review generated configs, downloaded fonts, Impala, and system changes separately because older installs did not record them.
# hyprland-dotfiles
