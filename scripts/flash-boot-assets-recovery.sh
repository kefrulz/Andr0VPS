#!/usr/bin/env bash
set -euo pipefail

PROJECT_ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
BOOT_IMG="${BOOT_IMG:-${PROJECT_ROOT}/build/beyond0lte-flashzip/boot-linux-beyond0lte.img}"
DTB_IMG="${DTB_IMG:-${PROJECT_ROOT}/build/beyond0lte-flashzip/dtb-beyond0lte.img}"
DTBO_IMG="${DTBO_IMG:-${PROJECT_ROOT}/build/beyond0lte-flashzip/dtbo-beyond0lte.img}"
VBMETA_IMG="${VBMETA_IMG:-${PROJECT_ROOT}/build/beyond0lte-flashzip/vbmeta-beyond0lte.img}"
REMOTE_BOOT="/tmp/boot-linux-beyond0lte.img"
REMOTE_DTB="/tmp/dtb.img"
REMOTE_DTBO="/tmp/dtbo.img"
REMOTE_VBMETA="/tmp/vbmeta.img"
REMOTE_SCRIPT="/tmp/andr0vps-flash-boot-assets.sh"

log() {
  printf '[flash-boot-assets-recovery] %s\n' "$*"
}

die() {
  printf '[flash-boot-assets-recovery] ERROR: %s\n' "$*" >&2
  exit 1
}

need_tool() {
  command -v "$1" >/dev/null 2>&1 || die "Missing required tool: $1"
}

wait_for_recovery() {
  local state=""
  for _ in $(seq 1 180); do
    state="$(adb get-state 2>/dev/null || true)"
    if [[ "$state" == "recovery" || "$state" == "device" ]]; then
      printf '%s' "$state"
      return 0
    fi
    sleep 2
  done
  return 1
}

need_tool adb
[[ -f "$BOOT_IMG" ]] || die "Missing ${BOOT_IMG}"
[[ -f "$DTB_IMG" ]] || die "Missing ${DTB_IMG}"
[[ -f "$DTBO_IMG" ]] || die "Missing ${DTBO_IMG}"
[[ -f "$VBMETA_IMG" ]] || die "Missing ${VBMETA_IMG}"

log "Waiting for recovery over adb"
state="$(wait_for_recovery)" || die "Timed out waiting for recovery over adb"
log "adb state: ${state}"

device="$(adb shell getprop ro.product.device 2>/dev/null | tr -d '\r' || true)"
build_product="$(adb shell getprop ro.build.product 2>/dev/null | tr -d '\r' || true)"
if [[ -n "$device" && "$device" != "beyond0lte" && "$build_product" != "beyond0lte" ]]; then
  die "Connected device reports ro.product.device=${device} ro.build.product=${build_product}"
fi

log "Pushing boot chain assets to /tmp"
adb push "$BOOT_IMG" "$REMOTE_BOOT" >/dev/null
adb push "$DTB_IMG" "$REMOTE_DTB" >/dev/null
adb push "$DTBO_IMG" "$REMOTE_DTBO" >/dev/null
adb push "$VBMETA_IMG" "$REMOTE_VBMETA" >/dev/null

installer_tmp="$(mktemp)"
cat >"$installer_tmp" <<'EOF'
#!/sbin/sh
set -eu

phase() {
  echo "[andr0vps-boot-assets] $*"
}

DTB_DEV="/dev/block/platform/13d60000.ufs/by-name/dtb"
DTBO_DEV="/dev/block/platform/13d60000.ufs/by-name/dtbo"
VBMETA_DEV="/dev/block/platform/13d60000.ufs/by-name/vbmeta"
BOOT_DEV="/dev/block/platform/13d60000.ufs/by-name/boot"
BOOT_IMG="/tmp/boot-linux-beyond0lte.img"
DTB_IMG="/tmp/dtb.img"
DTBO_IMG="/tmp/dtbo.img"
VBMETA_IMG="/tmp/vbmeta.img"

for path in "$DTB_DEV" "$DTBO_DEV" "$VBMETA_DEV" "$BOOT_DEV" "$BOOT_IMG" "$DTB_IMG" "$DTBO_IMG" "$VBMETA_IMG"; do
  [ -e "$path" ] || {
    phase "missing required path: $path"
    exit 1
  }
done

phase "flashing dtb"
dd if="$DTB_IMG" of="$DTB_DEV" bs=4M conv=fsync

phase "flashing dtbo"
dd if="$DTBO_IMG" of="$DTBO_DEV" bs=4M conv=fsync

phase "flashing vbmeta"
dd if="$VBMETA_IMG" of="$VBMETA_DEV" bs=1M conv=fsync

phase "flashing boot"
dd if="$BOOT_IMG" of="$BOOT_DEV" bs=4M conv=fsync

phase "syncing"
sync
phase "boot assets flash complete"
EOF
chmod 755 "$installer_tmp"

log "Uploading recovery flasher"
adb push "$installer_tmp" "$REMOTE_SCRIPT" >/dev/null
rm -f "$installer_tmp"

log "Executing boot chain update in recovery"
adb shell sh "$REMOTE_SCRIPT"

log "Rebooting into system"
adb reboot
