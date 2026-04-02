#!/usr/bin/env bash
set -euo pipefail

PROJECT_ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
BUILD_DIR="${PROJECT_ROOT}/build/beyond0lte-flashzip"
LOG_DIR="${PROJECT_ROOT}/build/logs"

HEIMDALL_BIN="${HEIMDALL_BIN:-${PROJECT_ROOT}/build/heimdall-grimler-v2.2.2-macos-arm64-libusb-capture}"
DYLIB_DIR="${DYLIB_DIR:-/tmp/libusb-patched/lib}"
BOOT_IMG="${BOOT_IMG:-${BUILD_DIR}/boot-linux-beyond0lte.img}"
DTBO_IMG="${DTBO_IMG:-${BUILD_DIR}/cache/android_device_samsung_exynos9820/beyond0lte/prebuilt/dtbo.img}"
SYSTEM_IMG="${SYSTEM_IMG:-${BUILD_DIR}/system-linux-beyond0lte.img}"
PIT_FILE="${PIT_FILE:-${PROJECT_ROOT}/build/device-download-mode.pit}"

log() {
  printf '[flash-download-mode-root-macos] %s\n' "$*"
}

die() {
  printf '[flash-download-mode-root-macos] ERROR: %s\n' "$*" >&2
  exit 1
}

[[ "$(id -u)" -eq 0 ]] || die "This helper must run as root."
[[ -x "$HEIMDALL_BIN" ]] || die "Heimdall binary not found at ${HEIMDALL_BIN}"
[[ -d "$DYLIB_DIR" ]] || die "Missing libusb directory ${DYLIB_DIR}"
[[ -f "$BOOT_IMG" ]] || die "Missing ${BOOT_IMG}"
[[ -f "$DTBO_IMG" ]] || die "Missing ${DTBO_IMG}"
[[ -f "$SYSTEM_IMG" ]] || die "Missing ${SYSTEM_IMG}"

mkdir -p "$LOG_DIR"
export DYLD_LIBRARY_PATH="$DYLIB_DIR"

ts="$(date +%Y%m%d-%H%M%S)"
detect_log="${LOG_DIR}/heimdall-root-detect-${ts}.log"
pit_log="${LOG_DIR}/heimdall-root-download-pit-${ts}.log"
flash_log="${LOG_DIR}/heimdall-root-flash-${ts}.log"

log "Checking Download Mode visibility"
set +e
"$HEIMDALL_BIN" detect --verbose --usb-log-level debug 2>&1 | tee "$detect_log"
status=${PIPESTATUS[0]}
set -e
[[ "$status" -eq 0 ]] || die "Heimdall detect failed with exit code ${status}"

log "Downloading PIT to ${PIT_FILE}"
set +e
"$HEIMDALL_BIN" download-pit \
  --output "$PIT_FILE" \
  --verbose \
  --usb-log-level debug \
  --stdout-errors \
  --no-reboot \
  2>&1 | tee "$pit_log"
status=${PIPESTATUS[0]}
set -e
[[ "$status" -eq 0 ]] || die "download-pit failed with exit code ${status}"

log "Flashing BOOT, DTBO, and SYSTEM"
set +e
"$HEIMDALL_BIN" flash \
  --resume \
  --verbose \
  --usb-log-level debug \
  --stdout-errors \
  --BOOT "$BOOT_IMG" \
  --DTBO "$DTBO_IMG" \
  --SYSTEM "$SYSTEM_IMG" \
  2>&1 | tee "$flash_log"
status=${PIPESTATUS[0]}
set -e
[[ "$status" -eq 0 ]] || die "flash failed with exit code ${status}"

log "Flash completed. The phone should reboot automatically."
