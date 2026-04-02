#!/usr/bin/env bash
set -euo pipefail

json=0
if [[ "${1:-}" == "--json" ]]; then
  json=1
fi

log() {
  printf '[detect-device] %s\n' "$*"
}

adb_ok=0
adb_state=""
adb_model=""
adb_device=""
adb_bootloader=""
adb_vendor_device=""
adb_hardware=""
heimdall_ok=0
support="unknown"

if command -v adb >/dev/null 2>&1; then
  if adb get-state >/dev/null 2>&1; then
    adb_ok=1
    adb_state="$(adb get-state 2>/dev/null || true)"
    adb_model="$(adb shell getprop ro.product.model 2>/dev/null | tr -d '\r' || true)"
    adb_device="$(adb shell getprop ro.product.device 2>/dev/null | tr -d '\r' || true)"
    adb_vendor_device="$(adb shell getprop ro.product.vendor.device 2>/dev/null | tr -d '\r' || true)"
    adb_bootloader="$(adb shell getprop ro.boot.bootloader 2>/dev/null | tr -d '\r' || true)"
    adb_hardware="$(adb shell getprop ro.boot.hardware 2>/dev/null | tr -d '\r' || true)"
  fi
fi

if command -v heimdall >/dev/null 2>&1; then
  if heimdall detect >/tmp/andr0vps-heimdall-detect.log 2>&1; then
    heimdall_ok=1
  fi
fi

if [[ "$adb_device" == "beyond0lte" || "$adb_vendor_device" == "beyond0lte" ]]; then
  support="supported-target"
elif [[ -n "$adb_device" ]]; then
  support="wrong-device"
fi

if ((json)); then
  jq -n \
    --arg adb_state "$adb_state" \
    --arg adb_model "$adb_model" \
    --arg adb_device "$adb_device" \
    --arg adb_vendor_device "$adb_vendor_device" \
    --arg adb_bootloader "$adb_bootloader" \
    --arg adb_hardware "$adb_hardware" \
    --arg support "$support" \
    --argjson adb_ok "$adb_ok" \
    --argjson heimdall_ok "$heimdall_ok" \
    '{
      adb_ok: $adb_ok,
      adb_state: $adb_state,
      model: $adb_model,
      device: $adb_device,
      vendor_device: $adb_vendor_device,
      bootloader: $adb_bootloader,
      hardware: $adb_hardware,
      heimdall_download_mode: $heimdall_ok,
      support: $support
    }'
  exit 0
fi

log "ADB available: $adb_ok"
log "Heimdall download-mode detect: $heimdall_ok"

if ((adb_ok)); then
  log "ADB state: ${adb_state:-unknown}"
  log "Model: ${adb_model:-unknown}"
  log "ro.product.device: ${adb_device:-unknown}"
  log "ro.product.vendor.device: ${adb_vendor_device:-unknown}"
  log "ro.boot.bootloader: ${adb_bootloader:-unknown}"
  log "ro.boot.hardware: ${adb_hardware:-unknown}"
else
  log "No ADB device detected. Boot Android, Linux, or recovery and reconnect if needed."
fi

case "$support" in
  supported-target)
    log "Target matches beyond0lte."
    ;;
  wrong-device)
    log "Connected device does not look like beyond0lte. Stop before flashing."
    exit 2
    ;;
  *)
    log "Could not confirm the codename yet."
    ;;
esac

