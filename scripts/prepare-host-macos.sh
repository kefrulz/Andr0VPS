#!/usr/bin/env bash
set -euo pipefail

# Prepare a macOS host with the minimum toolchain needed for Samsung
# recovery/download workflows and Android-side communication.

log() {
  printf '[prepare-host] %s\n' "$*"
}

die() {
  printf '[prepare-host] ERROR: %s\n' "$*" >&2
  exit 1
}

if [[ "$(uname -s)" != "Darwin" ]]; then
  die "This script is for macOS hosts only."
fi

if ! command -v brew >/dev/null 2>&1; then
  die "Homebrew is required. Install it from https://brew.sh first."
fi

formulae=(
  android-platform-tools
  coreutils
  findutils
  gnu-sed
  git
  heimdall
  jq
  pv
  xz
  zig
)

missing=()
for formula in "${formulae[@]}"; do
  if ! brew list --formula "$formula" >/dev/null 2>&1; then
    missing+=("$formula")
  fi
done

if ((${#missing[@]} > 0)); then
  log "Installing missing formulae: ${missing[*]}"
  brew install "${missing[@]}"
else
  log "All required Homebrew formulae are already installed."
fi

for tool in adb heimdall git jq gsed gfind xz zig; do
  if command -v "$tool" >/dev/null 2>&1; then
    log "Found $(printf '%s' "$tool") at $(command -v "$tool")"
  else
    die "Expected tool '$tool' is still missing after installation."
  fi
done

log "Tool versions:"
adb version | sed 's/^/[prepare-host] /'
heimdall version 2>/dev/null | sed 's/^/[prepare-host] /' || true
git --version | sed 's/^/[prepare-host] /'

cat <<'EOF'
[prepare-host] Host preparation complete.
[prepare-host] Notes:
[prepare-host] - Odin is not required on macOS; prefer Heimdall and adb.
[prepare-host] - Keep a local copy of stock Samsung firmware before flashing.
[prepare-host] - Next step: run scripts/detect-device.sh with the phone connected.
EOF
