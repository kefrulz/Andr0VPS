#!/usr/bin/env bash
set -euo pipefail

PROJECT_ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
ZIP_PATH="${1:-${PROJECT_ROOT}/build/Andr0VPS-beyond0lte-twrp.zip}"
DEVICE_DEST="/tmp/Andr0VPS-beyond0lte-twrp.zip"

log() {
  printf '[install-via-twrp-adb] %s\n' "$*"
}

die() {
  printf '[install-via-twrp-adb] ERROR: %s\n' "$*" >&2
  exit 1
}

need_tool() {
  command -v "$1" >/dev/null 2>&1 || die "Missing required tool: $1"
}

wait_for_recovery() {
  local state=""
  for _ in $(seq 1 180); do
    state="$(adb get-state 2>/dev/null || true)"
    if [[ "$state" == "recovery" || "$state" == "device" || "$state" == "sideload" ]]; then
      printf '%s' "$state"
      return 0
    fi
    sleep 2
  done
  return 1
}

need_tool adb
[[ -f "$ZIP_PATH" ]] || die "Zip not found: $ZIP_PATH"

log "Waiting for adb-capable recovery"
state="$(wait_for_recovery)" || die "Timed out waiting for recovery over adb"
log "adb state: ${state}"
adb devices -l | sed 's/^/[install-via-twrp-adb] /'

device="$(adb shell getprop ro.product.device 2>/dev/null | tr -d '\r' || true)"
build_product="$(adb shell getprop ro.build.product 2>/dev/null | tr -d '\r' || true)"
if [[ -n "$device" && "$device" != "beyond0lte" && "$build_product" != "beyond0lte" ]]; then
  die "Connected device reports ro.product.device=${device} ro.build.product=${build_product}"
fi

log "Pushing ${ZIP_PATH} to ${DEVICE_DEST}"
adb push "$ZIP_PATH" "$DEVICE_DEST"

log "Attempting non-interactive TWRP install"
install_output="$(adb shell twrp install "$DEVICE_DEST" 2>&1 || true)"
printf '%s\n' "$install_output"
if ! grep -Eq 'Updater process ended with ERROR|Error installing zip file|^ERROR:' <<<"$install_output"; then
  log "TWRP install command completed"
  exit 0
fi

install_output="$(adb shell sh -c "command -v twrp >/dev/null 2>&1 && twrp install '$DEVICE_DEST'" 2>&1 || true)"
printf '%s\n' "$install_output"
if ! grep -Eq 'Updater process ended with ERROR|Error installing zip file|^ERROR:' <<<"$install_output"; then
  log "TWRP install command completed via shell"
  exit 0
fi

die "TWRP shell install command was unavailable. Boot into TWRP and use Install to select ${DEVICE_DEST}, or use scripts/sideload-twrp.sh after enabling ADB sideload in recovery."
