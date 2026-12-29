#!/usr/bin/env bash
set -euo pipefail

if (( EUID == 0 )); then
  printf '%s\n' 'Run this installer as your desktop user.' >&2
  exit 1
fi

install_packages=1
enable_copr=0
for option in "$@"; do
  case "$option" in
    --config-only) install_packages=0 ;;
    --enable-hyprland-copr) enable_copr=1 ;;
    -h|--help)
      printf '%s\n' 'Usage: ./install.sh [--config-only] [--enable-hyprland-copr]'
      exit 0
      ;;
    *) printf 'Unknown option: %s\n' "$option" >&2; exit 2 ;;
  esac
done

bundle=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
config_home=${XDG_CONFIG_HOME:-"$HOME/.config"}
data_home=${XDG_DATA_HOME:-"$HOME/.local/share"}
compatible_hyprland() {
  local version
  version=$(Hyprland --version 2>/dev/null | sed -nE 's/^Hyprland v?([0-9]+\.[0-9]+).*/\1/p' | head -1 || true)
  [[ -n "$version" && $(printf '%s\n' 0.57 "$version" | sort -V | head -1) == 0.57 ]]
}

mkdir -p -- "$config_home" "$data_home/wallpapers"
backup=$(mktemp -d "$config_home/hyprland-dotfiles-backup-XXXXXXXX")
printf 'Backups: %s\n' "$backup"

printf '%s\n' tracked-v1 > "$backup/format"

install_dependencies() {
  local package
  local -a missing=()
  for package in "$@"; do
    if [[ "$distro" == arch ]]; then
      pacman -Q -- "$package" >/dev/null 2>&1 && continue
    else
      rpm -q -- "$package" >/dev/null 2>&1 && continue
    fi
    missing+=("$package")
  done
  printf '%s\n' "${missing[@]}" >> "$backup/packages"
  if [[ "$distro" == arch ]]; then
    sudo pacman -S --needed "$@"
  else
    sudo dnf install "$@"
  fi
}

distro=""
if (( install_packages )); then
  . /etc/os-release
  case "$ID" in
    arch|cachyos) distro=arch ;;
    fedora) distro=fedora ;;
    *)
      if [[ " ${ID_LIKE:-} " == *" arch "* ]]; then
        distro=arch
      else
        distro=$ID
      fi
      ;;
  esac
  printf '%s\n' "$distro" > "$backup/distro"
  case "$distro" in
    arch)
      arch_packages=(
        hyprland waybar rofi kitty ttf-jetbrains-mono-nerd
        swaybg python upower impala iwd pipewire wireplumber sddm
        xdg-desktop-portal-hyprland xdg-desktop-portal-gtk qt6ct
        hyprpolkitagent hypridle hyprlock mako grim slurp wl-clipboard
      )
      if pacman -Q power-profiles-daemon >/dev/null 2>&1 && ! pacman -Q tlp-pd >/dev/null 2>&1; then
        printf '%s\n' 'Detected power-profiles-daemon (conflicts with tlp-pd).'
        if [[ -t 0 ]]; then
          printf '%s\n' '  [1] Keep power-profiles-daemon (recommended with KDE Plasma)'
          printf '%s\n' '  [2] Switch to tlp and tlp-pd (pacman will ask to remove power-profiles-daemon)'
          read -r -p 'Choose power manager [1/2] (default 1): ' power_choice
          if [[ "$power_choice" == 2 ]]; then
            arch_packages+=(tlp tlp-pd)
          else
            printf '%s\n' 'Keeping power-profiles-daemon; skipping tlp and tlp-pd.'
          fi
        else
          printf '%s\n' 'Non-interactive session: keeping power-profiles-daemon and skipping tlp/tlp-pd.'
        fi
      else
        arch_packages+=(tlp tlp-pd)
      fi
      install_dependencies "${arch_packages[@]}"
      ;;
    fedora)
      if ! command -v dnf >/dev/null; then
        printf '%s\n' 'This installer needs DNF. On Fedora Atomic, install dependencies on the host first, then use --config-only.' >&2
        exit 1
      fi
      if ! compatible_hyprland; then
        if (( ! enable_copr )); then
          printf '%s\n' 'Hyprland 0.57 or newer is required. Install it first or rerun with --enable-hyprland-copr.' >&2
          exit 1
        fi
        if [[ $(uname -m) != x86_64 || ${VERSION_ID:-} != 44 && ${VERSION_ID:-} != 45 ]]; then
          printf '%s\n' 'The bundled COPR selection targets Fedora 44/45 x86_64. Install compatible Hyprland separately on this system.' >&2
          exit 1
        fi
        install_dependencies dnf5-plugins
        if ! compgen -G '/etc/yum.repos.d/*ashbuk*Hyprland-Fedora*.repo' >/dev/null; then
          touch "$backup/copr-added"
          sudo dnf copr enable ashbuk/Hyprland-Fedora
        fi
        install_dependencies hyprland
        if ! compatible_hyprland; then
          printf '%s\n' 'The enabled repositories did not provide Hyprland 0.57 or newer.' >&2
          exit 1
        fi
      fi
      install_dependencies hyprland-guiutils waybar rofi kitty swaybg python3 upower iwd pipewire wireplumber fontconfig curl tar xz sddm xorg-x11-server-Xorg mesa-dri-drivers
      ;;
    *)
      printf 'Unsupported package manager for %s. Install dependencies separately and use --config-only.\n' "$distro" >&2
      exit 1
      ;;
  esac
