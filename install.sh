#!/bin/bash
# Installs or updates Lately:
#   curl -fsSL https://raw.githubusercontent.com/mylesndavid/lately/main/install.sh | bash
set -euo pipefail

# Everything is in a function so that a download cut short runs nothing.
main() {
  if [ "$(uname)" != Darwin ] || [ "$(sw_vers -productVersion | cut -d. -f1)" -lt 14 ]; then
    echo "Lately needs macOS 14 or later." >&2
    exit 1
  fi

  local apps=/Applications
  if [ ! -w "$apps" ]; then
    apps="$HOME/Applications"
    mkdir -p "$apps"
  fi

  # macOS clears this folder by itself.
  local work
  work=$(mktemp -d)

  echo "Downloading Lately…"
  curl -fL --progress-bar -o "$work/Lately.zip" \
    https://github.com/mylesndavid/lately/releases/latest/download/Lately.zip
  ditto -x -k "$work/Lately.zip" "$work/new"
  codesign --verify --strict "$work/new/Lately.app"

  if pkill -x Lately; then sleep 1; fi
  if [ -e "$apps/Lately.app" ]; then mv "$apps/Lately.app" "$work/previous.app"; fi
  if ! ditto "$work/new/Lately.app" "$apps/Lately.app"; then
    echo "Couldn't install to $apps. The previous version is in $work." >&2
    exit 1
  fi

  # Lately isn't signed with an Apple certificate yet, so a permission belongs to one exact version.
  # The entry for the old version would look on and do nothing.
  tccutil reset Accessibility io.github.mylesndavid.lately >/dev/null 2>&1 || true
  open "$apps/Lately.app"

  echo "Lately is running. Press ⇧⌘V to open it."
}

main
