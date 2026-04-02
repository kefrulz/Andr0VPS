#!/usr/bin/env bash
set -euo pipefail

PROJECT_ROOT="${PROJECT_ROOT:-$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)}"
FORCE=0
HOSTNAME_VALUE="${HOSTNAME_VALUE:-andr0vps}"
RUNTIME="${RUNTIME:-none}"

if [[ "${1:-}" == "--force" ]]; then
  FORCE=1
fi

log() {
  printf '[firstboot] %s\n' "$*"
}

die() {
  printf '[firstboot] ERROR: %s\n' "$*" >&2
  exit 1
}

require_root() {
  [[ "$(id -u)" -eq 0 ]] || die "Run this script as root on the target device."
}

copy_if_missing_or_forced() {
  local src="$1"
  local dst="$2"
  mkdir -p "$(dirname "$dst")"
  if [[ ! -e "$dst" || "$FORCE" -eq 1 ]]; then
    cp "$src" "$dst"
    log "Installed $(basename "$dst")"
  else
    log "Keeping existing $dst"
  fi
}

enable_unit() {
  local unit="$1"
  if systemctl list-unit-files "$unit" >/dev/null 2>&1; then
    systemctl enable "$unit" >/dev/null
    log "Enabled $unit"
  else
    log "Unit $unit not found; skipping"
  fi
}

require_root

copy_if_missing_or_forced "${PROJECT_ROOT}/rootfs/ssh/sshd_config" /etc/ssh/sshd_config
copy_if_missing_or_forced "${PROJECT_ROOT}/rootfs/network/systemd-networkd/20-wlan0.network" /etc/systemd/network/20-wlan0.network
copy_if_missing_or_forced "${PROJECT_ROOT}/rootfs/network/systemd-networkd/30-end0.network" /etc/systemd/network/30-end0.network
copy_if_missing_or_forced "${PROJECT_ROOT}/rootfs/network/systemd-networkd/40-usb0.network" /etc/systemd/network/40-usb0.network
copy_if_missing_or_forced "${PROJECT_ROOT}/rootfs/system/90-andr0vps.conf" /etc/sysctl.d/90-andr0vps.conf

mkdir -p /var/log/journal
mkdir -p /root/.ssh
chmod 700 /root/.ssh
echo "$HOSTNAME_VALUE" >/etc/hostname

if [[ ! -f /etc/wpa_supplicant/wpa_supplicant-wlan0.conf && -f "${PROJECT_ROOT}/rootfs/network/wpa_supplicant/wpa_supplicant-wlan0.conf.example" ]]; then
  mkdir -p /etc/wpa_supplicant
  cp "${PROJECT_ROOT}/rootfs/network/wpa_supplicant/wpa_supplicant-wlan0.conf.example" /etc/wpa_supplicant/wpa_supplicant-wlan0.conf.example
  log "Installed Wi-Fi example config at /etc/wpa_supplicant/wpa_supplicant-wlan0.conf.example"
fi

systemctl daemon-reload
sysctl --system >/dev/null || true

"${PROJECT_ROOT}/scripts/enable-ssh.sh"
enable_unit systemd-networkd.service
enable_unit systemd-resolved.service
enable_unit wpa_supplicant@wlan0.service

ln -snf /run/systemd/resolve/stub-resolv.conf /etc/resolv.conf || true

if [[ "$RUNTIME" != "none" ]]; then
  if ! "${PROJECT_ROOT}/scripts/install-container-runtime.sh" --runtime "$RUNTIME"; then
    log "Container runtime setup did not fully succeed. The system stays in SSH-first mode; inspect journalctl for details."
  fi
else
  log "Container runtime installation deferred for this first boot."
fi

copy_if_missing_or_forced "${PROJECT_ROOT}/rootfs/systemd/andr0vps-healthcheck.service" /etc/systemd/system/andr0vps-healthcheck.service
copy_if_missing_or_forced "${PROJECT_ROOT}/rootfs/systemd/andr0vps-healthcheck.timer" /etc/systemd/system/andr0vps-healthcheck.timer
enable_unit andr0vps-healthcheck.timer

systemctl restart systemd-networkd.service || true
systemctl restart systemd-resolved.service || true

log "First-boot provisioning complete."
log "Next steps:"
log "- place a real Wi-Fi config if you need wlan0"
log "- run scripts/install-portainer-or-cockpit.sh"
log "- run scripts/healthcheck.sh"