fi

backup_file() {
  local target=$1 destination=$2
  if [[ -e "$target" || -L "$target" ]]; then
    mkdir -p -- "$(dirname -- "$destination")"
    cp -a -- "$target" "$destination"
  fi
}

install_file() {
  local source=$1 target=$2 destination=$3
  backup_file "$target" "$destination"
  printf '%s\0%s\0' "$target" "$destination" >> "$backup/user-files"
  mkdir -p -- "$(dirname -- "$target")"
  local temporary
  temporary=$(mktemp "$(dirname -- "$target")/.dotfiles-XXXXXXXX")
  install -m 0644 -- "$source" "$temporary"
  mv -fT -- "$temporary" "$target"
}

generated=$(mktemp -d)
trap 'python3 -c "import shutil, sys; shutil.rmtree(sys.argv[1])" "$generated"' EXIT
download_checked() {
  local url=$1 checksum=$2 destination=$3
  curl --fail --location --silent --show-error --retry 2 --max-time 90 --output "$destination" "$url"
  printf '%s  %s\n' "$checksum" "$destination" | sha256sum --check --status
}

if [[ "$distro" == fedora ]]; then
  families=$(fc-list -f '%{family}\n' | tr ',' '\n')
  if ! grep -Fxq 'JetBrainsMono Nerd Font Mono' <<<"$families" ||
     ! grep -Fxq 'JetBrainsMono Nerd Font' <<<"$families"; then
    download_checked 'https://github.com/ryanoasis/nerd-fonts/releases/download/v3.5.1/JetBrainsMono.tar.xz' \
      04d5e8f903693f9dd13e16f867e994834e681eb3c72c0d337a770dcda09010cf "$generated/font.tar.xz"
    font_files=(JetBrainsMonoNerdFont{,Mono}-{Regular,Bold,Italic,BoldItalic}.ttf)
    tar -xJf "$generated/font.tar.xz" -C "$generated" "${font_files[@]}"
    for font in "${font_files[@]}"; do
      install_file "$generated/$font" "$data_home/fonts/JetBrainsMonoNerdFont/$font" "$backup/fonts/$font"
    done
    fc-cache -f "$data_home/fonts"
  fi

  if ! command -v impala >/dev/null && [[ ! -x "$HOME/.local/bin/impala" ]]; then
    case "$(uname -m)" in
      x86_64) digest=8dd39cec5137277717821c48d04cfd49d95b1393c8ff342bd77e538d87684acd ;;
      aarch64) digest=7010a1b854c18e89c696d2d870c0d3e06f6dd8ce62aad6da5fd7b1d75b7f0786 ;;
      *) digest="" ;;
    esac
    if [[ -n "$digest" ]]; then
      download_checked "https://github.com/pythops/impala/releases/download/v0.9.0/impala-$(uname -m)-unknown-linux-musl" \
        "$digest" "$generated/impala"
      backup_file "$HOME/.local/bin/impala" "$backup/bin/impala"
      printf '%s\0%s\0' "$HOME/.local/bin/impala" "$backup/bin/impala" >> "$backup/user-files"
      install -Dm755 -- "$generated/impala" "$HOME/.local/bin/impala"
    else
      printf '%s\n' "Install Impala separately on $(uname -m) to enable the network click action." >&2
    fi
  fi
fi

python3 - "$bundle" "$config_home" "$generated" <<'PY'
import json
import re
import subprocess
import sys
from pathlib import Path

bundle, config, generated = map(Path, sys.argv[1:])
waybar = json.loads((bundle / "config/waybar/config.jsonc").read_text())
try:
    topology = subprocess.check_output(["lscpu", "-p=CPU,CORE,SOCKET"], text=True)
    rows = [line.split(",") for line in topology.splitlines() if line and not line.startswith("#")]
except (OSError, subprocess.CalledProcessError):
    rows = []


def cpulist(value):
    cpus = set()
    for part in value.strip().split(","):
        if not part:
            continue
        bounds = part.split("-", 1)
        start = int(bounds[0])
        end = int(bounds[1]) if len(bounds) == 2 else start
        cpus.update(range(start, end + 1))
    return cpus


