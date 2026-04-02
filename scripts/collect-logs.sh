#!/usr/bin/env bash
set -euo pipefail

MODE="${MODE:-local}"
SSH_TARGET="${SSH_TARGET:-}"
PROJECT_ROOT="${PROJECT_ROOT:-$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)}"
STAMP="$(date +%Y%m%d-%H%M%S)"
OUT_DIR="${PROJECT_ROOT}/artifacts/logs-${STAMP}"
WAIT_FOR_DEVICE="${WAIT_FOR_DEVICE:-0}"

mkdir -p "$OUT_DIR"

log() {
  printf '[collect-logs] %s\n' "$*"
}

capture_local() {
  uname -a >"${OUT_DIR}/uname.txt" 2>&1 || true
  cat /proc/cmdline >"${OUT_DIR}/cmdline.txt" 2>&1 || true
  dmesg >"${OUT_DIR}/dmesg.txt" 2>&1 || true
  journalctl -b >"${OUT_DIR}/journal-boot.txt" 2>&1 || true
  systemctl --failed >"${OUT_DIR}/systemctl-failed.txt" 2>&1 || true
  systemctl list-unit-files >"${OUT_DIR}/systemctl-unit-files.txt" 2>&1 || true
  lsblk -f >"${OUT_DIR}/lsblk.txt" 2>&1 || true
  findmnt -R / >"${OUT_DIR}/findmnt-root.txt" 2>&1 || true
  ip addr >"${OUT_DIR}/ip-addr.txt" 2>&1 || true
  ip route >"${OUT_DIR}/ip-route.txt" 2>&1 || true
  ss -lntup >"${OUT_DIR}/listeners.txt" 2>&1 || true
  if command -v docker >/dev/null 2>&1; then
    docker info >"${OUT_DIR}/docker-info.txt" 2>&1 || true
    docker ps -a >"${OUT_DIR}/docker-ps.txt" 2>&1 || true
  fi
  if command -v podman >/dev/null 2>&1; then
    podman info >"${OUT_DIR}/podman-info.txt" 2>&1 || true
    podman ps -a >"${OUT_DIR}/podman-ps.txt" 2>&1 || true
  fi
  if [[ -d /sys/fs/pstore ]]; then
    cp -R /sys/fs/pstore "${OUT_DIR}/pstore" 2>/dev/null || true
  fi
}

capture_ssh() {
  [[ -n "$SSH_TARGET" ]] || {
    printf '[collect-logs] ERROR: SSH_TARGET must be set for MODE=ssh\n' >&2
    exit 2
  }

  ssh "$SSH_TARGET" 'uname -a' >"${OUT_DIR}/uname.txt" 2>&1 || true
  ssh "$SSH_TARGET" 'cat /proc/cmdline' >"${OUT_DIR}/cmdline.txt" 2>&1 || true
  ssh "$SSH_TARGET" 'journalctl -b' >"${OUT_DIR}/journal-boot.txt" 2>&1 || true
  ssh "$SSH_TARGET" 'dmesg' >"${OUT_DIR}/dmesg.txt" 2>&1 || true
  ssh "$SSH_TARGET" 'lsblk -f' >"${OUT_DIR}/lsblk.txt" 2>&1 || true
  ssh "$SSH_TARGET" 'findmnt -R /' >"${OUT_DIR}/findmnt-root.txt" 2>&1 || true
  ssh "$SSH_TARGET" 'ip addr; printf "\n"; ip route' >"${OUT_DIR}/network.txt" 2>&1 || true
  ssh "$SSH_TARGET" 'systemctl --failed' >"${OUT_DIR}/systemctl-failed.txt" 2>&1 || true
  ssh "$SSH_TARGET" 'ss -lntup' >"${OUT_DIR}/listeners.txt" 2>&1 || true
}

capture_adb() {
  command -v adb >/dev/null 2>&1 || {
    printf '[collect-logs] ERROR: adb not found for MODE=adb\n' >&2
    exit 2
  }

  adb shell uname -a >"${OUT_DIR}/uname.txt" 2>&1 || true
  adb shell cat /proc/cmdline >"${OUT_DIR}/cmdline.txt" 2>&1 || true
  adb shell dmesg >"${OUT_DIR}/dmesg.txt" 2>&1 || true
  adb shell logcat -d >"${OUT_DIR}/logcat.txt" 2>&1 || true
  adb shell ls /sys/fs/pstore >"${OUT_DIR}/pstore-index.txt" 2>&1 || true
  adb pull /sys/fs/pstore "${OUT_DIR}/pstore" >/dev/null 2>&1 || true
  adb pull /tmp/recovery.log "${OUT_DIR}/recovery.log" >/dev/null 2>&1 || true
}

