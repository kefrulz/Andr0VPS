#!/usr/bin/env bash
set -euo pipefail

PROJECT_ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
BUILD_DIR="${PROJECT_ROOT}/build/beyond0lte-flashzip"
LOG_DIR="${PROJECT_ROOT}/build/logs"

HEIMDALL_BIN="${HEIMDALL_BIN:-/tmp/heimdall-macos-arm64/heimdall-frontend.app/Contents/MacOS/heimdall}"
BOOT_IMG="${BOOT_IMG:-${BUILD_DIR}/boot-linux-beyond0lte.img}"
DTBO_IMG="${DTBO_IMG:-${BUILD_DIR}/cache/android_device_samsung_exynos9820/beyond0lte/prebuilt/dtbo.img}"
SYSTEM_IMG="${SYSTEM_IMG:-${BUILD_DIR}/system-linux-beyond0lte.img}"

log() {
  printf '[flash-download-mode] %s\n' "$*"
}

die() {
  printf '[flash-download-mode] ERROR: %s\n' "$*" >&2
  exit 1
}

[[ -x "$HEIMDALL_BIN" ]] || die "Heimdall binary not found at ${HEIMDALL_BIN}"
[[ -f "$BOOT_IMG" ]] || die "Missing ${BOOT_IMG}"
[[ -f "$DTBO_IMG" ]] || die "Missing ${DTBO_IMG}"
[[ -f "$SYSTEM_IMG" ]] || die "Missing ${SYSTEM_IMG}"

mkdir -p "$LOG_DIR"

log "Checking Download Mode visibility"
"$HEIMDALL_BIN" detect | tee "${LOG_DIR}/heimdall-detect-before-flash.log"

log "Flashing BOOT, DTBO, and SYSTEM"
set +e
"$HEIMDALL_BIN" flash \
  --verbose \
  --BOOT "$BOOT_IMG" \
  --DTBO "$DTBO_IMG" \
  --SYSTEM "$SYSTEM_IMG" \
  | tee "${LOG_DIR}/heimdall-flash-$(date +%Y%m%d-%H%M%S).log"
status=${PIPESTATUS[0]}
set -e

if [[ "$status" -ne 0 ]]; then
  die "Heimdall flash failed with exit code ${status}"
fi

log "Flash completed. The phone should reboot automatically."

