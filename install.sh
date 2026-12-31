#!/bin/bash
# Installs or updates Lately:
#   curl -fsSL https://raw.githubusercontent.com/mylesndavid/lately/main/install.sh | bash
set -euo pipefail

# Prints who signed an app, or nothing if it isn't there.
team() {
  { codesign -dv "$1" 2>&1 || true; } | sed -n 's/^TeamIdentifier=//p'
}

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

  local previous_team
  previous_team=$(team "$apps/Lately.app")

  if pkill -x Lately; then sleep 1; fi
  if [ -e "$apps/Lately.app" ]; then mv "$apps/Lately.app" "$work/previous.app"; fi
  if ! ditto "$work/new/Lately.app" "$apps/Lately.app"; then
    echo "Couldn't install to $apps. The previous version is in $work." >&2
    exit 1
  fi

  # macOS keeps a permission for as long as the signer stays the same. When it changes, the entry for the old
  # version would look on and do nothing.
  if [ "$(team "$apps/Lately.app")" != "$previous_team" ]; then
    tccutil reset Accessibility io.github.mylesndavid.lately >/dev/null 2>&1 || true
  fi
  open "$apps/Lately.app"

  echo "Lately is running. Press ⇧⌘V to open it."
}

main
