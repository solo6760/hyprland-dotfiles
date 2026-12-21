#!/usr/bin/env bash
set -euo pipefail

remove_packages=0
remove_copr=0
backup=''
while (( $# )); do
  case "$1" in
    --remove-packages) remove_packages=1 ;;
    --remove-copr) remove_copr=1 ;;
    --backup)
      if (( $# < 2 )); then
        printf '%s\n' '--backup requires a directory.' >&2
        exit 2
      fi
      backup=$2
      shift
      ;;
    -h|--help)
      printf '%s\n' 'Usage: ./uninstall.sh [--backup DIRECTORY] [--remove-packages] [--remove-copr]'
      exit 0
      ;;
    *) printf 'Unknown option: %s\n' "$1" >&2; exit 2 ;;
  esac
  shift
done

if (( EUID == 0 )); then
  printf '%s\n' 'Run this uninstaller as the user who installed the dotfiles.' >&2
  exit 1
fi

config_home=${XDG_CONFIG_HOME:-"$HOME/.config"}
data_home=${XDG_DATA_HOME:-"$HOME/.local/share"}
bundle=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
if [[ -z "$backup" ]]; then
  for candidate in "$config_home"/hyprland-dotfiles-backup-*; do
    [[ -d "$candidate" && ! -e "$candidate/uninstalled" ]] || continue
    if [[ -z "$backup" || "$candidate" -nt "$backup" ]]; then
      backup=$candidate
    fi
  done
fi
if [[ ! -d "$backup" || ! -O "$backup" ]]; then
  printf '%s\n' 'No installer backup found. Pass its directory with --backup.' >&2
  exit 1
fi
backup=$(realpath -- "$backup")
printf 'Using backup %s\n' "$backup"

restore_file() {
  local target=$1 saved=$2
  shift 2
  if "$@" test -e "$saved" || "$@" test -L "$saved"; then
    "$@" mkdir -p -- "$(dirname -- "$target")"
    "$@" cp -aT --remove-destination -- "$saved" "$target"
  else
    "$@" rm -f -- "$target"
  fi
}

if [[ ! -f "$backup/format" ]]; then
  printf '%s\n' 'Legacy backup: restoring saved user files and removing unchanged copies of bundled files.'
  while IFS= read -r -d '' source; do
    relative=${source#"$bundle/config/"}
    target="$config_home/$relative"
    saved="$backup/config/$relative"
    if [[ -e "$saved" || -L "$saved" ]] || cmp -s -- "$source" "$target"; then
      restore_file "$target" "$saved"
    fi
  done < <(find "$bundle/config" -type f -print0)
  for source in "$bundle"/wallpapers/*; do
    name=${source##*/}
    target="$data_home/wallpapers/$name"
    saved="$backup/wallpapers/$name"
    if [[ -e "$saved" || -L "$saved" ]] || cmp -s -- "$source" "$target"; then
      restore_file "$target" "$saved"
    fi
  done
  if [[ -e "$backup/config/kdeglobals" || -L "$backup/config/kdeglobals" ]]; then
    restore_file "$config_home/kdeglobals" "$backup/config/kdeglobals"
  fi
  printf '%s\n' 'Review generated configs, fonts, Impala, SDDM, packages and COPR manually. Old installers did not record ownership.'
  exit 0
fi

if [[ ! -e "$backup/files-restored" ]]; then
  if [[ -f "$backup/user-files" ]]; then
    while IFS= read -r -d '' target && IFS= read -r -d '' saved; do
      restore_file "$target" "$saved"
    done < "$backup/user-files"
  fi
  if [[ -f "$backup/system-files" ]]; then
    while IFS= read -r target; do
      case "$target" in
        /etc/sddm.conf.d/90-monochrome.conf|/usr/share/sddm/themes/monochrome/*)
          [[ "$target" != *'/../'* ]] && restore_file "$target" "$backup/system$target" sudo
          ;;
      esac
    done < "$backup/system-files"
    sudo rmdir -- /usr/share/sddm/themes/monochrome 2>/dev/null || true
  fi
  if command -v systemctl >/dev/null 2>&1; then
    if [[ -f "$backup/sddm-enabled" && $(systemctl show --property=Id --value display-manager.service 2>/dev/null || true) == sddm.service ]]; then
      sudo systemctl disable sddm.service
    fi
    if [[ -f "$backup/boot-target" && $(systemctl get-default 2>/dev/null || true) == graphical.target ]]; then
      sudo systemctl set-default multi-user.target
    fi
  fi
  if command -v fc-cache >/dev/null && [[ -d "$data_home/fonts" ]]; then
    fc-cache -f "$data_home/fonts"
  fi
  touch "$backup/files-restored" "$backup/uninstalled"
fi

if (( remove_copr )) && [[ -f "$backup/copr-added" && ! -e "$backup/copr-removed" ]]; then
  sudo dnf copr remove ashbuk/Hyprland-Fedora
  touch "$backup/copr-removed"
fi
if (( remove_packages )) && [[ -f "$backup/packages" ]]; then
  distro=$(cat "$backup/distro")
  case "$distro" in
    arch|cachyos|endeavouros|garuda|manjaro|arcolinux|artix) distro_family=arch ;;
    fedora|nobara|ultramarine) distro_family=fedora ;;
    fedora-atomic|bazzite|aurora|bluefin) distro_family=fedora-atomic ;;
    *) printf 'Unsupported distribution: %s\n' "$distro" >&2; exit 1 ;;
  esac
  packages=()
  while IFS= read -r package; do
    [[ -n "$package" && "$package" =~ ^[a-zA-Z0-9][a-zA-Z0-9._+-]*$ ]] || continue
    case "$distro_family" in
      arch) pacman -Q -- "$package" >/dev/null 2>&1 || continue ;;
      fedora|fedora-atomic) rpm -q -- "$package" >/dev/null 2>&1 || continue ;;
    esac
    packages+=("$package")
  done < "$backup/packages"
  if (( ${#packages[@]} )); then
    case "$distro_family" in
      arch) sudo pacman -R -- "${packages[@]}" ;;
      fedora) sudo dnf --setopt=clean_requirements_on_remove=False remove -- "${packages[@]}" ;;
      fedora-atomic) sudo rpm-ostree uninstall -- "${packages[@]}" ;;
    esac
  fi
fi
printf '%s\n' 'Uninstall finished. Backups have been retained.'
