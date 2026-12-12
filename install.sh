#!/usr/bin/env bash
# Installs (or removes with --uninstall) zen-newtab-folder for Zen Browser on Linux and macOS.
# Optional variables:
#   ZEN_DIR=...      folder with the Zen binary (Linux) or Zen.app/Contents/Resources (macOS)
#   PROFILE_DIR=...  profile folder
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
script_name="newtab-in-folder.uc.js"
uninstall=0
[[ "${1:-}" == "--uninstall" ]] && uninstall=1

fail() { echo "ERROR: $*" >&2; exit 1; }

find_zen_dir() {
  if [[ "$(uname)" == "Darwin" ]]; then
    for app in "/Applications/Zen.app" "/Applications/Zen Browser.app" "$HOME/Applications/Zen.app"; do
      [[ -d "$app/Contents/Resources" ]] && { echo "$app/Contents/Resources"; return; }
    done
    return
  fi
  if command -v zen >/dev/null 2>&1; then
    local real; real="$(readlink -f "$(command -v zen)")"
    [[ -f "$(dirname "$real")/omni.ja" ]] && { echo "$(dirname "$real")"; return; }
  fi
  for d in "$HOME/.tarball-installations/zen" /opt/zen /opt/zen-browser /opt/zen-browser-bin \
           /usr/lib/zen /usr/lib/zen-browser /usr/lib64/zen /usr/lib64/zen-browser; do
    [[ -f "$d/omni.ja" ]] && { echo "$d"; return; }
  done
}

find_profile() {
  local roots
  if [[ "$(uname)" == "Darwin" ]]; then
    roots=("$HOME/Library/Application Support/zen")
  else
    roots=("$HOME/.zen" "$HOME/.config/zen")
  fi
  for root in "${roots[@]}"; do
    local ini="$root/profiles.ini"
    [[ -f "$ini" ]] || continue
    # The install's profile ([Install...] Default=path), else the profile marked Default=1.
    local path
    path="$(grep -E '^Default=' "$ini" | grep -v '^Default=1$' | head -n1 | cut -d= -f2-)"
    if [[ -z "$path" ]]; then
      path="$(awk -F= '/^\[/{p="";d=0} /^Path=/{p=$2} /^Default=1$/{d=1} d&&p{print p; exit}' "$ini")"
    fi
    [[ -z "$path" ]] && continue
    [[ "$path" == /* ]] && echo "$path" || echo "$root/$path"
    return
  done
}

ZEN_DIR="${ZEN_DIR:-$(find_zen_dir)}"
PROFILE_DIR="${PROFILE_DIR:-$(find_profile)}"

[[ -n "$ZEN_DIR" && -d "$ZEN_DIR" ]] || fail "Zen not found. Run with ZEN_DIR=/path/to/zen ./install.sh
(Flatpak and AppImage are not supported: the app folder is read-only.)"
[[ -n "$PROFILE_DIR" && -d "$PROFILE_DIR" ]] || fail "Profile not found. Run with PROFILE_DIR=/path/to/profile ./install.sh"

cfg="$ZEN_DIR/config.cfg"
autoconfig="$ZEN_DIR/defaults/pref/autoconfig.js"
js_dir="$PROFILE_DIR/chrome/JS"
is_ours() { [[ -f "$1" ]] && grep -q zenucjs "$1"; }

# Use sudo only if the Zen folder is not writable.
SUDO=""
[[ -w "$ZEN_DIR" ]] || SUDO="sudo"

if pgrep -x zen >/dev/null 2>&1 || pgrep -x zen-bin >/dev/null 2>&1; then
  read -rp "Close Zen and press Enter... " _
fi

echo "Zen:     $ZEN_DIR"
echo "Profile: $PROFILE_DIR"

if (( uninstall )); then
  if is_ours "$cfg"; then
    $SUDO rm -f "$cfg" "$autoconfig"
  elif [[ -f "$cfg" ]]; then
    echo "config.cfg belongs to another loader (Sine/fx-autoconfig?); left in place."
  fi
  rm -f "$js_dir/$script_name" "$js_dir/chrome.manifest" "$js_dir/loader.log"
  echo "Uninstalled."
  exit 0
fi

if [[ -f "$cfg" ]] && ! is_ours "$cfg"; then
  fail "$ZEN_DIR already has a config.cfg from another loader (probably Sine or fx-autoconfig).
Installing would break it. Sine users may look at this Sine mod (untested here, use at your own risk):
https://github.com/mateusz-pietras/zen-newtab-in-folder"
fi

$SUDO mkdir -p "$ZEN_DIR/defaults/pref"
$SUDO cp "$here/loader/config.cfg" "$cfg"
$SUDO cp "$here/loader/defaults/pref/autoconfig.js" "$autoconfig"
mkdir -p "$js_dir"
cp "$here/chrome/JS/$script_name" "$js_dir/"
echo "Installed. Start Zen."