capture_recovery() {
  command -v adb >/dev/null 2>&1 || {
    printf '[collect-logs] ERROR: adb not found for MODE=recovery\n' >&2
    exit 2
  }

  if [[ "${WAIT_FOR_DEVICE}" == "1" ]]; then
    log "Waiting for adb device"
    adb wait-for-device
  fi

  adb devices -l >"${OUT_DIR}/adb-devices.txt" 2>&1 || true
  adb shell getprop ro.product.device >"${OUT_DIR}/ro.product.device.txt" 2>&1 || true
  adb shell getprop ro.bootmode >"${OUT_DIR}/ro.bootmode.txt" 2>&1 || true
  adb shell "mkdir -p /cache /cache/recovery; mount -t ext4 /dev/block/sda28 /cache 2>/dev/null || mount -t ext4 /dev/block/platform/13d60000.ufs/by-name/cache /cache 2>/dev/null || true; cat /cache/recovery/andr0vps-ramdisk-init.log" >"${OUT_DIR}/andr0vps-ramdisk-init.log" 2>&1 || true
  adb shell cat /cache/recovery/andr0vps-first-stage.log >"${OUT_DIR}/andr0vps-first-stage.log" 2>&1 || true
  adb shell ls -l /dev/block/platform/13d60000.ufs/by-name >"${OUT_DIR}/by-name-list.txt" 2>&1 || true
  adb shell "ls -l /dev/block/platform/13d60000.ufs/by-name/boot /dev/block/platform/13d60000.ufs/by-name/recovery /dev/block/platform/13d60000.ufs/by-name/cache /dev/block/platform/13d60000.ufs/by-name/userdata /dev/block/platform/13d60000.ufs/by-name/vbmeta /dev/block/platform/13d60000.ufs/by-name/dtbo /dev/block/platform/13d60000.ufs/by-name/omr 2>/dev/null" >"${OUT_DIR}/partition-links.txt" 2>&1 || true
  adb shell "mkdir -p /mnt/andr0vps; mount -t ext4 /dev/block/platform/13d60000.ufs/by-name/userdata /mnt/andr0vps 2>/dev/null || true; find /mnt/andr0vps/var/lib/andr0vps -maxdepth 3 -type f 2>/dev/null | sort" >"${OUT_DIR}/andr0vps-state-files.txt" 2>&1 || true
  adb shell "mkdir -p /mnt/andr0vps; mount -t ext4 /dev/block/platform/13d60000.ufs/by-name/userdata /mnt/andr0vps 2>/dev/null || true; cat /mnt/andr0vps/var/lib/andr0vps/first-stage-hook.seen 2>/dev/null" >"${OUT_DIR}/first-stage-hook.seen" 2>&1 || true
  adb shell ls /sys/fs/pstore >"${OUT_DIR}/pstore-index.txt" 2>&1 || true
  adb pull /sys/fs/pstore "${OUT_DIR}/pstore" >/dev/null 2>&1 || true
  adb pull /tmp/recovery.log "${OUT_DIR}/recovery.log" >/dev/null 2>&1 || true
}

case "$MODE" in
  local)
    log "Collecting local logs into ${OUT_DIR}"
    capture_local
    ;;
  ssh)
    log "Collecting logs via SSH into ${OUT_DIR}"
    capture_ssh
    ;;
  adb)
    log "Collecting logs via ADB into ${OUT_DIR}"
    capture_adb
    ;;
  recovery)
    log "Collecting recovery logs into ${OUT_DIR}"
    capture_recovery
    ;;
  *)
    printf '[collect-logs] ERROR: unsupported MODE=%s\n' "$MODE" >&2
    exit 2
    ;;
esac

tar -C "${PROJECT_ROOT}/artifacts" -czf "${OUT_DIR}.tar.gz" "$(basename "$OUT_DIR")"
log "Wrote ${OUT_DIR}.tar.gz"
