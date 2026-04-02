#!/usr/bin/env bash
set -euo pipefail

PROJECT_ROOT="${PROJECT_ROOT:-$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)}"

log() {
  printf '[enable-ssh] %s\n' "$*"
}

die() {
  printf '[enable-ssh] ERROR: %s\n' "$*" >&2
  exit 1
}

[[ "$(id -u)" -eq 0 ]] || die "Run as root."

install_pkg() {
  if command -v apk >/dev/null 2>&1; then
    apk add --no-progress --update-cache openssh >/dev/null
  elif command -v apt-get >/dev/null 2>&1; then
    export DEBIAN_FRONTEND=noninteractive
    apt-get update -y >/dev/null
    apt-get install -y openssh-server >/dev/null
  else
    die "No supported package manager found."
  fi
}

if ! command -v sshd >/dev/null 2>&1; then
  log "Installing OpenSSH server"
  install_pkg
fi

mkdir -p /etc/ssh
if [[ -f "${PROJECT_ROOT}/rootfs/ssh/sshd_config" ]]; then
  cp "${PROJECT_ROOT}/rootfs/ssh/sshd_config" /etc/ssh/sshd_config
fi

ssh-keygen -A

mkdir -p /root/.ssh
chmod 700 /root/.ssh

if [[ -n "${AUTHORIZED_KEYS_FILE:-}" && -f "${AUTHORIZED_KEYS_FILE}" ]]; then
  install -m 600 "${AUTHORIZED_KEYS_FILE}" /root/.ssh/authorized_keys
  log "Installed authorized_keys from AUTHORIZED_KEYS_FILE"
elif [[ -f /boot/authorized_keys ]]; then
  install -m 600 /boot/authorized_keys /root/.ssh/authorized_keys
  log "Installed authorized_keys from /boot/authorized_keys"
else
  if grep -q '^PasswordAuthentication no$' /etc/ssh/sshd_config 2>/dev/null; then
    sed -i 's/^PasswordAuthentication no$/PasswordAuthentication yes/' /etc/ssh/sshd_config
  else
    printf '\nPasswordAuthentication yes\n' >>/etc/ssh/sshd_config
  fi
  if grep -q '^PermitRootLogin prohibit-password$' /etc/ssh/sshd_config 2>/dev/null; then
    sed -i 's/^PermitRootLogin prohibit-password$/PermitRootLogin yes/' /etc/ssh/sshd_config
  elif ! grep -q '^PermitRootLogin ' /etc/ssh/sshd_config 2>/dev/null; then
    printf 'PermitRootLogin yes\n' >>/etc/ssh/sshd_config
  fi
  log "No authorized_keys file found. Enabled password SSH for bootstrap access."
fi

ssh_unit=""
for candidate in ssh.service sshd.service; do
  if systemctl list-unit-files "$candidate" >/dev/null 2>&1; then
    ssh_unit="$candidate"
    break
  fi
done

[[ -n "$ssh_unit" ]] || die "Neither ssh.service nor sshd.service exists on this rootfs."

systemctl enable "$ssh_unit" >/dev/null
systemctl restart "$ssh_unit"
log "${ssh_unit} is enabled and restarted."
