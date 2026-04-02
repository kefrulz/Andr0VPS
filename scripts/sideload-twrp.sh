#!/usr/bin/env bash
set -euo pipefail

PROJECT_ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
ZIP_PATH="${1:-${PROJECT_ROOT}/build/Andr0VPS-beyond0lte-twrp.zip}"

log() {
  printf '[sideload-twrp] %s\n' "$*"
}

die() {
  printf '[sideload-twrp] ERROR: %s\n' "$*" >&2
  exit 1
}

command -v adb >/dev/null 2>&1 || die "adb is not installed"
[[ -f "$ZIP_PATH" ]] || die "zip not found: $ZIP_PATH"

log "Waiting for device in recovery or sideload mode"
for _ in $(seq 1 60); do
  state="$(adb get-state 2>/dev/null || true)"
  if [[ "$state" == "recovery" || "$state" == "sideload" || "$state" == "device" ]]; then
    break
  fi
  sleep 2
done

adb devices -l | sed 's/^/[sideload-twrp] /'

log "Starting adb sideload for ${ZIP_PATH}"
adb sideload "$ZIP_PATH"
log "Sideload complete"