core_type_by_cpu = {}
cpu_types = Path("/sys/devices/system/cpu/types")
for kind, pattern in (("P", "intel_core*/cpulist"), ("E", "intel_atom*/cpulist")):
    for path in cpu_types.glob(pattern):
        try:
            for cpu in cpulist(path.read_text()):
                core_type_by_cpu[cpu] = kind
        except (OSError, ValueError):
            continue

if rows:
    sockets = {socket for _, _, socket in rows}
    cores = {(socket, core) for _, core, socket in rows}
    typed_cores = {}
    for cpu, core, socket in rows:
        kind = core_type_by_cpu.get(int(cpu))
        if kind:
            typed_cores[(socket, core)] = kind

    if typed_cores:
        p_count = sum(kind == "P" for kind in typed_cores.values())
        e_count = sum(kind == "E" for kind in typed_cores.values())
        core_summary = f" / {p_count}P/{e_count}E"
    else:
        core_summary = ""

    overview = (
        f"Topology: {len(sockets)} sockets / {len(cores)} cores{core_summary} / "
        f"{len(rows)} threads"
    )
    readings = []
    for index, (cpu, core, socket) in enumerate(rows):
        kind = core_type_by_cpu.get(int(cpu))
        core_label = f"{kind}-core " if kind else "Core "
        readings.append(
            f"Socket {socket} · {core_label}{core} · CPU {cpu}: {{usage{index}}}%"
        )
    waybar["cpu"]["tooltip-format"] = "\n".join(["CPU utilization: {usage}%", overview, *readings])
(generated / "waybar.jsonc").write_text(json.dumps(waybar, ensure_ascii=False, indent=2) + "\n")

qt6ct = (bundle / "config/qt6ct/qt6ct.conf").read_text()
(generated / "qt6ct.conf").write_text(qt6ct.replace("@CONFIG_HOME@", str(config)))
PY

while IFS= read -r -d '' source; do
  relative=${source#"$bundle/config/"}
  case "$relative" in
    gtk-3.0/settings.ini|gtk-4.0/settings.ini|fontconfig/conf.d/60-tokyo-night-monospace.conf)
      # Keep global GTK and fontconfig files untouched so KDE Plasma retains control.
      continue
      ;;
    waybar/config.jsonc) source="$generated/waybar.jsonc" ;;
    qt6ct/qt6ct.conf) source="$generated/qt6ct.conf" ;;
  esac
  install_file "$source" "$config_home/$relative" "$backup/config/$relative"
done < <(find "$bundle/config" -type f -print0)

for source in "$bundle"/wallpapers/*; do
  name=${source##*/}
  install_file "$source" "$data_home/wallpapers/$name" "$backup/wallpapers/$name"
done

if (( install_packages )); then
  theme_dir=/usr/share/sddm/themes/monochrome
  drop_in=/etc/sddm.conf.d/90-monochrome.conf
  sudo install -d -m 0755 -- "$theme_dir" "$(dirname -- "$drop_in")"
  install_system_file() {
    local source=$1 target=$2 saved="$backup/system$2"
    if sudo cmp -s -- "$source" "$target"; then
      return
    fi
    mkdir -p -- "$(dirname -- "$saved")"
    if sudo test -e "$target" || sudo test -L "$target"; then
      sudo cp -aT -- "$target" "$saved"
    fi
    printf '%s\n' "$target" >> "$backup/system-files"
    sudo rm -f -- "$target"
    sudo install -m 0644 -- "$source" "$target"
  }

  for source in "$bundle"/sddm/monochrome/*; do
    install_system_file "$source" "$theme_dir/${source##*/}"
  done
  printf '[Theme]\nCurrent=monochrome\n' > "$generated/90-monochrome.conf"
  install_system_file "$generated/90-monochrome.conf" "$drop_in"

  display_manager=$(systemctl show --property=Id --value display-manager.service)
  case "$display_manager" in
    display-manager.service|"")
      touch "$backup/sddm-enabled"
      sudo systemctl enable sddm.service
      printf '%s\n' 'SDDM enabled. Monochrome will appear on the next graphical boot.'
      ;;
    sddm.service)
      printf '%s\n' 'Monochrome will be used the next time SDDM starts.'
      ;;
    *)
      printf 'Monochrome installed. The existing display manager (%s) remains enabled.\n' "$display_manager"
      ;;
  esac
  if [[ "$distro" == fedora && ( "$display_manager" == sddm.service ||
      "$display_manager" == display-manager.service || -z "$display_manager" ) &&
      $(systemctl get-default) == multi-user.target ]]; then
    touch "$backup/boot-target"
    sudo systemctl set-default graphical.target
    printf '%s\n' 'Reboot and select Hyprland at the SDDM login screen.'
  fi
fi

printf '%s\n' 'Dotfiles installed. Read README.md for the laptop services and session restart.'
