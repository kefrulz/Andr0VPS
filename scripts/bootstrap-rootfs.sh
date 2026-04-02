#!/usr/bin/env bash
set -euo pipefail

PROJECT_ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
BUILD_ROOT="${PROJECT_ROOT}/build"
OVERLAY_DIR="${BUILD_ROOT}/rootfs-overlay"
TARBALL="${BUILD_ROOT}/rootfs-overlay.tar.gz"

emit_tar=0
if [[ "${1:-}" == "--emit-tar" ]]; then
  emit_tar=1
fi

log() {
  printf '[bootstrap-rootfs] %s\n' "$*"
}

install_file() {
  local src="$1"
  local dst="$2"
  mkdir -p "$(dirname "$dst")"
  cp "$src" "$dst"
}

log "Creating overlay at ${OVERLAY_DIR}"
rm -rf "$OVERLAY_DIR"
mkdir -p "$OVERLAY_DIR"

# Install repo payload so the phone has local scripts, checks, and docs after boot.
mkdir -p "${OVERLAY_DIR}/opt"
cp -R "${PROJECT_ROOT}" "${OVERLAY_DIR}/opt/andr0vps"
rm -rf "${OVERLAY_DIR}/opt/andr0vps/build"
rm -rf "${OVERLAY_DIR}/opt/andr0vps/.git"
find "${OVERLAY_DIR}/opt/andr0vps" \( -name '.DS_Store' -o -name '._*' \) -delete

# System configuration templates staged into the target rootfs.
install_file "${PROJECT_ROOT}/rootfs/ssh/sshd_config" \
  "${OVERLAY_DIR}/etc/ssh/sshd_config"
install_file "${PROJECT_ROOT}/rootfs/network/systemd-networkd/20-wlan0.network" \
  "${OVERLAY_DIR}/etc/systemd/network/20-wlan0.network"
install_file "${PROJECT_ROOT}/rootfs/network/systemd-networkd/30-end0.network" \
  "${OVERLAY_DIR}/etc/systemd/network/30-end0.network"
install_file "${PROJECT_ROOT}/rootfs/network/systemd-networkd/40-usb0.network" \
  "${OVERLAY_DIR}/etc/systemd/network/40-usb0.network"
install_file "${PROJECT_ROOT}/rootfs/network/wpa_supplicant/wpa_supplicant-wlan0.conf.example" \
  "${OVERLAY_DIR}/etc/wpa_supplicant/wpa_supplicant-wlan0.conf.example"
install_file "${PROJECT_ROOT}/rootfs/systemd/andr0vps-firstboot.service" \
  "${OVERLAY_DIR}/etc/systemd/system/andr0vps-firstboot.service"
install_file "${PROJECT_ROOT}/rootfs/systemd/andr0vps-healthcheck.service" \
  "${OVERLAY_DIR}/etc/systemd/system/andr0vps-healthcheck.service"
install_file "${PROJECT_ROOT}/rootfs/systemd/andr0vps-healthcheck.timer" \
  "${OVERLAY_DIR}/etc/systemd/system/andr0vps-healthcheck.timer"
install_file "${PROJECT_ROOT}/rootfs/systemd/docker.service.d/override.conf" \
  "${OVERLAY_DIR}/etc/systemd/system/docker.service.d/override.conf"
install_file "${PROJECT_ROOT}/rootfs/system/90-andr0vps.conf" \
  "${OVERLAY_DIR}/etc/sysctl.d/90-andr0vps.conf"
install_file "${PROJECT_ROOT}/rootfs/system/hostname.example" \
  "${OVERLAY_DIR}/etc/hostname"

mkdir -p "${OVERLAY_DIR}/etc/systemd/system/multi-user.target.wants"
ln -s ../andr0vps-firstboot.service \
  "${OVERLAY_DIR}/etc/systemd/system/multi-user.target.wants/andr0vps-firstboot.service"

mkdir -p "${OVERLAY_DIR}/var/log/journal"
touch "${OVERLAY_DIR}/var/log/journal/.keep"

find "${OVERLAY_DIR}" -type f | sort > "${BUILD_ROOT}/rootfs-overlay.manifest"

if ((emit_tar)); then
  log "Creating tarball ${TARBALL}"
  tar -C "${OVERLAY_DIR}" -czf "${TARBALL}" .
fi

if command -v pmbootstrap >/dev/null 2>&1; then
  log "pmbootstrap is available. You can merge ${OVERLAY_DIR} into a pmbootstrap build output."
else
  log "pmbootstrap not found. Overlay generation still completed."
fi

log "Done. Review ${BUILD_ROOT}/rootfs-overlay.manifest before flashing."
